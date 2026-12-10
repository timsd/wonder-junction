import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';

/// About screen naming ALIVE-NG and ZavTech plainly and honestly
/// (`design-doc.md` §2.1 & §12.7).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static final Uri _contactEmailUri =
      Uri(scheme: 'mailto', path: 'app@alivenigeria.org');
  static final Uri _privacyUri =
      Uri.parse('https://app.alivenigeria.org/privacy');
  static final Uri _termsUri =
      Uri.parse('https://app.alivenigeria.org/terms');

  Future<void> _openUrl(BuildContext context, Uri uri) async {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open ${uri.toString()}')),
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
                            'About',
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
                              Center(
                                child: Image.asset(
                                  'assets/brand/logo/logo_light_bg.png',
                                  height: 92,
                                  semanticLabel:
                                      'Wonder Junction, designed by ALIVE-NG',
                                ),
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'Puzzles that bring peace today and wonder over time.',
                                textAlign: TextAlign.center,
                                style: WjTextStyles.verse,
                              ),
                              const SizedBox(height: 18),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: WjColors.gentle,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  children: [
                                    SvgPicture.asset(
                                      'assets/icons/alive_path_icon_nocounter_animated.svg',
                                      width: 44,
                                      height: 44,
                                      semanticsLabel: 'ALIVE-NG path mark',
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Image.asset(
                                                'assets/brand/logo/alive_logo.png',
                                                width: 24,
                                                height: 24,
                                                semanticLabel: 'ALIVE-NG logo',
                                              ),
                                              const SizedBox(width: 8),
                                              const Expanded(
                                                child: Text(
                                                  'DESIGNED BY ALIVE-NG',
                                                  style: TextStyle(
                                                    fontFamily:
                                                        WjTextStyles.fontFamily,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13,
                                                    letterSpacing: 1.1,
                                                    color: WjColors.ink,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          const Text(
                                            'Built by ALIVE-NG, a youth-led organization sharing hope, love, wisdom, calm reflection, and practical hope.',
                                            style: WjTextStyles.body,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Published by ZavTech for ALIVE Nigeria (ALIVE-NG).',
                                style: WjTextStyles.caption,
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  const Text(
                                    'Contact:',
                                    style: WjTextStyles.caption,
                                  ),
                                  InkWell(
                                    onTap: () =>
                                        _openUrl(context, _contactEmailUri),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Text(
                                      'app@alivenigeria.org',
                                      style: WjTextStyles.caption.copyWith(
                                        color: WjColors.bgMid,
                                        decoration: TextDecoration.underline,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const Text('·', style: WjTextStyles.caption),
                                  InkWell(
                                    onTap: () =>
                                        _openUrl(context, _privacyUri),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Text(
                                      'Privacy Policy',
                                      style: WjTextStyles.caption.copyWith(
                                        color: WjColors.bgMid,
                                        decoration: TextDecoration.underline,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const Text('·', style: WjTextStyles.caption),
                                  InkWell(
                                    onTap: () =>
                                        _openUrl(context, _termsUri),
                                    borderRadius: BorderRadius.circular(4),
                                    child: Text(
                                      'Terms',
                                      style: WjTextStyles.caption.copyWith(
                                        color: WjColors.bgMid,
                                        decoration: TextDecoration.underline,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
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
