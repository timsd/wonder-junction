import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../settings/privacy_policy_screen.dart';
import 'followup_models.dart';
import 'followup_service.dart';

/// Explicit opt-in consent sheet (`references/followup-and-consent.md` §2).
///
/// Submit stays disabled until the consent checkbox is ticked and at least
/// an email or phone is provided.
class ConsentSheet extends ConsumerStatefulWidget {
  const ConsentSheet({
    super.key,
    required this.option,
    required this.stageId,
    this.onSubmitted,
  });

  final FollowupOption option;
  final String stageId;
  final ValueChanged<FollowupReceipt>? onSubmitted;

  @override
  ConsumerState<ConsentSheet> createState() => _ConsentSheetState();
}

class _ConsentSheetState extends ConsumerState<ConsentSheet> {
  final _firstNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _countryCtrl = TextEditingController(text: 'Nigeria');
  final _cityCtrl = TextEditingController();
  final _languageCtrl = TextEditingController(text: 'English');
  final _noteCtrl = TextEditingController();

  String _preferredContact = 'email';
  bool _consentAccepted = false;
  bool _submitting = false;
  FollowupReceipt? _receipt;

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _countryCtrl.dispose();
    _cityCtrl.dispose();
    _languageCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  bool get _hasContact =>
      _emailCtrl.text.trim().isNotEmpty || _phoneCtrl.text.trim().isNotEmpty;

  bool get _canSubmit =>
      _consentAccepted &&
      _hasContact &&
      _countryCtrl.text.trim().isNotEmpty &&
      !_submitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _submitting = true);

    final req = FollowupRequest(
      firstName: _firstNameCtrl.text,
      email: _emailCtrl.text,
      phone: _phoneCtrl.text,
      country: _countryCtrl.text,
      city: _cityCtrl.text,
      language: _languageCtrl.text.trim().isEmpty
          ? 'English'
          : _languageCtrl.text.trim(),
      preferredContact: _preferredContact,
      option: widget.option,
      note: _noteCtrl.text,
      consentAccepted: _consentAccepted,
      consentAt: DateTime.now().toUtc(),
      stageId: widget.stageId,
    );

    final receipt = await ref.read(followupServiceProvider).submit(req);
    unawaited(ref.read(audioServiceProvider).play(WjSfx.join));
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _receipt = receipt;
    });
    widget.onSubmitted?.call(receipt);
  }

  @override
  Widget build(BuildContext context) {
    if (_receipt != null) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.mark_email_read_rounded,
                color: WjColors.bgMid,
                size: 42,
              ),
              const SizedBox(height: 12),
              const Text(
                'Request received',
                textAlign: TextAlign.center,
                style: WjTextStyles.title,
              ),
              const SizedBox(height: 10),
              const Text(
                'Thank you. Someone from ALIVE-NG will contact you within 10 minutes. If you change your mind, go to Settings > Stop contacting me.',
                style: WjTextStyles.body,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_receipt),
                child: const Text('Back to Junction'),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Sticky sheet header so scrollable form fields never overlap or extend above the header.
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: WjColors.pathDot.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Text(
                          'Would you like someone to reach out?',
                          style: WjTextStyles.title,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: WjColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              const Text(
                'If you share your contact details, a member of the ALIVE-NG team will reply within 10 minutes to answer your questions or walk alongside you. Nothing is sent unless you enter contact details and tick the consent box below. You can ask us to stop at any time.',
                style: WjTextStyles.body,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: WjColors.gentle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "What we'll send:",
                      style: WjTextStyles.caption.copyWith(
                        fontWeight: FontWeight.w800,
                        color: WjColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '• First name (optional) & contact details\n'
                      '• Country / city & language\n'
                      '• Your choice: "${widget.option.label}"\n'
                      '• Your optional note',
                      style: WjTextStyles.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _firstNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'First name (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Email (email or phone required)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Phone / WhatsApp (email or phone required)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _countryCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Country',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _cityCtrl,
                      decoration: const InputDecoration(
                        labelText: 'City (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _languageCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Language',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _preferredContact,
                      decoration: const InputDecoration(
                        labelText: 'Preferred contact',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'email', child: Text('Email')),
                        DropdownMenuItem(value: 'phone', child: Text('Phone')),
                        DropdownMenuItem(
                            value: 'whatsapp', child: Text('WhatsApp')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _preferredContact = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Share your question or reason (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _consentAccepted,
                onChanged: (v) =>
                    setState(() => _consentAccepted = v ?? false),
                title: const Text(
                  'I agree that ALIVE-NG may contact me using the details above.',
                  style: WjTextStyles.body,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _canSubmit ? _submit : null,
                child: const Text('Send my request'),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const PrivacyPolicyScreen(),
                      ),
                    );
                  },
                  child: const Text('Read how we protect your information'),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  ),
      ),
    );
  }
}

Future<FollowupReceipt?> showConsentSheet(
  BuildContext context, {
  required FollowupOption option,
  required String stageId,
}) {
  return showModalBottomSheet<FollowupReceipt>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.92,
    ),
    backgroundColor: WjColors.path,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => ConsentSheet(option: option, stageId: stageId),
  );
}
