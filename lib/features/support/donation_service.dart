import 'dart:convert';
import 'dart:io';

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
  verified('verified', 'Verified');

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

enum DonationVerifyState {
  verified,
  pending,
  failed,
  error,
}

@immutable
class CheckoutInitResult {
  const CheckoutInitResult({
    required this.ok,
    this.authorizationUrl,
    this.reference,
    this.errorMessage,
  });

  final bool ok;
  final String? authorizationUrl;
  final String? reference;
  final String? errorMessage;
}

@immutable
class DonationVerifyResult {
  const DonationVerifyResult({
    required this.state,
    this.message,
    this.amountNgn,
  });

  final DonationVerifyState state;
  final String? message;
  final int? amountNgn;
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

/// Calls ALIVE-NG's live Paystack Appwrite function (`paystack_payments`)
/// to initialize real checkout sessions and verify completed transactions.
abstract class DonationGateway {
  Future<CheckoutInitResult> initializeCheckout({
    required SupportGiftTier tier,
    required String email,
    required String reference,
  });

  Future<DonationVerifyResult> verifyTransaction(String reference);
}

class AppwritePaystackGateway implements DonationGateway {
  const AppwritePaystackGateway();

  Future<Map<String, dynamic>> _executeFunction(
    Map<String, dynamic> payload,
  ) async {
    final uri = Uri.parse(
      '${AppwriteConfig.endpoint}/functions/${AppwriteConfig.paystackPaymentsFunctionId}/executions',
    );
    final httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await httpClient.postUrl(uri);
      req.headers.set('Content-Type', 'application/json');
      req.headers.set(
        'X-Appwrite-Project',
        AppwriteConfig.paystackPaymentsProjectId,
      );
      req.write(
        jsonEncode({
          'body': jsonEncode(payload),
          'async': false,
        }),
      );
      final resp = await req.close().timeout(const Duration(seconds: 32));
      final raw = await resp.transform(utf8.decoder).join();
      final decoded = raw.isNotEmpty
          ? (jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};

      final dynamic inner = decoded['responseBody'] ?? decoded['response'];
      Map<String, dynamic> bodyMap = {};
      if (inner is String && inner.trim().isNotEmpty) {
        try {
          final parsed = jsonDecode(inner);
          if (parsed is Map<String, dynamic>) bodyMap = parsed;
        } catch (_) {}
      } else if (inner is Map<String, dynamic>) {
        bodyMap = inner;
      }

      return {
        '_httpStatus': resp.statusCode,
        '_execStatus': decoded['status'],
        '_execErrors': decoded['errors'],
        ...bodyMap,
      };
    } finally {
      httpClient.close(force: true);
    }
  }

  bool _isTimeout(Map<String, dynamic> res) {
    final status = (res['_httpStatus'] as int?) ?? 200;
    final err = '${res['_execErrors'] ?? ''} ${res['error'] ?? ''}'.toLowerCase();
    return status == 408 || status == 504 || err.contains('timed out');
  }

  @override
  Future<CheckoutInitResult> initializeCheckout({
    required SupportGiftTier tier,
    required String email,
    required String reference,
  }) async {
    final cleanEmail = email.trim();
    final amountMinor = tier.amountNgn * 100;
    Map<String, dynamic> buildPayload(String refCode) => {
          'action': 'initialize_transaction',
          'email': cleanEmail,
          'reference': refCode,
          'amount': amountMinor,
          'currency': 'NGN',
          'callback_url': AppwriteConfig.paystackCallbackUrl,
          'metadata': {
            'donor_email': cleanEmail,
            'project_id': 'wonder_junction',
            'purpose_id': 'wonder_junction',
            'project_title': 'Wonder Junction',
            'fund_designation': 'Wonder Junction',
            'mission_purpose': 'Wonder Junction',
            'donation_type': 'appMaintenance',
            'app_id': 'wonder_junction',
            'source': 'wonder_junction_app',
            'tier_id': tier.id,
            'tier_label': tier.label,
            'currency': 'NGN',
            'original_currency': 'NGN',
            'original_amount': tier.amountNgn,
            'billed_currency': 'NGN',
            'billed_amount_ngn': tier.amountNgn,
            'amount_minor': amountMinor,
            'recurring': false,
          },
        };

    try {
      var refCode = reference;
      var res = await _executeFunction(buildPayload(refCode));
      if (_isTimeout(res)) {
        // Automatic single retry when container wakes from cold start.
        refCode = '${reference}_r2';
        res = await _executeFunction(buildPayload(refCode));
      }

      final authUrl = (res['authorization_url'] as String?)?.trim();
      if (authUrl != null && authUrl.startsWith('https://')) {
        return CheckoutInitResult(
          ok: true,
          authorizationUrl: authUrl,
          reference: (res['reference'] as String?)?.trim() ?? refCode,
        );
      }

      final errMsg = (res['error'] as String?) ??
          (res['message'] as String?) ??
          'Could not start Paystack checkout right now. Please try again.';
      return CheckoutInitResult(ok: false, errorMessage: errMsg);
    } catch (e) {
      return const CheckoutInitResult(
        ok: false,
        errorMessage:
            'Could not reach Paystack right now. Please check your internet connection and try again.',
      );
    }
  }

  @override
  Future<DonationVerifyResult> verifyTransaction(String reference) async {
    try {
      final res = await _executeFunction({
        'action': 'verify_transaction',
        'reference': reference,
      });

      final statusStr = '${res['status'] ?? ''}'.toLowerCase();
      final successFlag = res['success'] == true;
      if (statusStr == 'success' || successFlag) {
        final verifiedAmount = (res['amount'] as num?)?.round();
        return DonationVerifyResult(
          state: DonationVerifyState.verified,
          amountNgn: verifiedAmount,
          message: 'Payment verified by Paystack.',
        );
      }

      final msg = '${res['error'] ?? res['message'] ?? ''}'.trim();
      final lower = '$statusStr ${msg.toLowerCase()}';
      if (lower.contains('pending') || lower.contains('ongoing')) {
        return DonationVerifyResult(
          state: DonationVerifyState.pending,
          message: msg.isNotEmpty
              ? msg
              : 'Payment is still awaiting confirmation on Paystack.',
        );
      }

      return DonationVerifyResult(
        state: DonationVerifyState.failed,
        message: msg.isNotEmpty
            ? msg
            : 'Payment was not completed — nothing was recorded.',
      );
    } catch (_) {
      return const DonationVerifyResult(
        state: DonationVerifyState.error,
        message:
            'Could not check Paystack status right now. Please try again when online.',
      );
    }
  }
}

/// Persists ONLY Paystack-verified donations locally in [AppPrefs] and remotely
/// in Appwrite's `donations` table via `TablesDB`. Failed or cancelled attempts
/// are never stored.
abstract class DonationService {
  List<DonationRecord> get records;
  String generateReference();
  Future<DonationRecord> recordVerified(
    SupportGiftTier tier, {
    required String reference,
    String? email,
  });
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
  String generateReference() {
    final now = DateTime.now().toUtc();
    final rawId =
        ProfileRepository.generateLocalId().replaceAll('-', '').substring(0, 8);
    return 'WJ-${now.millisecondsSinceEpoch}-$rawId'.toUpperCase();
  }

  @override
  List<DonationRecord> get records {
    final raw = _prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .whereType<Map<String, dynamic>>()
          .map(DonationRecord.fromJson)
          // Never surface legacy unverified/failed records.
          .where((r) => r.status == DonationStatus.verified)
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
  Future<DonationRecord> recordVerified(
    SupportGiftTier tier, {
    required String reference,
    String? email,
  }) async {
    // Idempotent: if already recorded, return existing record.
    final existing = records.toList();
    final already = existing.where((r) => r.reference == reference).firstOrNull;
    if (already != null) return already;

    final now = DateTime.now().toUtc();
    final rawId =
        ProfileRepository.generateLocalId().replaceAll('-', '').substring(0, 20);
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
      status: DonationStatus.verified,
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
          status: DonationStatus.verified,
          receiptSender: AppwriteConfig.receiptSenderEmail,
          createdAt: now,
          updatedAt: now,
          pendingSync: false,
        );
      } catch (e) {
        debugPrint('Verified donation queued locally (offline/unconfigured): $e');
      }
    }

    existing.insert(0, record);
    await _saveAll(existing.take(25).toList());
    return record;
  }
}

final donationGatewayProvider = Provider<DonationGateway>((ref) {
  return const AppwritePaystackGateway();
});

final donationServiceProvider = Provider<DonationService>((ref) {
  return AppwriteDonationService(
    prefs: ref.watch(appPrefsProvider),
    client: ref.watch(appwriteClientProvider),
  );
});
