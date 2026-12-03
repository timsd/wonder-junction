import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/config/appwrite_config.dart';
import 'donation_service.dart';

@immutable
class SupportGiftTier {
  const SupportGiftTier({
    required this.id,
    required this.label,
    required this.amountNgn,
    required this.subtitle,
  });

  final String id;
  final String label;
  final int amountNgn;
  final String subtitle;
}

const supportGiftTiers = <SupportGiftTier>[
  SupportGiftTier(
    id: 'support_small',
    label: 'Small Support Gift',
    amountNgn: 500,
    subtitle: '₦500 · A quiet thank-you',
  ),
  SupportGiftTier(
    id: 'support_fellow',
    label: 'Fellow Explorer Gift',
    amountNgn: 1000,
    subtitle: '₦1,000 · Helps fund hosting & audio',
  ),
  SupportGiftTier(
    id: 'support_builder',
    label: 'Ministry Builder Gift',
    amountNgn: 5000,
    subtitle: '₦5,000 · Keeps offline puzzles free',
  ),
];

/// Payment / checkout router (`design-doc.md` §9).
///
/// Uses Paystack / ALIVE-NG donation checkout in Nigeria and store-compliant
/// links elsewhere. Must be reviewed against Apple/Google rules before release.
abstract class SupportCheckoutLauncher {
  Future<bool> startSupportGift({
    required SupportGiftTier tier,
    String? email,
    String? reference,
  });
}

class PaystackWebCheckoutLauncher implements SupportCheckoutLauncher {
  @override
  Future<bool> startSupportGift({
    required SupportGiftTier tier,
    String? email,
    String? reference,
  }) async {
    final baseUri = Uri.parse(AppwriteConfig.supportCheckoutUrl);
    final uri = baseUri.replace(
      queryParameters: {
        ...baseUri.queryParameters,
        'app': 'wonder_junction',
        'tier': tier.id,
        'amount_ngn': '${tier.amountNgn}',
        if (reference != null && reference.trim().isNotEmpty)
          'reference': reference.trim(),
        if (AppwriteConfig.paystackCallbackUrl.isNotEmpty)
          'callback_url': AppwriteConfig.paystackCallbackUrl,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      },
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

final supportCheckoutLauncherProvider = Provider<SupportCheckoutLauncher>((ref) {
  return PaystackWebCheckoutLauncher();
});

/// Quiet, optional "Support this project" screen (`design-doc.md` §9).
///
/// Never gates gameplay and is never shown mid-puzzle.
class SupportProjectScreen extends ConsumerStatefulWidget {
  const SupportProjectScreen({super.key});

  @override
  ConsumerState<SupportProjectScreen> createState() =>
      _SupportProjectScreenState();
}

class _SupportProjectScreenState extends ConsumerState<SupportProjectScreen> {
  static const int _minCustomAmountNgn = 100;

  SupportGiftTier _selected = supportGiftTiers.first;
  bool _useCustomAmount = false;
  final _customAmountCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _busy = false;
  String? _statusMessage;
  List<DonationRecord> _records = const [];

  @override
  void initState() {
    super.initState();
    _records = ref.read(donationServiceProvider).records;
  }

  @override
  void dispose() {
    _customAmountCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  int? get _parsedCustomAmount {
    final raw = _customAmountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.isEmpty) return null;
    return int.tryParse(raw);
  }

  SupportGiftTier? get _effectiveTier {
    if (!_useCustomAmount) return _selected;
    final amount = _parsedCustomAmount;
    if (amount == null || amount < _minCustomAmountNgn) return null;
    return SupportGiftTier(
      id: 'support_custom',
      label: 'Custom Support Gift',
      amountNgn: amount,
      subtitle: '₦$amount · Voluntary gift',
    );
  }

  Future<void> _give() async {
    if (_busy) return;
    final tier = _effectiveTier;
    if (tier == null) {
      setState(() {
        _statusMessage =
            'Please enter a custom amount of at least ₦$_minCustomAmountNgn.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _statusMessage = null;
    });

    final donations = ref.read(donationServiceProvider);
    final record = await donations.recordInitiated(
      tier,
      email: _emailCtrl.text,
    );

    final launcher = ref.read(supportCheckoutLauncherProvider);
    final launched = await launcher.startSupportGift(
      tier: tier,
      email: _emailCtrl.text,
      reference: record.reference,
    );
    unawaited(
      ref.read(audioServiceProvider).play(launched ? WjSfx.join : WjSfx.tap),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _records = donations.records;
      _statusMessage = launched
          ? 'Gift reference ${record.reference} recorded. Your browser will open Paystack checkout; receipts are sent from ${AppwriteConfig.receiptSenderEmail}.'
          : 'Gift reference ${record.reference} saved locally, though checkout could not open right now.';
    });
  }

  Future<void> _confirmGift(DonationRecord record) async {
    if (_busy) return;
    setState(() => _busy = true);
    final donations = ref.read(donationServiceProvider);
    await donations.markVerified(record.reference);
    unawaited(ref.read(audioServiceProvider).play(WjSfx.join));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _records = donations.records;
      _statusMessage =
          'Thank you! Gift ${record.reference} is now marked as recorded.';
    });
  }

  Widget _buildOptionTile({
    required bool selected,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? WjColors.gentle : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? WjColors.bgMid
                : WjColors.pathDot.withValues(alpha: 0.5),
            width: selected ? 2.0 : 1.2,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? WjColors.bgMid : WjColors.inkSoft,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: WjTextStyles.body.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: WjTextStyles.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.read(audioServiceProvider);
    final effectiveTier = _effectiveTier;
    final buttonText = _useCustomAmount
        ? (effectiveTier != null
            ? 'Give Custom Gift (₦${effectiveTier.amountNgn})'
            : 'Enter custom amount (min ₦$_minCustomAmountNgn)')
        : 'Give ${_selected.label} (₦${_selected.amountNgn})';

    return Scaffold(
      body: WjBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Support This Project',
                            style: WjTextStyles.title.copyWith(
                              color: WjColors.path,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Icon(
                                Icons.volunteer_activism_outlined,
                                color: WjColors.bgMid,
                                size: 40,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Keep Wonder Junction free for everyone',
                                textAlign: TextAlign.center,
                                style: WjTextStyles.title,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Every puzzle in Wonder Junction is always free. If it brought a little peace to your day, you can offer a small gift below.',
                                style: WjTextStyles.body,
                              ),
                              const SizedBox(height: 18),
                              for (final tier in supportGiftTiers) ...[
                                _buildOptionTile(
                                  selected: !_useCustomAmount &&
                                      _selected.id == tier.id,
                                  title: tier.label,
                                  subtitle: tier.subtitle,
                                  onTap: () {
                                    unawaited(audio.play(WjSfx.pick));
                                    setState(() {
                                      _useCustomAmount = false;
                                      _selected = tier;
                                      _statusMessage = null;
                                    });
                                  },
                                ),
                                const SizedBox(height: 10),
                              ],
                              _buildOptionTile(
                                selected: _useCustomAmount,
                                title: 'Custom amount',
                                subtitle:
                                    'Choose any amount (minimum ₦$_minCustomAmountNgn)',
                                onTap: () {
                                  unawaited(audio.play(WjSfx.pick));
                                  setState(() {
                                    _useCustomAmount = true;
                                    _statusMessage = null;
                                  });
                                },
                              ),
                              if (_useCustomAmount) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _customAmountCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Custom amount (₦)',
                                    hintText: 'e.g. 2500',
                                    prefixText: '₦ ',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              TextField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(
                                  labelText: 'Email for receipt (optional)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              if (_statusMessage != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: WjColors.gentle,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    _statusMessage!,
                                    style: WjTextStyles.body,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
                              FilledButton(
                                onPressed: _busy || effectiveTier == null
                                    ? null
                                    : _give,
                                child: Text(buttonText),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Processed via Paystack for local currencies. Store-specific regional donation rules should be verified before App Store / Play Store submission.',
                                style: WjTextStyles.caption,
                              ),
                              if (_records.isNotEmpty) ...[
                                const SizedBox(height: 20),
                                const Divider(),
                                const SizedBox(height: 10),
                                Text(
                                  'Recent gifts',
                                  style: WjTextStyles.body.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                for (final record in _records.take(3)) ...[
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: WjColors.gentle,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${record.label} (₦${record.amountNgn}) · ${record.status.displayLabel}',
                                                style: WjTextStyles.caption
                                                    .copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color: WjColors.ink,
                                                ),
                                              ),
                                              Text(
                                                'Ref: ${record.reference}',
                                                style: WjTextStyles.caption,
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (record.status ==
                                            DonationStatus.initiated)
                                          TextButton(
                                            onPressed: _busy
                                                ? null
                                                : () => _confirmGift(record),
                                            child: const Text('Confirm gift'),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
