import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/followup/followup_service.dart';
import '../config/appwrite_config.dart';
import '../storage/app_prefs.dart';
import '../storage/local_profile.dart';

@immutable
class SyncAccountState {
  const SyncAccountState({
    required this.syncEnabled,
    this.email,
    this.userId,
    this.lastSyncedAt,
  });

  final bool syncEnabled;
  final String? email;
  final String? userId;
  final DateTime? lastSyncedAt;
}

/// Optional opt-in account & progress sync (`design-doc.md` §12.2 & §12.4).
///
/// Never runs automatically or before explicit user consent.
class AccountSyncService extends Notifier<SyncAccountState> {
  static const String _syncEmailKey = 'wj.sync_email';
  static const String _syncUserIdKey = 'wj.sync_user_id';
  static const String _lastSyncedKey = 'wj.last_synced_at';

  @override
  SyncAccountState build() {
    final prefs = ref.watch(appPrefsProvider);
    final profile = ref.watch(localProfileProvider);
    return SyncAccountState(
      syncEnabled: profile?.syncConsent ?? false,
      email: prefs.getString(_syncEmailKey),
      userId: prefs.getString(_syncUserIdKey),
      lastSyncedAt: DateTime.tryParse(prefs.getString(_lastSyncedKey) ?? ''),
    );
  }

  /// Creates/signs in to an optional sync account ONLY after explicit consent.
  Future<void> enableSyncAndPush({
    required String email,
    required String password,
    required bool consentAccepted,
  }) async {
    if (!consentAccepted) {
      throw StateError('Sync consent must be accepted before syncing.');
    }
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || password.length < 8) {
      throw ArgumentError('Valid email and 8+ character password required.');
    }

    final prefs = ref.read(appPrefsProvider);
    final profile = ref.read(localProfileProvider);
    String userId = profile?.id ?? ProfileRepository.generateLocalId();

    final client = ref.read(appwriteClientProvider);
    if (AppwriteConfig.isConfigured && client != null) {
      final account = Account(client);
      // Clear any pre-existing anonymous session (created by push/followup/donation)
      // so email/password session creation never throws `user_session_already_exists`.
      try {
        await account.deleteSession(sessionId: 'current');
      } catch (_) {}
      final defaultName = cleanEmail.split('@').first.trim().isNotEmpty
          ? cleanEmail.split('@').first.trim()
          : 'Wonder Junction Player';
      try {
        await account.createEmailPasswordSession(
          email: cleanEmail,
          password: password,
        );
      } catch (_) {
        await account.create(
          userId: ID.unique(),
          email: cleanEmail,
          password: password,
          name: defaultName,
        );
        await account.createEmailPasswordSession(
          email: cleanEmail,
          password: password,
        );
      }
      final sdkUser = await account.get();
      userId = sdkUser.$id;
      if (sdkUser.name.trim().isEmpty) {
        try {
          await account.updateName(name: defaultName);
        } catch (_) {}
      }

      if (profile != null) {
        final tables = TablesDB(client);
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final payload = {
          'userId': userId,
          'stageId': profile.stageId,
          'unlockedStages': jsonEncode(profile.unlockedStages),
          'levelsPlayedJson': jsonEncode(profile.levelsPlayed),
          'streakJson': jsonEncode(profile.streak.toJson()),
          'syncConsentAt': nowIso,
          'updatedAt': nowIso,
        };
        try {
          await tables.updateRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: AppwriteConfig.profilesCollectionId,
            rowId: userId,
            data: payload,
          );
        } catch (_) {
          await tables.createRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: AppwriteConfig.profilesCollectionId,
            rowId: userId,
            data: payload,
            permissions: [
              Permission.read(Role.user(userId)),
              Permission.update(Role.user(userId)),
              Permission.delete(Role.user(userId)),
            ],
          );
        }
      }
    }

    final now = DateTime.now().toUtc();
    await prefs.setString(_syncEmailKey, cleanEmail);
    await prefs.setString(_syncUserIdKey, userId);
    await prefs.setString(_lastSyncedKey, now.toIso8601String());

    if (profile != null) {
      final updated = profile.copyWith(syncConsent: true);
      await ref.read(profileRepositoryProvider).save(updated);
      ref.invalidate(localProfileProvider);
    }

    state = SyncAccountState(
      syncEnabled: true,
      email: cleanEmail,
      userId: userId,
      lastSyncedAt: now,
    );
  }

  /// Re-validates the backend Appwrite session on startup / resume so if the
  /// synced account was deleted on another device, local sync state auto-resets.
  Future<void> validateSession() async {
    final client = ref.read(appwriteClientProvider);
    if (!AppwriteConfig.isConfigured || client == null) return;
    if (!state.syncEnabled && state.userId == null) return;
    try {
      await Account(client).get().timeout(const Duration(seconds: 8));
    } on AppwriteException catch (e) {
      if (e.code == 401 ||
          e.type == 'user_unauthorized' ||
          (e.type?.contains('session') ?? false)) {
        final prefs = ref.read(appPrefsProvider);
        await prefs.remove(_syncEmailKey);
        await prefs.remove(_syncUserIdKey);
        await prefs.remove(_lastSyncedKey);
        final profile = ref.read(localProfileProvider);
        if (profile != null && profile.syncConsent) {
          await ref
              .read(profileRepositoryProvider)
              .save(profile.copyWith(syncConsent: false));
          ref.invalidate(localProfileProvider);
        }
        state = const SyncAccountState(syncEnabled: false);
      }
    } catch (_) {
      // Offline — preserve local state until reachable
    }
  }

  Future<void> deleteRemoteData() async {
    final prefs = ref.read(appPrefsProvider);
    final client = ref.read(appwriteClientProvider);

    if (AppwriteConfig.isConfigured && client != null) {
      String? activeUserId = state.userId;
      bool hasActiveSession = false;
      try {
        final sdkUser =
            await Account(client).get().timeout(const Duration(seconds: 8));
        activeUserId = sdkUser.$id;
        hasActiveSession = true;
      } catch (_) {}

      if (hasActiveSession && activeUserId != null) {
        // 1. Primary path: server-side `delete_account` function deletes
        //    player_profiles, followup_requests PII, all sessions, and the
        //    Appwrite Auth account itself (for both synced and anonymous users).
        bool backendDeleted = false;
        try {
          final exec = await Functions(client)
              .createExecution(
                functionId: 'delete_account',
                body: jsonEncode({'userId': activeUserId}),
                xasync: false,
              )
              .timeout(const Duration(seconds: 20));
          if (exec.responseStatusCode >= 200 && exec.responseStatusCode < 300) {
            backendDeleted = true;
          }
        } catch (e) {
          debugPrint('Wonder Junction delete_account function note: $e');
        }

        if (!backendDeleted) {
          // Best-effort fallback if function is unreachable
          try {
            await TablesDB(client).deleteRow(
              databaseId: AppwriteConfig.databaseId,
              tableId: AppwriteConfig.profilesCollectionId,
              rowId: activeUserId,
            );
          } catch (_) {}
          try {
            await Account(client).deleteSessions();
          } catch (_) {
            try {
              await Account(client).deleteSession(sessionId: 'current');
            } catch (_) {}
          }
        } else {
          // Clear local SDK session cookie after server account deletion
          try {
            await Account(client).deleteSession(sessionId: 'current');
          } catch (_) {}
        }
      }
    }

    await prefs.remove(_syncEmailKey);
    await prefs.remove(_syncUserIdKey);
    await prefs.remove(_lastSyncedKey);

    state = const SyncAccountState(syncEnabled: false);
  }
}

final accountSyncServiceProvider =
    NotifierProvider<AccountSyncService, SyncAccountState>(
  AccountSyncService.new,
);
