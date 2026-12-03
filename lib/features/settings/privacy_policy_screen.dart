import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Plain-language privacy notice covering GDPR and Nigeria NDPA basics
/// (`design-doc.md` §12, `followup-and-consent.md` §7–8).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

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
                            children: const [
                              Text(
                                'How Wonder Junction Protects Your Information',
                                style: WjTextStyles.title,
                              ),
                              SizedBox(height: 12),
                              _PolicySection(
                                heading: '1. Who we are',
                                body:
                                    'Wonder Junction is published by ALIVE-NG, an NGO providing calm, Bible-based puzzles and reflections.',
                              ),
                              _PolicySection(
                                heading: '2. What stays on your device',
                                body:
                                    'Your First Journey answers, journey preferences, puzzle progress, and daily rhythm stay stored locally on your device by default. Nothing is sent off your device without your clear consent.',
                              ),
                              _PolicySection(
                                heading: '3. No ad tracking or third-party sharing',
                                body:
                                    'We never sell your data and never send your answers, beliefs, or personal reflections to advertising networks or third-party analytics.',
                              ),
                              _PolicySection(
                                heading: '4. Contact & reminders are opt-in',
                                body:
                                    'If you enable daily reminders, notifications use neutral wording ("Your daily puzzle is ready."). If you later ask to talk with someone or request baptism, only the contact details you confirm on the consent screen are shared with the ALIVE-NG team.',
                              ),
                              _PolicySection(
                                heading: '5. Retention and your rights (GDPR & NDPA)',
                                body:
                                    'Follow-up records are removed or anonymized within 12 months after closing, or sooner if you ask. You can tap "Stop contacting me" or "Delete my data" at any time in Settings.',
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
