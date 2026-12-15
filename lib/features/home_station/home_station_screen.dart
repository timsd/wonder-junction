import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/config/appwrite_config.dart';
import '../../core/storage/local_profile.dart';
import '../decision/open_the_door_screen.dart';
import '../followup/followup_flow.dart';
import '../followup/followup_models.dart';
import '../followup/followup_service.dart';
import '../junction/stage_progress/stage_config.dart';
import '../support/support_project_screen.dart';

/// Home Station guided next-step experience (`design-doc.md` §1, §5, §9).
///
/// Focuses the player on one clear next action at a time (Step 1: Open the Door,
/// Step 2: Next Step / Baptism / Talk, Step 3: Keep Growing) while allowing
/// players to switch to any step freely whether or not they prayed.
class HomeStationScreen extends ConsumerStatefulWidget {
  const HomeStationScreen({
    super.key,
    required this.stage,
  });

  final StageConfig stage;

  @override
  ConsumerState<HomeStationScreen> createState() => _HomeStationScreenState();
}

class _HomeStationScreenState extends ConsumerState<HomeStationScreen>
    with SingleTickerProviderStateMixin {
  /// Optional manual override so players can inspect any step freely.
  int? _manualStepIndex;
  late final AnimationController _arrivalCtrl;
  bool _arrivalBannerSettled = false;

  @override
  void initState() {
    super.initState();
    _arrivalCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _arrivalBannerSettled = true);
        }
      });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(audioServiceProvider).play(WjSfx.unlock));
      final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduceMotion) {
        _arrivalCtrl.value = 1.0;
        setState(() => _arrivalBannerSettled = true);
      } else {
        _arrivalCtrl.forward();
      }
    });
  }

  @override
  void dispose() {
    _arrivalCtrl.dispose();
    super.dispose();
  }

  Future<void> _openKeepersHandoff(StageHandoff handoff) async {
    final audio = ref.read(audioServiceProvider);
    unawaited(audio.play(WjSfx.tap));

    final envUrl = AppwriteConfig.keepersOfKingdomUrl.trim();
    final url = envUrl.isNotEmpty ? envUrl : handoff.storeUrl.trim();
    if (url.isEmpty || url.toUpperCase() == 'TBD') {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: WjColors.path,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(WjRadii.card),
          ),
          title: Text(handoff.app, style: WjTextStyles.title),
          content: Text(
            '${handoff.app} is our upcoming discipleship app for Scripture memory, mentoring, and deeper study. It will open right from here once published.',
            style: WjTextStyles.body,
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Okay'),
            ),
          ],
        ),
      );
      return;
    }

    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _openSupport() {
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SupportProjectScreen(),
      ),
    );
  }

  Future<void> _openTheDoor() async {
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const OpenTheDoorScreen(),
      ),
    );
    if (mounted) {
      // Automatically advance focus to Step 2 after they return from praying.
      final prayedNow = ref.read(localProfileProvider)?.surrenderedAt != null;
      if (prayedNow) {
        unawaited(ref.read(audioServiceProvider).play(WjSfx.unlock));
      }
      setState(() {
        if (prayedNow) _manualStepIndex = 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = ref.read(audioServiceProvider);
    final profile = ref.watch(localProfileProvider);
    final hasPrayed = profile?.surrenderedAt != null;
    final receipt = ref.watch(followupServiceProvider).currentReceipt;
    final hasFollowup =
        receipt != null && receipt.status != FollowupStatus.withdrawn;
    final handoff = widget.stage.handoff ??
        const StageHandoff(app: 'Keepers of the Kingdom', storeUrl: 'TBD');

    // Determine recommended step automatically unless player tapped a step pill.
    final recommendedStep = !hasPrayed
        ? 0
        : !hasFollowup
            ? 1
            : 2;
    final activeStep = _manualStepIndex ?? recommendedStep;

    return Scaffold(
      body: WjBackground(
        glowColor: widget.stage.palette.glowColor,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: WjColors.ink.withValues(alpha: 0.42),
                      border: Border(
                        bottom: BorderSide(
                          color: WjColors.path.withValues(alpha: 0.28),
                          width: 1,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 16, 8),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Back to Junction',
                            onPressed: () => Navigator.of(context).maybePop(),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: WjColors.path,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              widget.stage.name,
                              style: WjTextStyles.title.copyWith(
                                color: WjColors.path,
                              ),
                            ),
                          ),
                          Material(
                            color: Colors.white,
                            elevation: 2,
                            shadowColor: WjColors.ink.withValues(alpha: 0.2),
                            shape: StadiumBorder(
                              side: BorderSide(
                                color: WjColors.path.withValues(alpha: 0.9),
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(WjRadii.pill),
                              onTap: _openSupport,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 7,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.volunteer_activism_rounded,
                                      size: 17,
                                      color: WjColors.bgDeep,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      'Support',
                                      style: WjTextStyles.caption.copyWith(
                                        color: WjColors.ink,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Clean 3-step guided journey bar so the player always sees
                  // what action is next and can jump freely at any time.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                    child: Row(
                      children: [
                        _StepPill(
                          number: 1,
                          label: 'Pray',
                          done: hasPrayed,
                          active: activeStep == 0,
                          onTap: () {
                            unawaited(audio.play(WjSfx.pick));
                            setState(() => _manualStepIndex = 0);
                          },
                        ),
                        const SizedBox(width: 8),
                        _StepPill(
                          number: 2,
                          label: 'Next Step',
                          done: hasFollowup,
                          active: activeStep == 1,
                          onTap: () {
                            unawaited(audio.play(WjSfx.pick));
                            setState(() => _manualStepIndex = 1);
                          },
                        ),
                        const SizedBox(width: 8),
                        _StepPill(
                          number: 3,
                          label: 'Grow',
                          done: false,
                          active: activeStep == 2,
                          onTap: () {
                            unawaited(audio.play(WjSfx.pick));
                            setState(() => _manualStepIndex = 2);
                          },
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Gentle arrival lantern celebration banner before settling into Step 1
                          _ArrivalCelebrationBanner(
                            animation: _arrivalCtrl,
                            settled: _arrivalBannerSettled,
                          ),

                          if (hasPrayed && hasFollowup)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 12),
                              child: _AllStepsUnlockedChip(),
                            ),

                          // Focused "What's Next" primary action card
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            child: activeStep == 0
                                ? _buildStep1PrayCard(hasPrayed)
                                : activeStep == 1
                                    ? _buildStep2NextStepCard(hasPrayed)
                                    : _buildStep3GrowCard(
                                        handoff,
                                        hasFollowup,
                                        allUnlocked: hasPrayed && hasFollowup,
                                      ),
                          ),

                          const SizedBox(height: 16),

                          // Compact secondary shortcuts (no overwhelming wall of cards)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Other options anytime',
                                    style: WjTextStyles.caption.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: WjColors.bgDeep,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  if (activeStep != 0)
                                    _QuickOptionRow(
                                      icon: hasPrayed
                                          ? Icons.favorite_rounded
                                          : Icons.wb_twilight_rounded,
                                      title: hasPrayed
                                          ? 'Revisit Open the Door & Promises'
                                          : 'Open the Door — A Quiet Prayer',
                                      subtitle: hasPrayed
                                          ? 'Read the Welcome Home promises again'
                                          : 'Take a private moment with God',
                                      onTap: _openTheDoor,
                                    ),
                                  if (activeStep != 1)
                                    _QuickOptionRow(
                                      icon: Icons.directions_walk_rounded,
                                      title: hasFollowup
                                          ? 'View your chosen next step'
                                          : 'Choose your next step',
                                      subtitle:
                                          'Baptism, talking with someone, or walking at your pace',
                                      onTap: () {
                                        unawaited(audio.play(WjSfx.pick));
                                        setState(() => _manualStepIndex = 1);
                                      },
                                    ),
                                  if (activeStep != 2)
                                    _QuickOptionRow(
                                      icon: Icons.auto_stories_rounded,
                                      title: 'Explore ${handoff.app}',
                                      subtitle:
                                          'Scripture memory, mentoring, and deeper study',
                                      onTap: () {
                                        unawaited(audio.play(WjSfx.pick));
                                        setState(() => _manualStepIndex = 2);
                                      },
                                    ),
                                  _QuickOptionRow(
                                    icon: Icons.volunteer_activism_outlined,
                                    title: 'Support Wonder Junction',
                                    subtitle:
                                        'Optional gift to keep every puzzle free for everyone',
                                    onTap: _openSupport,
                                    showDivider: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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

  Widget _buildStep1PrayCard(bool hasPrayed) {
    final card = Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _NextBadge(
              label: hasPrayed ? 'STEP 1 COMPLETE' : 'YOUR NEXT ACTION · STEP 1',
              completed: hasPrayed,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: WjColors.gentle,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    hasPrayed
                        ? Icons.favorite_rounded
                        : Icons.wb_twilight_rounded,
                    color: WjColors.bgDeep,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    hasPrayed
                        ? 'You Opened the Door to Jesus'
                        : 'Open the Door — A Quiet Prayer',
                    style: WjTextStyles.title,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              hasPrayed
                  ? 'You took a quiet moment to invite Jesus to lead your life. Revisit the Welcome Home promises anytime, or continue to Step 2 whenever you feel ready.'
                  : 'You have walked Wonder Junction. Before any public step, you can pause here for a quiet, private prayer with God — or skip straight to Step 2 whenever you prefer.',
              style: WjTextStyles.body,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _openTheDoor,
              icon: Icon(
                hasPrayed
                    ? Icons.menu_book_rounded
                    : Icons.wb_twilight_rounded,
              ),
              label: Text(
                hasPrayed
                    ? 'Revisit Welcome Home & Promises'
                    : 'Open the Door — Pray Now',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                unawaited(ref.read(audioServiceProvider).play(WjSfx.pick));
                setState(() => _manualStepIndex = 1);
              },
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(
                hasPrayed
                    ? 'Continue to Step 2: Next Step'
                    : 'Not ready to pray yet? Go to Step 2',
              ),
            ),
          ],
        ),
      ),
    );
    if (!hasPrayed) {
      return KeyedSubtree(
        key: const ValueKey('home_step_1'),
        child: card,
      );
    }
    return Stack(
      key: const ValueKey('home_step_1'),
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          top: -6,
          bottom: -6,
          left: -6,
          right: -6,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: RadialGradient(
                  center: Alignment.topCenter,
                  radius: 1.15,
                  colors: [
                    WjColors.stageGold.withValues(alpha: 0.34),
                    WjColors.accentWarm.withValues(alpha: 0.14),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        card,
        Positioned(
          top: -4,
          right: 14,
          child: IgnorePointer(
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 18,
              color: WjColors.accentWarm.withValues(alpha: 0.85),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2NextStepCard(bool hasPrayed) {
    return Column(
      key: const ValueKey('home_step_2'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: WjColors.path.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.flag_rounded,
                  size: 18,
                  color: WjColors.bgDeep,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasPrayed
                        ? 'Step 2 of 3 · Choose the next step you feel ready for'
                        : 'Step 2 of 3 · You can reach out or keep walking even if you haven’t prayed yet',
                    style: WjTextStyles.caption.copyWith(
                      color: WjColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        FollowupFlowCard(
          stageId: widget.stage.id,
          onCompleted: () => setState(() => _manualStepIndex = 2),
        ),
      ],
    );
  }

  Widget _buildStep3GrowCard(
    StageHandoff handoff,
    bool hasFollowup, {
    bool allUnlocked = false,
  }) {
    return Card(
      key: const ValueKey('home_step_3'),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _NextBadge(
              label: hasFollowup
                  ? 'YOUR NEXT CHAPTER · STEP 3'
                  : 'STEP 3 · GROW DEEPER',
              completed: allUnlocked,
            ),
            if (allUnlocked) ...[
              const SizedBox(height: 8),
              const _AllStepsUnlockedChip(),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: WjColors.gentle,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    color: WjColors.bgDeep,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    handoff.app,
                    style: WjTextStyles.title,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              hasFollowup
                  ? "Your next chapter is ready: continue growing in ${handoff.app} — Standing Strong in Today's Battle for Truth, Scripture memory, and the armor of God."
                  : "Whenever you want to go deeper, ${handoff.app} (Standing Strong in Today's Battle for Truth) is the next app for growing as a follower of Christ — and your Wonder Junction puzzles & daily devotionals always stay open here.",
              style: WjTextStyles.body,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => _openKeepersHandoff(handoff),
              icon: const Icon(Icons.open_in_new_rounded),
              label: Text('Explore ${handoff.app}'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Return to Wonder Junction Map'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.number,
    required this.label,
    required this.done,
    required this.active,
    required this.onTap,
  });

  final int number;
  final String label;
  final bool done;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: active
            ? Colors.white
            : WjColors.ink.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(WjRadii.pill),
        child: InkWell(
          borderRadius: BorderRadius.circular(WjRadii.pill),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  done ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 16,
                  color: active
                      ? WjColors.bgDeep
                      : (done ? WjColors.bgGlow : WjColors.path),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    '$number. $label',
                    overflow: TextOverflow.ellipsis,
                    style: WjTextStyles.caption.copyWith(
                      color: active ? WjColors.ink : Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NextBadge extends StatelessWidget {
  const _NextBadge({required this.label, required this.completed});

  final String label;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: completed
              ? WjColors.bgMid.withValues(alpha: 0.16)
              : WjColors.gentle,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: WjTextStyles.caption.copyWith(
            color: WjColors.bgDeep,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
            fontSize: 11.5,
          ),
        ),
      ),
    );
  }
}

class _QuickOptionRow extends StatelessWidget {
  const _QuickOptionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.showDivider = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Row(
              children: [
                Icon(icon, size: 20, color: WjColors.bgMid),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: WjTextStyles.body.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: WjTextStyles.caption,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: WjColors.inkSoft,
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            color: WjColors.pathDot.withValues(alpha: 0.35),
          ),
      ],
    );
  }
}

class _ArrivalCelebrationBanner extends StatelessWidget {
  const _ArrivalCelebrationBanner({
    required this.animation,
    required this.settled,
  });

  final Animation<double> animation;
  final bool settled;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = animation.value;
        final pulse = settled ? 0.0 : (0.5 - 0.5 * math.cos(t * math.pi * 4));
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: WjColors.path,
            border: Border.all(
              color: Color.lerp(
                const Color(0xFFD97706),
                const Color(0xFFF59E0B),
                pulse,
              )!,
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: WjColors.ink.withValues(alpha: 0.14 + 0.08 * pulse),
                blurRadius: 10 + 6 * pulse,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: Color(0xFFFEF3C7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.wb_twilight_rounded,
                  size: 18,
                  color: Color(0xFFB45309),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'You arrived at Home Station',
                  style: WjTextStyles.caption.copyWith(
                    color: WjColors.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              const Icon(
                Icons.auto_awesome_rounded,
                size: 17,
                color: Color(0xFFB45309),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AllStepsUnlockedChip extends StatelessWidget {
  const _AllStepsUnlockedChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFD97706)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.verified_rounded,
            size: 16,
            color: Color(0xFFB45309),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'All steps unlocked — Keep growing',
              style: WjTextStyles.caption.copyWith(
                color: WjColors.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
