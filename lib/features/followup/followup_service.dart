import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/appwrite_config.dart';
import '../../core/storage/app_prefs.dart';
import '../../core/storage/local_profile.dart';
import 'followup_models.dart';

/// Contract from `references/flutter-architecture.md` §4.
///
/// Must ONLY be called after [ConsentSheet] confirms explicit consent.
abstract class FollowupService {
  Future<FollowupReceipt> submit(FollowupRequest request);
  Future<void> withdrawAll();
  FollowupReceipt? get currentReceipt;
}

class AppwriteFollowupService implements FollowupService {
  AppwriteFollowupService({
    required this._prefs,
    this._client,
  });

  static const String _receiptKey = 'wj.followup_receipt_v1';
  final AppPrefs _prefs;
  final Client? _client;

  @override
  FollowupReceipt? get currentReceipt {
    final raw = _prefs.getString(_receiptKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return FollowupReceipt.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<FollowupReceipt> submit(FollowupRequest request) async {
    if (!request.isValid) {
      throw StateError(
        'Explicit consent and contact details are required before submitting.',
      );
    }

    var docId = ProfileRepository.generateLocalId().replaceAll('-', '').substring(0, 20);
    var pendingSync = true;

    if (AppwriteConfig.isConfigured && _client != null) {
      try {
        final account = Account(_client);
        String userId;
        String currentName = '';
        try {
          final user = await account.get();
          userId = user.$id;
          currentName = user.name.trim();
        } catch (_) {
          final session = await account.createAnonymousSession();
          userId = session.userId;
        }

        // Persist the player's name on the Appwrite Auth account so Auth -> Users
        // never shows blank names for follow-up contacts or players.
        final desiredName = (request.firstName?.trim().isNotEmpty ?? false)
            ? request.firstName!.trim()
            : (currentName.isEmpty ? 'Wonder Junction Guest' : '');
        if (desiredName.isNotEmpty && desiredName != currentName) {
          try {
            await account.updateName(name: desiredName);
          } catch (_) {}
        }

        final tables = TablesDB(_client);
        final row = await tables.createRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: AppwriteConfig.followupCollectionId,
          rowId: docId,
          data: request.toPayload(userId: userId),
          permissions: [
            Permission.read(Role.user(userId)),
            Permission.update(Role.user(userId)),
          ],
        );
        docId = row.$id;
        pendingSync = false;

        // Trigger team email alert function asynchronously (best-effort).
        try {
          final functions = Functions(_client);
          await functions.createExecution(
            functionId: AppwriteConfig.followupAlertFunctionId,
            body: jsonEncode({'requestId': docId}),
            xasync: true,
          );
        } catch (e) {
          debugPrint('followupAlert execution notice: $e');
        }
      } catch (e) {
        debugPrint('Followup queued locally (offline/unconfigured): $e');
      }
    }

    final receipt = FollowupReceipt(
      requestId: docId,
      option: request.option,
      status: FollowupStatus.newRequest,
      submittedAt: DateTime.now().toUtc(),
      pendingSync: pendingSync,
    );
    await _prefs.setString(_receiptKey, jsonEncode(receipt.toJson()));
    return receipt;
  }

  @override
  Future<void> withdrawAll() async {
    final existing = currentReceipt;
    if (existing != null) {
      if (AppwriteConfig.isConfigured &&
          _client != null &&
          !existing.pendingSync) {
        try {
          final tables = TablesDB(_client);
          await tables.updateRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: AppwriteConfig.followupCollectionId,
            rowId: existing.requestId,
            data: {
              'status': FollowupStatus.withdrawn.id,
              'updatedAt': DateTime.now().toUtc().toIso8601String(),
            },
          );
        } catch (e) {
          debugPrint('Remote withdraw notice: $e');
        }
      }

      final withdrawn = FollowupReceipt(
        requestId: existing.requestId,
        option: existing.option,
        status: FollowupStatus.withdrawn,
        submittedAt: existing.submittedAt,
        pendingSync: false,
      );
      await _prefs.setString(_receiptKey, jsonEncode(withdrawn.toJson()));
    }
  }
}

final appwriteClientProvider = Provider<Client?>((ref) {
  if (!AppwriteConfig.isConfigured) return null;
  return Client()
    ..setEndpoint(AppwriteConfig.endpoint)
    ..setProject(AppwriteConfig.projectId);
});

final followupServiceProvider = Provider<FollowupService>((ref) {
  return AppwriteFollowupService(
    prefs: ref.watch(appPrefsProvider),
    client: ref.watch(appwriteClientProvider),
  );
});
