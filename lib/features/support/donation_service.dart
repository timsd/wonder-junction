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

/// Supported currencies for Wonder Junction gifts (matching ALIVE-NG main app).
///
/// Only NGN and USD are used; any other foreign currency defaults to USD.
enum SupportCurrency {
  ngn('NGN', '₦', 'Naira', 100, 1.0),
  usd('USD', r'$', 'US Dollar', 1, 1450.0);

  const SupportCurrency(
    this.code,
    this.symbol,
    this.displayName,
    this.minCustomAmount,
    this.fallbackRateToNgn,
  );

  final String code;
  final String symbol;
  final String displayName;
  final int minCustomAmount;
  final double fallbackRateToNgn;

  String format(int amount) => '$symbol$amount';

  static SupportCurrency fromCode(String? code) {
    final upper = (code ?? '').trim().toUpperCase();
    if (upper.isEmpty || upper == 'NGN') return SupportCurrency.ngn;
    // All non-NGN foreign currencies default cleanly to USD.
    return SupportCurrency.usd;
  }
}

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
    this.billedCurrency,
    this.billedAmountNgn,
    this.exchangeRate,
  });

  final bool ok;
  final String? authorizationUrl;
  final String? reference;
  final String? errorMessage;
  final String? billedCurrency;
  final int? billedAmountNgn;
  final double? exchangeRate;
}

@immutable
class DonationVerifyResult {
  const DonationVerifyResult({
    required this.state,
    this.message,
    this.amountNgn,
    this.currency,
  });

  final DonationVerifyState state;
  final String? message;
  final int? amountNgn;
  final String? currency;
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

/// Calls ALIVE-NG's always-on Core API (`https://pay.alivenigeria.org/api/paystack`)
/// with automatic fallback to the Appwrite Function (`paystack_payments`).
abstract class DonationGateway {
  Future<double> fetchRateToNgn(SupportCurrency currency);

  Future<CheckoutInitResult> initializeCheckout({
    required SupportGiftTier tier,
    required String email,
    required String reference,
    SupportCurrency currency = SupportCurrency.ngn,
    double? exchangeRateToNgn,
  });

  Future<DonationVerifyResult> verifyTransaction(String reference);
}

class AppwritePaystackGateway implements DonationGateway {
  const AppwritePaystackGateway();

  static const String _alwaysOnPaystackUrl =
      'https://pay.alivenigeria.org/api/paystack';

  Future<Map<String, dynamic>?> _postAlwaysOn(
    Map<String, dynamic> payload,
  ) async {
    final httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await httpClient.postUrl(Uri.parse(_alwaysOnPaystackUrl));
      req.headers.set('Content-Type', 'application/json');
      req.write(jsonEncode(payload));
      final resp = await req.close().timeout(const Duration(seconds: 18));
      final raw = await resp.transform(utf8.decoder).join();
      if (resp.statusCode >= 500) return null;
      final parsed = raw.isNotEmpty ? jsonDecode(raw) : <String, dynamic>{};
      if (parsed is Map<String, dynamic>) {
        return {'_httpStatus': resp.statusCode, ...parsed};
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      httpClient.close(force: true);
    }
  }

  Future<Map<String, dynamic>> _executeFunction(
    Map<String, dynamic> payload,
  ) async {
    // Try always-on Core API first (zero cold-start, ~250ms latency)
    final direct = await _postAlwaysOn(payload);
    if (direct != null) return direct;

    // Fallback to Appwrite Function execution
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
  Future<double> fetchRateToNgn(SupportCurrency currency) async {
    if (currency == SupportCurrency.ngn) return 1.0;
    try {
      if (currency == SupportCurrency.usd) {
        final res = await _postAlwaysOn({
          'action': 'get_exchange_rate',
          'currency': 'USD',
        });
        final rate = (res?['rate'] as num?)?.toDouble();
        if (rate != null && rate > 100 && rate < 10000) return rate;
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      try {
        final req = await client.getUrl(
          Uri.parse('https://open.er-api.com/v6/latest/${currency.code}'),
        );
        final resp = await req.close().timeout(const Duration(seconds: 10));
        final raw = await resp.transform(utf8.decoder).join();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final rates = decoded['rates'];
          if (rates is Map<String, dynamic>) {
            final ngn = (rates['NGN'] as num?)?.toDouble();
            if (ngn != null && ngn > 100 && ngn < 20000) return ngn;
          }
        }
      } finally {
        client.close(force: true);
      }
    } catch (_) {}
    return currency.fallbackRateToNgn;
  }

  @override
  Future<CheckoutInitResult> initializeCheckout({
    required SupportGiftTier tier,
    required String email,
    required String reference,
    SupportCurrency currency = SupportCurrency.ngn,
    double? exchangeRateToNgn,
  }) async {
    final cleanEmail = email.trim();
    final originalAmount = tier.amount;

    // Determine Paystack currency + amount minor units (NGN or USD only):
    // - NGN: direct NGN
    // - USD (and any foreign currency): send USD; server tries native USD and
    //   automatically converts to NGN at live FX rate if needed.
    final String paystackCurrency = currency.code;
    final int amountMinor = originalAmount * 100;
    double? appliedRate = exchangeRateToNgn;
    int billedAmountNgn = originalAmount;

    if (currency == SupportCurrency.usd) {
      final rate = (appliedRate != null && appliedRate > 100)
          ? appliedRate
          : await fetchRateToNgn(SupportCurrency.usd);
      appliedRate = rate;
      billedAmountNgn = (originalAmount * rate).round();
    }

    Map<String, dynamic> buildPayload(String refCode) => {
          'action': 'initialize_transaction',
          'email': cleanEmail,
          'reference': refCode,
          'amount': amountMinor,
          'currency': paystackCurrency,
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
            'currency': paystackCurrency,
            'original_currency': currency.code,
            'original_amount': originalAmount,
            'billed_currency': paystackCurrency,
            'billed_amount_ngn': billedAmountNgn,
            if (appliedRate != null && currency != SupportCurrency.ngn)
              'exchange_rate': appliedRate,
            'amount_minor': amountMinor,
            'recurring': false,
          },
        };

    try {
      var refCode = reference;
      var res = await _executeFunction(buildPayload(refCode));
      if (_isTimeout(res)) {
        refCode = '${reference}_r2';
        res = await _executeFunction(buildPayload(refCode));
      }

      final authUrl = (res['authorization_url'] as String?)?.trim();
      if (authUrl != null && authUrl.startsWith('https://')) {
        return CheckoutInitResult(
          ok: true,
          authorizationUrl: authUrl,
          reference: (res['reference'] as String?)?.trim() ?? refCode,
          billedCurrency: (res['currency'] as String?) ?? paystackCurrency,
          billedAmountNgn: billedAmountNgn,
          exchangeRate: (res['exchange_rate'] as num?)?.toDouble() ?? appliedRate,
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
    Future<Map<String, dynamic>> queryOnce() => _executeFunction({
          'action': 'verify_transaction',
          'reference': reference,
        });

    try {
      var res = await queryOnce();
      var statusStr = '${res['status'] ?? ''}'.toLowerCase();
      var successFlag = res['success'] == true;

      // Paystack occasionally takes 1-2s after browser redirect to flip from
      // `ongoing`/`pending`/`abandoned` to `success`; retry once smoothly.
      if (!successFlag &&
          statusStr != 'success' &&
          (statusStr.isEmpty ||
              statusStr == 'pending' ||
              statusStr == 'ongoing' ||
              statusStr == 'abandoned')) {
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        res = await queryOnce();
        statusStr = '${res['status'] ?? ''}'.toLowerCase();
        successFlag = res['success'] == true;
      }

      if (statusStr == 'success' || successFlag) {
        final verifiedAmount = (res['amount'] as num?)?.round();
        final verifiedCurrency =
            (res['currency'] as String?)?.trim().toUpperCase() ?? 'NGN';
        return DonationVerifyResult(
          state: DonationVerifyState.verified,
          amountNgn: verifiedAmount,
          currency: verifiedCurrency,
          message: 'Payment verified by Paystack.',
        );
      }

      final msg = '${res['error'] ?? res['message'] ?? ''}'.trim();
      final lower = '$statusStr ${msg.toLowerCase()}';
      if (lower.contains('pending') ||
          lower.contains('ongoing') ||
          lower.contains('abandoned')) {
        return DonationVerifyResult(
          state: DonationVerifyState.pending,
          message: msg.isNotEmpty
              ? msg
              : 'Payment has not settled yet on Paystack. Tap "Verify payment" if you completed checkout.',
        );
      }

      final httpStatus = (res['_httpStatus'] as int?) ?? 200;
      if (httpStatus >= 500 || statusStr.isEmpty) {
        return const DonationVerifyResult(
          state: DonationVerifyState.error,
          message:
              'Could not confirm status with Paystack just now. Tap "Verify payment" to try again.',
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
    String currency = 'NGN',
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
      if (user.name.trim().isEmpty) {
        try {
          await account.updateName(name: 'Wonder Junction Player');
        } catch (_) {}
      }
      return user.$id;
    } catch (_) {
      final session = await account.createAnonymousSession();
      try {
        await account.updateName(name: 'Wonder Junction Player');
      } catch (_) {}
      return session.userId;
    }
  }

  @override
  Future<DonationRecord> recordVerified(
    SupportGiftTier tier, {
    required String reference,
    String? email,
    String currency = 'NGN',
  }) async {
    final existing = records.toList();
    final already = existing.where((r) => r.reference == reference).firstOrNull;
    if (already != null) return already;

    final now = DateTime.now().toUtc();
    final rawId =
        ProfileRepository.generateLocalId().replaceAll('-', '').substring(0, 20);
    final cleanEmail =
        (email != null && email.trim().isNotEmpty) ? email.trim() : null;
    final normCurrency = currency.trim().toUpperCase().isNotEmpty
        ? currency.trim().toUpperCase()
        : 'NGN';

    var record = DonationRecord(
      id: rawId,
      reference: reference,
      tierId: tier.id,
      label: tier.label,
      amountNgn: tier.amount,
      currency: normCurrency,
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
          amountNgn: tier.amount,
          currency: normCurrency,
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
