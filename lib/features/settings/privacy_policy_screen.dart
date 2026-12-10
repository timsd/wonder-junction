import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';

/// Plain-language in-app privacy summary aligned with the universal
/// ZavTech (Zavolah Limited) & ALIVE-NG Privacy Policy (`design-doc.md` §12,
/// `followup-and-consent.md` §7–8).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static final Uri _alivePolicyUri =
      Uri.parse('https://app.alivenigeria.org/privacy');
  static final Uri _aliveTermsUri =
      Uri.parse('https://app.alivenigeria.org/terms');

  Future<void> _openUrl(BuildContext context, Uri uri) async {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open ${uri.host}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: WjBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back to Settings',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Privacy Policy',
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
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'How Wonder Junction Protects Your Information',
                                style: WjTextStyles.title,
                              ),
                              const SizedBox(height: 12),
                              const _PolicySection(
                                heading: '1. Who we are',
                                body:
                                    'Wonder Junction is designed by ALIVE-NG (ALIVE Nigeria) and engineered, published, and hosted by ZavTech (the technology trademark of Zavolah Limited).',
                              ),
                              const _PolicySection(
                                heading: '2. What stays on your device',
                                body:
                                    'Your First Journey answers, journey preferences, puzzle progress, and daily walk rhythm stay stored locally on your device by default. Nothing is sent off your device without your clear consent.',
                              ),
                              const _PolicySection(
                                heading: '3. No ad tracking or third-party sharing',
                                body:
                                    'ZavTech and ALIVE-NG never sell your data and never send your answers, beliefs, or personal reflections to advertising networks or third-party analytics.',
                              ),
                              const _PolicySection(
                                heading: '4. Contact & reminders are opt-in',
                                body:
                                    'If you enable daily reminders, notifications use neutral wording ("Your daily puzzle is ready."). If you later ask to talk with someone or request baptism, only the contact details you confirm on the consent screen are shared with the ALIVE-NG team.',
                              ),
                              const _PolicySection(
                                heading: '5. Retention and your rights (GDPR & NDPA)',
                                body:
                                    'Follow-up records are removed or anonymized within 12 months after closing, or sooner if you ask. You can tap "Stop contacting me" or "Delete my data" at any time in Settings, or email app@alivenigeria.org / tech@zavolah.com.',
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: () =>
                                      _openUrl(context, _alivePolicyUri),
                                  icon: const Icon(Icons.open_in_new_rounded),
                                  label: const Text(
                                    'Read full Privacy Policy',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () =>
                                      _openUrl(context, _aliveTermsUri),
                                  icon: const Icon(Icons.description_outlined),
                                  label: const Text(
                                    'Read Terms of Service',
                                  ),
                                ),
                              ),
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

class _PolicySection extends StatelessWidget {
  const _PolicySection({required this.heading, required this.body});

  final String heading;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            heading,
            style: WjTextStyles.body.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(body, style: WjTextStyles.body),
        ],
      ),
    );
  }
}
