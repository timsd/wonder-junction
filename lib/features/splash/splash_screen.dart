import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/storage/app_prefs.dart';
import 'wonder_junction_splash.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({
    super.key,
    this.overrideQuick,
    this.isReplay = false,
  });

  /// When non-null (e.g. during M0 replay testing), overrides stored quick flag.
  final bool? overrideQuick;
  final bool isReplay;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    unawaited(_bootAudio());
  }

  Future<void> _bootAudio() async {
    final audio = ref.read(audioServiceProvider);
    await audio.init();
    await audio.startMusic();
  }

  Future<void> _finishSplash() async {
    if (_navigated || !mounted) return;
    _navigated = true;

    final prefs = ref.read(appPrefsProvider);
    if (!widget.isReplay && !prefs.hasSeenFullSplash) {
      await prefs.setHasSeenFullSplash(true);
    }
    if (!mounted) return;
    final next =
        prefs.hasCompletedFirstJourney ? '/junction' : '/first-journey';
    context.go(next);
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(appPrefsProvider);
    final quick = widget.overrideQuick ?? prefs.hasSeenFullSplash;

    return Scaffold(
      backgroundColor: WjColors.bgDeep,
      body: Stack(
        fit: StackFit.expand,
        children: [
          WonderJunctionSplash(
            quick: quick,
            onFinished: _finishSplash,
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 12, right: 16),
                child: TextButton(
                  onPressed: () {
                    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
                    unawaited(_finishSplash());
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: WjColors.path.withValues(alpha: 0.85),
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('Skip'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
