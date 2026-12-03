import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/storage/local_profile.dart';
import '../../core/time/reminder_service.dart';
import '../levels/level_models.dart';
import '../puzzles/engine/puzzle_controller.dart';
import '../puzzles/engine/puzzle_models.dart';
import '../puzzles/engine/puzzle_session_shell.dart';
import '../reflection/reflection_card.dart';
import 'daily_devotional_repository.dart';
import 'streak_service.dart';

/// Returns `'Daily Walk'` while in early discovery stages (`arrivals` /
/// `crossroads`), shifting to `'Daily Devotional'` from `lantern` onward.
String dailyFeatureTitleForStage(String stageId) {
  return (stageId == 'arrivals' || stageId == 'crossroads')
      ? 'Daily Walk'
      : 'Daily Devotional';
}

/// Daily walk / devotional puzzle + reflection + healthy grace-day streak screen.
class DailyDevotionalScreen extends ConsumerStatefulWidget {
  const DailyDevotionalScreen({
    super.key,
    required this.devotional,
    this.nowOverride,
  });

  final LevelSpec devotional;
  final DateTime? nowOverride;

  @override
  ConsumerState<DailyDevotionalScreen> createState() =>
      _DailyDevotionalScreenState();
}

class _DailyDevotionalScreenState extends ConsumerState<DailyDevotionalScreen> {
  late final PuzzleController _ctrl;
  PuzzleResult? _puzzleResult;
  StreakUpdate? _streakUpdate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final hintAfter =
        (widget.devotional.puzzle.params['hintAfterMisses'] as num?)?.toInt() ??
            3;
    _ctrl = PuzzleController(
      audio: ref.read(audioServiceProvider),
      hintAfterMisses: hintAfter,
      onFinished: (res) {
        if (!mounted) return;
        setState(() => _puzzleResult = res);
      },
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _finishReflection({
    required bool curiosityTapped,
    required bool bibleContextExpanded,
    required bool reflectionCompleted,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);

    final update = await ref
        .read(localProfileProvider.notifier)
        .recordDailyCompletion(now: widget.nowOverride);

    if (update != null &&
        update.kind != StreakAdvanceKind.alreadyCompletedToday) {
      unawaited(ref.read(audioServiceProvider).play(WjSfx.streak));
    }

    if (!mounted) return;
    setState(() {
      _saving = false;
      _streakUpdate = update ??
          StreakUpdate(
            state: StreakService.recordCompletion(
              const StreakState(),
              now: widget.nowOverride,
            ).state,
            kind: StreakAdvanceKind.started,
            graceUsed: 0,
            message: 'Day 1 complete — glad you took a quiet moment today.',
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(puzzleRegistryProvider);
    final engine = registry[widget.devotional.puzzle.type];
    final reminder = ref.watch(reminderServiceProvider);
    final currentStageId =
        ref.watch(localProfileProvider)?.stageId ?? 'arrivals';
    final inReflection = _puzzleResult != null && _streakUpdate == null;
    final inCelebration = _streakUpdate != null;

    return Scaffold(
      body: WjBackground(
        glowColor: WjColors.stageSunrise,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Back to Junction',
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dailyFeatureTitleForStage(currentStageId),
                                style: WjTextStyles.caption.copyWith(
                                  color: WjColors.bgGlow,
                                ),
                              ),
                              Text(
                                widget.devotional.title,
                                style: WjTextStyles.title.copyWith(
                                  color: WjColors.path,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (!inReflection && !inCelebration) ...[
                          TextButton.icon(
                            onPressed: _ctrl.hint,
                            style: TextButton.styleFrom(
                              foregroundColor: WjColors.bgGlow,
                              minimumSize: const Size(48, 48),
                            ),
                            icon: const Icon(Icons.lightbulb_outline_rounded),
                            label: const Text('Hint'),
                          ),
                          TextButton(
                            onPressed: _ctrl.skip,
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  WjColors.path.withValues(alpha: 0.85),
                              minimumSize: const Size(48, 48),
                            ),
                            child: const Text('Skip'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: inCelebration
                          ? _DailyStreakCard(
                              stageId: currentStageId,
                              update: _streakUpdate!,
                              reminder: reminder,
                              onEnableReminder: () async {
                                final notifier =
                                    ref.read(reminderServiceProvider.notifier);
                                await showReminderPrePrompt(
                                  context,
                                  initialTime: reminder.time,
                                  onAccept: notifier.enableWithTime,
                                  onDecline: notifier.markPrePromptDeclined,
                                );
                              },
                              onDone: () => Navigator.of(context).pop(),
                            )
                          : inReflection
                              ? ReflectionCard(
                                  stageId: currentStageId,
                                  wisdomLine:
                                      widget.devotional.reflection.wisdomLine,
                                  reflection: widget.devotional.reflection,
                                  onDone: _finishReflection,
                                )
                              : engine == null
                                  ? Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Text(
                                          'Unsupported puzzle type: ${widget.devotional.puzzle.type}',
                                        ),
                                      ),
                                    )
                                  : AnimatedBuilder(
                                      animation: _ctrl,
                                      builder: (context, _) => Card(
                                        child: Padding(
                                          padding: const EdgeInsets.all(20),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                widget.devotional.intro,
                                                style: WjTextStyles.verse,
                                              ),
                                              const SizedBox(height: 16),
                                              engine.build(
                                                context,
                                                widget.devotional.puzzle,
                                                _ctrl,
                                              ),
                                              if (_ctrl.nudgeMessage !=
                                                  null) ...[
                                                const SizedBox(height: 14),
                                                Container(
                                                  width: double.infinity,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 14,
                                                    vertical: 12,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: WjColors.gentle,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14),
                                                    border: Border.all(
                                                      color: WjColors.pathDot
                                                          .withValues(
                                                              alpha: 0.6),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    children: [
                                                      const Icon(
                                                        Icons.spa_rounded,
                                                        color: WjColors.bgMid,
                                                        size: 20,
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Text(
                                                          _ctrl.nudgeMessage!,
                                                          style:
                                                              WjTextStyles.body,
                                                        ),
                                                      ),
                                                      if (_ctrl.hintSuggested)
                                                        TextButton(
                                                          onPressed: _ctrl.hint,
                                                          child: const Text(
                                                              'Show hint'),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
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

class _DailyStreakCard extends StatelessWidget {
  const _DailyStreakCard({
    required this.stageId,
    required this.update,
    required this.reminder,
    required this.onEnableReminder,
    required this.onDone,
  });

  final String stageId;
  final StreakUpdate update;
  final ReminderSettings reminder;
  final Future<void> Function() onEnableReminder;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final s = update.state;
    final sevenDaysBadge = s.count >= 7;
    final earlyStage = stageId == 'arrivals' || stageId == 'crossroads';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: WjColors.accentWarm.withValues(alpha: 0.35),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.wb_sunny_rounded,
                color: WjColors.ink,
                size: 38,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              sevenDaysBadge
                  ? (earlyStage
                      ? '${s.count}-Day Calm Walk!'
                      : '${s.count} Days in the Word!')
                  : '${s.count}-Day Rhythm',
              textAlign: TextAlign.center,
              style: WjTextStyles.display,
            ),
            const SizedBox(height: 8),
            Text(
              update.message,
              textAlign: TextAlign.center,
              style: WjTextStyles.verse,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: WjColors.gentle,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    color: WjColors.bgMid,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${s.graceDaysLeft} grace ${s.graceDaysLeft == 1 ? 'day' : 'days'} left · Life happens, your rhythm stays kind.',
                      style: WjTextStyles.caption.copyWith(color: WjColors.ink),
                    ),
                  ),
                ],
              ),
            ),
            if (!reminder.prePromptShown && !reminder.enabled) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onEnableReminder,
                icon: const Icon(Icons.notifications_none_rounded),
                label: const Text('Set a gentle daily reminder'),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onDone,
              child: const Text('Back to Junction'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Helper to load today's devotional and push [DailyDevotionalScreen].
Future<void> openTodaysDevotional(
  BuildContext context,
  WidgetRef ref, {
  DateTime? now,
}) async {
  final devotional =
      await ref.read(dailyDevotionalRepositoryProvider).forDate(
            now ?? DateTime.now(),
          );
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DailyDevotionalScreen(
        devotional: devotional,
        nowOverride: now,
      ),
    ),
  );
}
