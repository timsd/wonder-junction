import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../app/theme.dart';

/// About screen naming ALIVE-NG plainly and honestly
/// (`design-doc.md` §2.1 & §12.7).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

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
                                'Puzzles that bring peace today and wonder about God over time.',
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
                                    const Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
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
                                          SizedBox(height: 4),
                                          Text(
                                            'Built by ALIVE-NG, a Seventh-day Adventist Christian youth-led ministry sharing Bible-based wisdom, calm reflection, and practical hope.',
                                            style: WjTextStyles.body,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              const Text(
                                'Scripture Credits',
                                style: TextStyle(
                                  fontFamily: WjTextStyles.fontFamily,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: WjColors.ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Scripture taken from the New King James Version® (NKJV) and Holy Bible, New International Version® (NIV). Used under licence.',
                                style: WjTextStyles.caption,
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Contact: app@alivenigeria.org',
                                style: WjTextStyles.caption,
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
