import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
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

  /// Major-unit amount in the selected currency (kept named `amountNgn` for
  /// backward compatibility with existing tests/records).
  final int amountNgn;
  int get amount => amountNgn;
  final String subtitle;
}

List<SupportGiftTier> supportGiftTiersFor(SupportCurrency currency) {
  switch (currency) {
    case SupportCurrency.ngn:
      return const <SupportGiftTier>[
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
    case SupportCurrency.usd:
      return const <SupportGiftTier>[
        SupportGiftTier(
          id: 'support_small',
          label: 'Small Support Gift',
          amountNgn: 2,
          subtitle: r'$2 · A quiet thank-you',
        ),
        SupportGiftTier(
          id: 'support_fellow',
          label: 'Fellow Explorer Gift',
          amountNgn: 5,
          subtitle: r'$5 · Helps fund hosting & audio',
        ),
        SupportGiftTier(
          id: 'support_builder',
          label: 'Ministry Builder Gift',
          amountNgn: 15,
          subtitle: r'$15 · Keeps offline puzzles free',
        ),
      ];
  }
}

/// Default NGN tiers preserved for backward compatibility with existing callers/tests.
final supportGiftTiers = supportGiftTiersFor(SupportCurrency.ngn);

/// Launches the verified Paystack authorization URL returned by the server.
abstract class SupportCheckoutLauncher {
  Future<bool> openCheckoutUrl(Uri authorizationUrl);
}

class PaystackWebCheckoutLauncher implements SupportCheckoutLauncher {
  @override
  Future<bool> openCheckoutUrl(Uri authorizationUrl) {
    return launchUrl(authorizationUrl, mode: LaunchMode.externalApplication);
  }
}

final supportCheckoutLauncherProvider = Provider<SupportCheckoutLauncher>((ref) {
  return PaystackWebCheckoutLauncher();
});

class _PendingCheckout {
  const _PendingCheckout({
    required this.tier,
    required this.reference,
    required this.email,
    required this.currency,
  });

  final SupportGiftTier tier;
  final String reference;
  final String email;
  final SupportCurrency currency;
}

/// Quiet, optional "Support this project" screen (`design-doc.md` §9).
///
/// Supports NGN and USD (foreign currencies default to USD, matching ALIVE-NG
/// main app) and initializes real Paystack checkout via ALIVE-NG's Core API.
class SupportProjectScreen extends ConsumerStatefulWidget {
  const SupportProjectScreen({super.key, this.initialReference});

  final String? initialReference;

  @override
  ConsumerState<SupportProjectScreen> createState() =>
      _SupportProjectScreenState();
}

class _SupportProjectScreenState extends ConsumerState<SupportProjectScreen>
    with WidgetsBindingObserver {
  SupportCurrency _currency = SupportCurrency.ngn;
  int _selectedTierIndex = 0;
  bool _useCustomAmount = false;
  final _customAmountCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final Map<SupportCurrency, double> _fxRates = {
    SupportCurrency.ngn: 1.0,
  };
  bool _loadingRate = false;
  bool _busy = false;
  bool _verifying = false;
  String? _statusMessage;
  bool _statusIsError = false;
  _PendingCheckout? _pending;
  List<DonationRecord> _records = const [];

  List<SupportGiftTier> get _tiers => supportGiftTiersFor(_currency);
  SupportGiftTier get _selected =>
      _tiers[_selectedTierIndex.clamp(0, _tiers.length - 1)];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _records = ref.read(donationServiceProvider).records;
    final incomingRef = widget.initialReference?.trim();
    if (incomingRef != null && incomingRef.isNotEmpty) {
      _pending = _PendingCheckout(
        tier: _selected,
        reference: incomingRef,
        email: _emailCtrl.text.trim(),
        currency: _currency,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_verifyPending(autoTriggered: true));
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _customAmountCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _pending != null && !_verifying) {
      unawaited(_verifyPending(autoTriggered: true));
    }
  }

  Future<void> _selectCurrency(SupportCurrency next) async {
    if (_currency == next) return;
    unawaited(ref.read(audioServiceProvider).play(WjSfx.pick));
    setState(() {
      _currency = next;
      _statusMessage = null;
      _loadingRate =
          next != SupportCurrency.ngn && !_fxRates.containsKey(next);
    });
    if (next != SupportCurrency.ngn && !_fxRates.containsKey(next)) {
      final rate = await ref.read(donationGatewayProvider).fetchRateToNgn(next);
      if (!mounted) return;
      setState(() {
        _fxRates[next] = rate;
        _loadingRate = false;
      });
    }
  }

  int? get _parsedCustomAmount {
    final raw = _customAmountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.isEmpty) return null;
    return int.tryParse(raw);
  }

  SupportGiftTier? get _effectiveTier {
    if (!_useCustomAmount) return _selected;
    final amount = _parsedCustomAmount;
    if (amount == null || amount < _currency.minCustomAmount) return null;
    return SupportGiftTier(
      id: 'support_custom',
      label: 'Custom Support Gift',
      amountNgn: amount,
      subtitle: '${_currency.format(amount)} · Voluntary gift',
    );
  }

  bool get _hasValidEmail {
    final e = _emailCtrl.text.trim();
    return e.contains('@') && e.contains('.') && e.length >= 6;
  }

  Future<void> _give() async {
    if (_busy || _verifying) return;
    final tier = _effectiveTier;
    if (tier == null) {
      setState(() {
        _statusIsError = true;
        _statusMessage =
            'Please enter a custom amount of at least ${_currency.format(_currency.minCustomAmount)}.';
      });
      return;
    }

    if (!_hasValidEmail) {
      setState(() {
        _statusIsError = true;
        _statusMessage =
            'Please enter a valid email address so Paystack can process checkout and send your receipt.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _statusIsError = false;
      _statusMessage = 'Starting secure Paystack checkout...';
    });

    final donations = ref.read(donationServiceProvider);
    final gateway = ref.read(donationGatewayProvider);
    final email = _emailCtrl.text.trim();
    final refCode = donations.generateReference();

    final init = await gateway.initializeCheckout(
      tier: tier,
      email: email,
      reference: refCode,
      currency: _currency,
      exchangeRateToNgn: _fxRates[_currency],
    );

    if (!mounted) return;
    if (!init.ok || init.authorizationUrl == null) {
      unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
      setState(() {
        _busy = false;
        _statusIsError = true;
        _statusMessage = init.errorMessage ??
            'Could not start Paystack checkout right now. Nothing was charged or recorded.';
      });
      return;
    }

    final launcher = ref.read(supportCheckoutLauncherProvider);
    final launched =
        await launcher.openCheckoutUrl(Uri.parse(init.authorizationUrl!));
    unawaited(
      ref.read(audioServiceProvider).play(launched ? WjSfx.pick : WjSfx.tap),
    );
    if (!mounted) return;

    if (!launched) {
      setState(() {
        _busy = false;
        _statusIsError = true;
        _statusMessage =
            'Could not open your browser for Paystack checkout. Nothing was charged or recorded.';
      });
      return;
    }

    final activeRef = init.reference ?? refCode;
    setState(() {
      _busy = false;
      _statusIsError = false;
      _pending = _PendingCheckout(
        tier: tier,
        reference: activeRef,
        email: email,
        currency: _currency,
      );
      _statusMessage =
          'Paystack checkout opened. Once you finish paying, return here and we will verify and record your gift.';
    });
  }

  Future<void> _verifyPending({bool autoTriggered = false}) async {
    final pending = _pending;
    if (pending == null || _verifying) return;

    setState(() {
      _verifying = true;
      _statusIsError = false;
      _statusMessage = 'Checking payment status with Paystack...';
    });

    final gateway = ref.read(donationGatewayProvider);
    final donations = ref.read(donationServiceProvider);
    final result = await gateway.verifyTransaction(pending.reference);
    if (!mounted) return;

    switch (result.state) {
      case DonationVerifyState.verified:
        final settledCurrency =
            SupportCurrency.fromCode(result.currency ?? pending.currency.code);
        final verifiedAmount =
            (result.amountNgn != null && result.amountNgn! > 0)
                ? result.amountNgn!
                : pending.tier.amount;
        final verifiedTier = SupportGiftTier(
          id: pending.tier.id,
          label: pending.tier.label,
          amountNgn: verifiedAmount,
          subtitle: pending.tier.subtitle,
        );
        await donations.recordVerified(
          verifiedTier,
          reference: pending.reference,
          email: pending.email,
          currency: settledCurrency.code,
        );
        unawaited(ref.read(audioServiceProvider).play(WjSfx.join));
        if (!mounted) return;
        setState(() {
          _verifying = false;
          _pending = null;
          _records = donations.records;
          _statusIsError = false;
          _statusMessage =
              'Thank you! Your gift of ${settledCurrency.format(verifiedTier.amount)} (Ref: ${pending.reference}) is verified by Paystack and recorded.';
        });
      case DonationVerifyState.failed:
        setState(() {
          _verifying = false;
          // On auto-resume, keep `_pending` visible so the user can still tap
          // "Verify payment" if settlement took an extra moment.
          if (!autoTriggered) {
            _pending = null;
          }
          _statusIsError = true;
          _statusMessage = autoTriggered
              ? 'Paystack has not confirmed this payment yet. If you just paid, tap "Verify payment" below — or tap "Dismiss" if you cancelled.'
              : (result.message ??
                  'This payment was cancelled or failed — nothing was recorded.');
        });
      case DonationVerifyState.pending:
        setState(() {
          _verifying = false;
          _statusIsError = false;
          _statusMessage = autoTriggered
              ? 'Payment is still settling on Paystack. Tap "Verify payment" after completing checkout, or tap "Dismiss" if you cancelled.'
              : (result.message ??
                  'Payment is still pending on Paystack. Tap "Verify payment" again in a moment.');
        });
      case DonationVerifyState.error:
        setState(() {
          _verifying = false;
          _statusIsError = true;
          _statusMessage = result.message ??
              'Could not check Paystack status right now. Tap "Verify payment" once online.';
        });
    }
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
    final buttonText = _busy
        ? 'Opening Paystack...'
        : _useCustomAmount
            ? (effectiveTier != null
                ? 'Give Custom Gift (${_currency.format(effectiveTier.amount)})'
                : 'Enter custom amount (min ${_currency.format(_currency.minCustomAmount)})')
            : 'Give ${_selected.label} (${_currency.format(_selected.amount)})';

    final currentRate =
        _fxRates[_currency] ?? _currency.fallbackRateToNgn;
    final ngnPreview = (effectiveTier != null && _currency != SupportCurrency.ngn)
        ? (effectiveTier.amount * currentRate).round()
        : null;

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
                              const SizedBox(height: 16),

                              // Currency Selector
                              Text(
                                'Choose currency',
                                style: WjTextStyles.caption.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: WjColors.bgDeep,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final c in SupportCurrency.values)
                                    ChoiceChip(
                                      label: Text('${c.symbol} ${c.code}'),
                                      selected: _currency == c,
                                      selectedColor: WjColors.gentle,
                                      side: BorderSide(
                                        color: _currency == c
                                            ? WjColors.bgMid
                                            : WjColors.pathDot
                                                .withValues(alpha: 0.6),
                                      ),
                                      labelStyle: WjTextStyles.caption.copyWith(
                                        color: WjColors.ink,
                                        fontWeight: FontWeight.w800,
                                      ),
                                      onSelected: (_) =>
                                          unawaited(_selectCurrency(c)),
                                    ),
                                ],
                              ),
                              if (_currency != SupportCurrency.ngn) ...[
                                const SizedBox(height: 6),
                                Text(
                                  _loadingRate
                                      ? 'Fetching live USD exchange rate...'
                                      : ngnPreview != null
                                          ? 'International & foreign cards default to USD (~₦$ngnPreview NGN via Paystack)'
                                          : 'International & foreign cards default to USD via Paystack.',
                                  style: WjTextStyles.caption,
                                ),
                              ],

                              const SizedBox(height: 16),
                              for (var i = 0; i < _tiers.length; i++) ...[
                                _buildOptionTile(
                                  selected: !_useCustomAmount &&
                                      _selectedTierIndex == i,
                                  title: _tiers[i].label,
                                  subtitle: _tiers[i].subtitle,
                                  onTap: () {
                                    unawaited(audio.play(WjSfx.pick));
                                    setState(() {
                                      _useCustomAmount = false;
                                      _selectedTierIndex = i;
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
                                    'Choose any amount (minimum ${_currency.format(_currency.minCustomAmount)})',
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
                                  decoration: InputDecoration(
                                    labelText:
                                        'Custom amount (${_currency.symbol})',
                                    hintText: _currency == SupportCurrency.ngn
                                        ? 'e.g. 2500'
                                        : 'e.g. 10',
                                    prefixText: '${_currency.symbol} ',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              TextField(
                                controller: _emailCtrl,
                                keyboardType: TextInputType.emailAddress,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Email for Paystack receipt',
                                  hintText: 'you@example.com',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              if (_statusMessage != null) ...[
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: _statusIsError
                                        ? const Color(0xFFFFF1F2)
                                        : WjColors.gentle,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    _statusMessage!,
                                    style: WjTextStyles.body,
                                  ),
                                ),
                              ],
                              if (_pending != null) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: WjColors.gentle,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          WjColors.bgMid.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'Awaiting Paystack confirmation · ${_pending!.currency.format(_pending!.tier.amount)}',
                                        style: WjTextStyles.body.copyWith(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Ref: ${_pending!.reference}',
                                        style: WjTextStyles.caption,
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: FilledButton(
                                              onPressed: _verifying
                                                  ? null
                                                  : () => _verifyPending(),
                                              child: Text(
                                                _verifying
                                                    ? 'Checking...'
                                                    : 'Verify payment',
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          TextButton(
                                            onPressed: _verifying
                                                ? null
                                                : () => setState(() {
                                                      _pending = null;
                                                      _statusIsError = false;
                                                      _statusMessage =
                                                          'Checkout dismissed. Nothing was recorded.';
                                                    }),
                                            child: const Text('Dismiss'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
                              FilledButton(
                                onPressed:
                                    _busy || _verifying || effectiveTier == null
                                        ? null
                                        : _give,
                                child: Text(buttonText),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                '100% voluntary · Processed securely via Paystack. Only Paystack-verified gifts are recorded.',
                                style: WjTextStyles.caption,
                              ),
                              if (_records.isNotEmpty) ...[
                                const SizedBox(height: 20),
                                const Divider(),
                                const SizedBox(height: 10),
                                Text(
                                  'Verified gifts',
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
                                        const Icon(
                                          Icons.verified_rounded,
                                          color: WjColors.bgMid,
                                          size: 20,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${record.label} (${SupportCurrency.fromCode(record.currency).format(record.amountNgn)}) · ${record.status.displayLabel}',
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
