import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/appwrite_config.dart';
import '../../core/storage/app_prefs.dart';
import '../../core/storage/local_profile.dart';
import '../followup/followup_service.dart';
import 'support_project_screen.dart';

enum DonationStatus {
  initiated('initiated', 'Pending confirmation'),
  verified('verified', 'Recorded');

  const DonationStatus(this.id, this.displayLabel);
  final String id;
  final String displayLabel;

  static DonationStatus fromId(String? id) {
    return DonationStatus.values.firstWhere(
      (s) => s.id == id,
      orElse: () => DonationStatus.initiated,
    );
  }
}

@immutable
class DonationRecord {
  const DonationRecord({
    required this.id,
    required this.reference,
    required this.tierId,
    required this.label,
    required this.amountNgn,
    this.currency = 'NGN',
    this.email,
    required this.status,
    required this.receiptSender,
    required this.createdAt,
    required this.updatedAt,
    required this.pendingSync,
  });

  final String id;
  final String reference;
  final String tierId;
  final String label;
  final int amountNgn;
  final String currency;
  final String? email;
  final DonationStatus status;
  final String receiptSender;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool pendingSync;

  DonationRecord copyWith({
    DonationStatus? status,
    DateTime? updatedAt,
    bool? pendingSync,
  }) {
    return DonationRecord(
      id: id,
      reference: reference,
      tierId: tierId,
      label: label,
      amountNgn: amountNgn,
      currency: currency,
      email: email,
      status: status ?? this.status,
      receiptSender: receiptSender,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      pendingSync: pendingSync ?? this.pendingSync,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'reference': reference,
        'tierId': tierId,
        'label': label,
        'amountNgn': amountNgn,
        'currency': currency,
        if (email != null && email!.isNotEmpty) 'email': email,
        'status': status.id,
        'receiptSender': receiptSender,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
        'pendingSync': pendingSync,
      };

  Map<String, dynamic> toRowData({String? userId}) => {
        'reference': reference,
        if (userId != null && userId.isNotEmpty) 'userId': userId,
        'tierId': tierId,
        'label': label,
        'amountNgn': amountNgn,
        'currency': currency,
        if (email != null && email!.isNotEmpty) 'email': email,
        'status': status.id,
        'receiptSender': receiptSender,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  factory DonationRecord.fromJson(Map<String, dynamic> json) {
    final created = DateTime.tryParse(json['createdAt'] as String? ?? '') ??
        DateTime.now().toUtc();
    final updated = DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
        created;
    return DonationRecord(
      id: json['id'] as String? ?? '',
      reference: json['reference'] as String? ?? '',
      tierId: json['tierId'] as String? ?? 'support_small',
      label: json['label'] as String? ?? 'Small Support Gift',
      amountNgn: (json['amountNgn'] as num?)?.toInt() ?? 500,
      currency: json['currency'] as String? ?? 'NGN',
      email: json['email'] as String?,
      status: DonationStatus.fromId(json['status'] as String?),
      receiptSender:
          json['receiptSender'] as String? ?? AppwriteConfig.receiptSenderEmail,
      createdAt: created,
      updatedAt: updated,
      pendingSync: json['pendingSync'] as bool? ?? true,
    );
  }
}

/// Persists project support donations locally in [AppPrefs] and remotely in Appwrite's
/// `donations` table via `TablesDB` whenever configured.
abstract class DonationService {
  List<DonationRecord> get records;
  Future<DonationRecord> recordInitiated(SupportGiftTier tier, {String? email});
  Future<DonationRecord?> markVerified(String reference);
}

class AppwriteDonationService implements DonationService {
  AppwriteDonationService({
    required this._prefs,
    required this._client,
  });

  static const String _storageKey = 'wj.donations_v1';
  final AppPrefs _prefs;
  final Client? _client;

  @override
  List<DonationRecord> get records {
    final raw = _prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(DonationRecord.fromJson)
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return List.unmodifiable(list);
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveAll(List<DonationRecord> items) async {
    await _prefs.setString(
      _storageKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<String?> _ensureUserId() async {
    final client = _client;
    if (client == null) return null;
    final account = Account(client);
    try {
      final user = await account.get();
      return user.$id;
    } catch (_) {
      final session = await account.createAnonymousSession();
      return session.userId;
    }
  }

  @override
  Future<DonationRecord> recordInitiated(
    SupportGiftTier tier, {
    String? email,
  }) async {
    final now = DateTime.now().toUtc();
    final rawId =
        ProfileRepository.generateLocalId().replaceAll('-', '').substring(0, 20);
    final reference =
        'wj_${now.millisecondsSinceEpoch}_${rawId.substring(0, 6)}';
    final cleanEmail =
        (email != null && email.trim().isNotEmpty) ? email.trim() : null;

    var record = DonationRecord(
      id: rawId,
      reference: reference,
      tierId: tier.id,
      label: tier.label,
      amountNgn: tier.amountNgn,
      currency: 'NGN',
      email: cleanEmail,
      status: DonationStatus.initiated,
      receiptSender: AppwriteConfig.receiptSenderEmail,
      createdAt: now,
      updatedAt: now,
      pendingSync: true,
    );

    if (AppwriteConfig.isConfigured && _client != null) {
      try {
        final userId = await _ensureUserId();
        final tables = TablesDB(_client);
        final row = await tables.createRow(
          databaseId: AppwriteConfig.databaseId,
          tableId: AppwriteConfig.donationsCollectionId,
          rowId: rawId,
          data: record.toRowData(userId: userId),
          permissions: userId != null
              ? [
                  Permission.read(Role.user(userId)),
                  Permission.update(Role.user(userId)),
                ]
              : null,
        );
        record = DonationRecord(
          id: row.$id,
          reference: reference,
          tierId: tier.id,
          label: tier.label,
          amountNgn: tier.amountNgn,
          currency: 'NGN',
          email: cleanEmail,
          status: DonationStatus.initiated,
          receiptSender: AppwriteConfig.receiptSenderEmail,
          createdAt: now,
          updatedAt: now,
          pendingSync: false,
        );
      } catch (e) {
        debugPrint('Donation queued locally (offline/unconfigured): $e');
      }
    }

    final existing = records.toList()..insert(0, record);
    await _saveAll(existing);
    return record;
  }

  @override
  Future<DonationRecord?> markVerified(String reference) async {
    final items = records.toList();
    final idx = items.indexWhere((r) => r.reference == reference);
    if (idx < 0) return null;

    final now = DateTime.now().toUtc();
    var updated = items[idx].copyWith(
      status: DonationStatus.verified,
      updatedAt: now,
    );

    if (AppwriteConfig.isConfigured && _client != null) {
      try {
        final tables = TablesDB(_client);
        if (updated.pendingSync) {
          final userId = await _ensureUserId();
          await tables.createRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: AppwriteConfig.donationsCollectionId,
            rowId: updated.id,
            data: updated.toRowData(userId: userId),
            permissions: userId != null
                ? [
                    Permission.read(Role.user(userId)),
                    Permission.update(Role.user(userId)),
                  ]
                : null,
          );
        } else {
          await tables.updateRow(
            databaseId: AppwriteConfig.databaseId,
            tableId: AppwriteConfig.donationsCollectionId,
            rowId: updated.id,
            data: {
              'status': DonationStatus.verified.id,
              'updatedAt': now.toIso8601String(),
            },
          );
        }
        updated = updated.copyWith(pendingSync: false);
      } catch (e) {
        debugPrint('Donation remote verify sync notice: $e');
      }
    }

    items[idx] = updated;
    await _saveAll(items);
    return updated;
  }
}

final donationServiceProvider = Provider<DonationService>((ref) {
  return AppwriteDonationService(
    prefs: ref.watch(appPrefsProvider),
    client: ref.watch(appwriteClientProvider),
  );
});
