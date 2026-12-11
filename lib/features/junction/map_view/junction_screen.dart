import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/audio/audio_service.dart';
import '../../../core/storage/local_profile.dart';
import '../../../core/time/reminder_service.dart';
import '../../../core/update/app_update_service.dart';
import '../../daily/daily_devotional_screen.dart';
import '../../daily/streak_service.dart';
import '../../home_station/home_station_screen.dart';
import '../../levels/level_models.dart';
import '../../levels/level_play_screen.dart';
import '../../onboarding/first_journey/route_lane.dart';
import '../../support/support_project_screen.dart';
import '../stage_progress/progression_service.dart';
import '../stage_progress/stage_config.dart';
import 'junction_map_painter.dart';

/// Home screen: the Junction map with stations, stage palette shifts,
/// calm "A new line is open" banner, and progression readiness.
class JunctionScreen extends ConsumerStatefulWidget {
  const JunctionScreen({super.key});

  @override
  ConsumerState<JunctionScreen> createState() => _JunctionScreenState();
}

class _JunctionScreenState extends ConsumerState<JunctionScreen> {
  String? _selectedStageId;
  bool _playedUnlockBannerSfx = false;

  Future<List<LevelSpec>> _loadPersonalizedLevels(StageConfig stage) async {
    final profile = ref.read(localProfileProvider);
    final topInterests = ((profile?.interests.entries.toList() ?? const [])
          ..sort((a, b) => b.value.compareTo(a.value)))
        .take(2)
        .map((e) => e.key)
        .toList();

    return ref.read(contentRepositoryProvider).levels(
          stage.id,
          lane: profile?.lane,
          topInterests: topInterests,
        );
  }

  /// Launches the very next unfinished walk directly in one tap (no scrolling
  /// through a full list).
  Future<void> _continueStageDirect(
    BuildContext context,
    StageConfig stage,
    List<StageConfig> allStages,
  ) async {
    final audio = ref.read(audioServiceProvider);
    unawaited(audio.play(WjSfx.tap));

    if (stage.id == 'home') {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => HomeStationScreen(stage: stage),
        ),
      );
      return;
    }

    final levels = await _loadPersonalizedLevels(stage);
    if (!context.mounted) return;

    if (levels.isEmpty) {
      _showEmptyStageDialog(context, stage);
      return;
    }

    final profile = ref.read(localProfileProvider);
    final completedIds = (profile?.recentOutcomes[stage.id] ?? const [])
        .where((o) => o.completed)
        .map((o) => o.levelId)
        .toSet();

    final partitioned = partitionStageLevels(levels, completedIds);
    final nextWalk = partitioned.upcoming.isNotEmpty
        ? partitioned.upcoming.first
        : levels.first;

    await _launchLevel(
      context,
      nextWalk,
      stage,
      allStages,
      levels,
      profile?.lane,
    );
  }

  /// Opens the tidy "Walks played" history sheet: shows completed walks for
  /// replay + the current active walk, with future walks gently locked in order.
  Future<void> _openStageWalksHistory(
    BuildContext context,
    StageConfig stage,
    List<StageConfig> allStages,
  ) async {
    final audio = ref.read(audioServiceProvider);
    unawaited(audio.play(WjSfx.tap));

    final levels = await _loadPersonalizedLevels(stage);
    if (!context.mounted) return;
    if (levels.isEmpty) {
      _showEmptyStageDialog(context, stage);
      return;
    }

    final profile = ref.read(localProfileProvider);
    final completedIds = (profile?.recentOutcomes[stage.id] ?? const [])
        .where((o) => o.completed)
        .map((o) => o.levelId)
        .toSet();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: WjColors.path,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StageWalksSheet(
        stage: stage,
        levels: levels,
        completedIds: completedIds,
        onSelectLevel: (lvl) {
          Navigator.of(ctx).pop();
          _launchLevel(context, lvl, stage, allStages, levels, profile?.lane);
        },
      ),
    );
  }

  void _showEmptyStageDialog(BuildContext context, StageConfig stage) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: WjColors.path,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WjRadii.card),
        ),
        title: Text(stage.name, style: WjTextStyles.title),
        content: Text(
          '${stage.name} is open on your Junction. Levels for this line will be added soon.',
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
  }

  Future<void> _launchLevel(
    BuildContext context,
    LevelSpec level,
    StageConfig stage,
    List<StageConfig> allStages,
    List<LevelSpec> stageLevels,
    Lane? lane,
  ) async {
    final switchedStageId = await Navigator.of(context).push<String?>(
      MaterialPageRoute<String?>(
        builder: (_) => LevelPlayScreen(
          level: level,
          stage: stage,
          allStages: allStages,
          stageLevels: stageLevels,
          lane: lane,
        ),
      ),
    );
    if (switchedStageId != null && mounted) {
      setState(() => _selectedStageId = switchedStageId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stagesAsync = ref.watch(stagesCatalogProvider);
    final profile = ref.watch(localProfileProvider);
    final audioSettings = ref.watch(audioSettingsProvider);
    final audio = ref.read(audioServiceProvider);
    final availableUpdate = ref.watch(availableAppUpdateProvider);

    return stagesAsync.when(
      loading: () => const Scaffold(
        body: WjBackground(child: SizedBox.shrink()),
      ),
      error: (err, _) => Scaffold(
        body: WjBackground(
          child: Center(
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load stages: $err'),
              ),
            ),
          ),
        ),
      ),
      data: (stages) {
        final unlockedIds =
            (profile?.unlockedStages ?? const ['arrivals']).toSet();
        final activeId = profile?.stageId ?? stages.first.id;
        final selectedId = _selectedStageId ?? activeId;
        final selectedStage = stages.firstWhere(
          (s) => s.id == selectedId,
          orElse: () => stages.first,
        );
        final selectedIndex = stages.indexOf(selectedStage);
        final isSelectedUnlocked = unlockedIds.contains(selectedStage.id);
        final levelsPlayed = profile?.levelsPlayed[selectedStage.id] ?? 0;
        final recent = profile?.recentOutcomes[selectedStage.id] ?? const [];
        final readiness = ProgressionService.evaluateStage(
          stage: selectedStage,
          levelsPlayedInStage: levelsPlayed,
          recentOutcomes: recent,
        );

        final newlyOpenedId = profile?.newlyOpenedStageId;
        StageConfig? newlyOpenedStage;
        if (newlyOpenedId != null) {
          newlyOpenedStage = stages
              .where((s) => s.id == newlyOpenedId)
              .firstOrNull;
          if (newlyOpenedStage != null && !_playedUnlockBannerSfx) {
            _playedUnlockBannerSfx = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              unawaited(audio.play(WjSfx.unlock));
            });
          }
        } else {
          _playedUnlockBannerSfx = false;
        }

        return Scaffold(
          body: WjBackground(
            glowColor: selectedStage.palette.glowColor,
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 10, 4),
                        child: Row(
                          children: [
                            SvgPicture.asset(
                              'assets/brand/icon/wonder_junction_icon.svg',
                              width: 34,
                              height: 34,
                              semanticsLabel: 'Wonder Junction icon',
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'The Junction',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: WjTextStyles.title.copyWith(
                                      color: WjColors.path,
                                    ),
                                  ),
                                  Text(
                                    '${unlockedIds.length} of ${stages.length} lines open',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: WjTextStyles.caption.copyWith(
                                      color: WjColors.bgGlow,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Tooltip(
                              message: 'Support this project',
                              child: Material(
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
                                  onTap: () {
                                    unawaited(audio.play(WjSfx.tap));
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => const SupportProjectScreen(),
                                      ),
                                    );
                                  },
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
                            ),
                            const SizedBox(width: 2),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: audioSettings.quietMode
                                  ? 'Quiet mode on'
                                  : 'Sound settings',
                              onPressed: () {
                                unawaited(
                                  ref
                                      .read(audioSettingsProvider.notifier)
                                      .setQuietMode(!audioSettings.quietMode),
                                );
                              },
                              icon: Icon(
                                audioSettings.quietMode
                                    ? Icons.volume_off_rounded
                                    : Icons.volume_up_rounded,
                                color: WjColors.path,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Settings',
                              onPressed: () {
                                unawaited(audio.play(WjSfx.tap));
                                context.push('/settings');
                              },
                              icon: const Icon(
                                Icons.settings_rounded,
                                color: WjColors.path,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: WjColors.path.withValues(alpha: 0.26),
                      ),
                      const SizedBox(height: 4),
                      if (availableUpdate != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                          child: _AppUpdateBanner(
                            info: availableUpdate,
                            onUpdate: () {
                              unawaited(audio.play(WjSfx.tap));
                              final uri = Uri.tryParse(
                                availableUpdate.playStoreUrl,
                              );
                              if (uri != null) {
                                unawaited(
                                  launchUrl(
                                    uri,
                                    mode: LaunchMode.externalApplication,
                                  ),
                                );
                              }
                            },
                            onDismiss: () {
                              unawaited(audio.play(WjSfx.tap));
                              unawaited(
                                ref
                                    .read(availableAppUpdateProvider.notifier)
                                    .dismissCurrentUpdate(),
                              );
                            },
                          ),
                        ),
                      if (newlyOpenedStage != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                          child: _NewLineBanner(
                            stageName: newlyOpenedStage.name,
                            onDismiss: () {
                              unawaited(audio.play(WjSfx.tap));
                              unawaited(
                                ref
                                    .read(localProfileProvider.notifier)
                                    .dismissNewLineBanner(),
                              );
                            },
                          ),
                        ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final mapSize =
                                      Size(constraints.maxWidth, 290);
                                  return GestureDetector(
                                    onTapUp: (details) {
                                      final hit =
                                          JunctionMapPainter.hitTestNode(
                                        mapSize,
                                        stages.length,
                                        details.localPosition,
                                      );
                                      if (hit != null) {
                                        final tapped = stages[hit];
                                        unawaited(audio.play(WjSfx.tap));
                                        setState(
                                            () => _selectedStageId = tapped.id);
                                        if (unlockedIds.contains(tapped.id)) {
                                          unawaited(
                                            ref
                                                .read(localProfileProvider
                                                    .notifier)
                                                .selectStage(tapped.id),
                                          );
                                        }
                                      }
                                    },
                                    child: SizedBox(
                                      height: mapSize.height,
                                      width: mapSize.width,
                                      child: Builder(
                                        builder: (_) {
                                          final activeStage = stages.firstWhere(
                                            (s) => s.id == activeId,
                                            orElse: () => stages.first,
                                          );
                                          final activePlayed =
                                              profile?.levelsPlayed[activeId] ??
                                                  0;
                                          final targetProgress =
                                              activeStage.minLevels > 0
                                                  ? (activePlayed /
                                                          activeStage.minLevels)
                                                      .clamp(0.0, 1.0)
                                                  : 0.0;
                                          return TweenAnimationBuilder<double>(
                                            tween: Tween<double>(
                                              end: targetProgress,
                                            ),
                                            duration: const Duration(
                                              milliseconds: 650,
                                            ),
                                            curve: Curves.easeOutCubic,
                                            builder: (_, animProgress, _) =>
                                                CustomPaint(
                                              painter: JunctionMapPainter(
                                                stages: stages,
                                                unlockedStageIds: unlockedIds,
                                                selectedStageId:
                                                    selectedStage.id,
                                                activeStageId: activeId,
                                                growthCount: profile
                                                        ?.totalLevelsCompleted ??
                                                    0,
                                                stageProgress: animProgress,
                                              ),
                                              child: Semantics(
                                                label:
                                                    'Junction map showing ${stages.length} stations',
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 10),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    for (final s in stages) ...[
                                      _StationChip(
                                        stage: s,
                                        unlocked: unlockedIds.contains(s.id),
                                        selected: s.id == selectedStage.id,
                                        onTap: () {
                                          unawaited(audio.play(WjSfx.tap));
                                          setState(
                                              () => _selectedStageId = s.id);
                                          if (unlockedIds.contains(s.id)) {
                                            unawaited(
                                              ref
                                                  .read(localProfileProvider
                                                      .notifier)
                                                  .selectStage(s.id),
                                            );
                                          }
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              _DailyDevotionalCard(
                                stageId: profile?.stageId ?? 'arrivals',
                                streak: profile?.streak ?? const StreakState(),
                                reminder: ref.watch(reminderServiceProvider),
                                onOpenDaily: () {
                                  unawaited(audio.play(WjSfx.tap));
                                  unawaited(openTodaysDevotional(context, ref));
                                },
                                onToggleReminder: () async {
                                  final r = ref.read(reminderServiceProvider);
                                  final rn = ref
                                      .read(reminderServiceProvider.notifier);
                                  unawaited(audio.play(WjSfx.tap));
                                  if (r.enabled) {
                                    await showReminderPrePrompt(
                                      context,
                                      initialTime: r.time,
                                      onAccept: rn.enableWithTime,
                                      onDecline: rn.disable,
                                    );
                                  } else {
                                    await showReminderPrePrompt(
                                      context,
                                      initialTime: r.time,
                                      onAccept: rn.enableWithTime,
                                      onDecline: rn.markPrePromptDeclined,
                                    );
                                  }
                                },
                              ),
                              const SizedBox(height: 12),
                              _StageDetailCard(
                                stage: selectedStage,
                                stageNumber: selectedIndex + 1,
                                totalStages: stages.length,
                                unlocked: isSelectedUnlocked,
                                previousStageName: selectedIndex > 0
                                    ? stages[selectedIndex - 1].name
                                    : null,
                                readiness: readiness,
                                onEnterStage: () => _continueStageDirect(
                                  context,
                                  selectedStage,
                                  stages,
                                ),
                                onOpenHistory: selectedStage.id == 'home'
                                    ? null
                                    : () => _openStageWalksHistory(
                                          context,
                                          selectedStage,
                                          stages,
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
      },
    );
  }
}

class _AppUpdateBanner extends StatelessWidget {
  const _AppUpdateBanner({
    required this.info,
    required this.onUpdate,
    required this.onDismiss,
  });

  final AppUpdateInfo info;
  final VoidCallback onUpdate;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: WjColors.path,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WjColors.bgMid, width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.system_update_rounded,
            color: WjColors.bgMid,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'New update ready (v${info.latestVersion})',
                  style: const TextStyle(
                    fontFamily: WjTextStyles.fontFamily,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: WjColors.ink,
                  ),
                ),
                const Text(
                  'Update on Google Play for the newest puzzles & improvements.',
                  style: WjTextStyles.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: onUpdate,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            child: const Text('Update'),
          ),
          IconButton(
            tooltip: 'Dismiss update notice',
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, color: WjColors.inkSoft),
          ),
        ],
      ),
    );
  }
}

class _NewLineBanner extends StatelessWidget {
  const _NewLineBanner({
    required this.stageName,
    required this.onDismiss,
  });

  final String stageName;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: WjColors.path,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WjColors.accentWarm, width: 1.5),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_rounded,
            color: WjColors.bgMid,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'A new line is open',
                  style: TextStyle(
                    fontFamily: WjTextStyles.fontFamily,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: WjColors.ink,
                  ),
                ),
                Text(
                  '$stageName is now ready whenever you want to visit.',
                  style: WjTextStyles.caption,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss notice',
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, color: WjColors.inkSoft),
          ),
        ],
      ),
    );
  }
}

class _StationChip extends StatelessWidget {
  const _StationChip({
    required this.stage,
    required this.unlocked,
    required this.selected,
    required this.onTap,
  });

  final StageConfig stage;
  final bool unlocked;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${stage.name}, ${unlocked ? "open" : "ahead"}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? WjColors.path
                : WjColors.path.withValues(alpha: unlocked ? 0.85 : 0.35),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? WjColors.ink : WjColors.pathDot,
              width: selected ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                unlocked
                    ? Icons.directions_transit_rounded
                    : Icons.schedule_rounded,
                size: 18,
                color: unlocked ? WjColors.bgMid : WjColors.inkSoft,
              ),
              const SizedBox(width: 6),
              Text(
                stage.name,
                style: WjTextStyles.body.copyWith(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: unlocked ? WjColors.ink : WjColors.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyDevotionalCard extends StatelessWidget {
  const _DailyDevotionalCard({
    required this.stageId,
    required this.streak,
    required this.reminder,
    required this.onOpenDaily,
    required this.onToggleReminder,
  });

  final String stageId;
  final StreakState streak;
  final ReminderSettings reminder;
  final VoidCallback onOpenDaily;
  final VoidCallback onToggleReminder;

  @override
  Widget build(BuildContext context) {
    final status = StreakService.inspectStatus(streak);
    final subtitle = switch (status) {
      StreakStatusKind.completedToday =>
        'Completed today · ${streak.graceDaysLeft} grace ${streak.graceDaysLeft == 1 ? 'day' : 'days'} ready',
      StreakStatusKind.coveredByGrace =>
        'Welcome back! Grace kept your ${streak.count}-day rhythm warm.',
      StreakStatusKind.welcomeBack =>
        'Welcome back! A fresh 2-minute walk awaits.',
      StreakStatusKind.readyNextDay =>
        '${streak.count}-day rhythm · Ready for today’s walk',
      StreakStatusKind.fresh => 'One calm puzzle and reflection each day',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: WjColors.accentWarm.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.wb_sunny_rounded,
                    color: WjColors.ink,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            dailyFeatureTitleForStage(stageId),
                            style: const TextStyle(
                              fontFamily: WjTextStyles.fontFamily,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              color: WjColors.ink,
                            ),
                          ),
                          if (streak.count > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: WjColors.accentWarm,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                streak.count >= 7
                                    ? '${streak.count} Days!'
                                    : '${streak.count}d',
                                style: const TextStyle(
                                  fontFamily: WjTextStyles.fontFamily,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                  color: WjColors.ink,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(subtitle, style: WjTextStyles.caption),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: reminder.enabled
                      ? 'Daily reminder at ${reminder.formattedTime}'
                      : 'Daily reminder',
                  onPressed: onToggleReminder,
                  icon: Icon(
                    reminder.enabled
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded,
                    color: reminder.enabled ? WjColors.bgMid : WjColors.inkSoft,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: onOpenDaily,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                ),
                child: Text(
                  status == StreakStatusKind.completedToday
                      ? 'Revisit Today’s Walk'
                      : 'Open Today’s Walk',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StageDetailCard extends StatelessWidget {
  const _StageDetailCard({
    required this.stage,
    required this.stageNumber,
    required this.totalStages,
    required this.unlocked,
    required this.previousStageName,
    required this.readiness,
    required this.onEnterStage,
    this.onOpenHistory,
  });

  final StageConfig stage;
  final int stageNumber;
  final int totalStages;
  final bool unlocked;
  final String? previousStageName;
  final StageReadiness readiness;
  final VoidCallback onEnterStage;
  final VoidCallback? onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final hasNextRequirement = stage.minLevels > 0;
    final levelRatio = hasNextRequirement
        ? (readiness.levelsPlayed / stage.minLevels).clamp(0.0, 1.0)
        : 1.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: unlocked
                        ? stage.palette.nodeAccent.withValues(alpha: 0.45)
                        : WjColors.gentle,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    unlocked
                        ? Icons.directions_transit_rounded
                        : Icons.route_rounded,
                    color: WjColors.ink,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Station $stageNumber of $totalStages',
                        style: WjTextStyles.caption,
                      ),
                      Text(stage.name, style: WjTextStyles.title),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (unlocked) ...[
              if (hasNextRequirement) ...[
                Text(
                  readiness.levelsPlayed >= stage.minLevels
                      ? '${stage.minLevels}+ walks completed · Next line open'
                      : '${readiness.levelsPlayed} ${readiness.levelsPlayed == 1 ? 'walk' : 'walks'} completed toward the next line',
                  style: WjTextStyles.body,
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: levelRatio,
                    minHeight: 10,
                    backgroundColor: WjColors.gentle,
                    color: WjColors.bgMid,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Readiness ${(readiness.readinessScore * 100).round()}% · Opens smoothly at 65%+',
                  style: WjTextStyles.caption,
                ),
              ] else ...[
                const Text(
                  'You have arrived at the final station on this line.',
                  style: WjTextStyles.body,
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onEnterStage,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text('Continue ${stage.name}'),
                ),
              ),
              if (onOpenHistory != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: onOpenHistory,
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: Text(
                      readiness.levelsPlayed > 0
                          ? 'Walks played (${readiness.levelsPlayed})'
                          : 'View walks',
                    ),
                  ),
                ),
              ],
            ] else ...[
              Text(
                previousStageName != null
                    ? 'Keep walking on $previousStageName to light this line.'
                    : 'Keep walking to light this line.',
                style: WjTextStyles.body,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Partitions stage levels so unfinished walks stay at the top in order
/// and completed walks move behind for optional replay.
({List<LevelSpec> upcoming, List<LevelSpec> completed}) partitionStageLevels(
  List<LevelSpec> levels,
  Set<String> completedIds,
) {
  final upcoming = <LevelSpec>[];
  final completed = <LevelSpec>[];
  for (final lvl in levels) {
    if (completedIds.contains(lvl.id)) {
      completed.add(lvl);
    } else {
      upcoming.add(lvl);
    }
  }
  return (upcoming: upcoming, completed: completed);
}

/// Bottom sheet listing a stage's walks with the next unfinished walk always
/// pinned at the top and finished walks tucked behind in a collapsible section.
class StageWalksSheet extends StatelessWidget {
  const StageWalksSheet({
    super.key,
    required this.stage,
    required this.levels,
    required this.completedIds,
    required this.onSelectLevel,
  });

  final StageConfig stage;
  final List<LevelSpec> levels;
  final Set<String> completedIds;
  final ValueChanged<LevelSpec> onSelectLevel;

  IconData _iconForType(String t) => switch (t) {
        'path' => Icons.route_rounded,
        'assembly' => Icons.text_fields_rounded,
        'scenario' => Icons.forum_rounded,
        'sort' => Icons.swap_horiz_rounded,
        'connect' => Icons.hub_rounded,
        'phrase' => Icons.auto_fix_high_rounded,
        'order' => Icons.format_list_numbered_rounded,
        'stones' => Icons.grid_view_rounded,
        _ => Icons.extension_rounded,
      };

  String _labelForType(String t) => switch (t) {
        'path' => 'PATH',
        'assembly' => 'PHRASE BUILDER',
        'scenario' => 'CHOICE',
        'sort' => 'SORT & RELEASE',
        'connect' => 'CONNECT PAIRS',
        'phrase' => 'COMPLETE THOUGHT',
        'order' => 'JOURNEY STEPS',
        'stones' => 'STEPPING STONES',
        _ => t.toUpperCase(),
      };

  Widget _buildWalkTile(
    LevelSpec lvl, {
    required bool done,
    bool isUpNext = false,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 6,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          width: isUpNext ? 1.6 : 1.0,
          color: isUpNext
              ? WjColors.bgMid
              : done
                  ? WjColors.bgMid.withValues(alpha: 0.45)
                  : WjColors.pathDot.withValues(alpha: 0.5),
        ),
      ),
      tileColor: done ? WjColors.gentle : Colors.white,
      leading: Icon(
        done ? Icons.check_circle_rounded : _iconForType(lvl.puzzle.type),
        color: WjColors.bgMid,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              lvl.title,
              style: WjTextStyles.body.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (isUpNext) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: WjColors.bgMid.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Up next',
                style: WjTextStyles.caption.copyWith(
                  color: WjColors.bgMid,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        '${_labelForType(lvl.puzzle.type)} · ~${(lvl.durationSec / 60).round()} min',
        style: WjTextStyles.caption,
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: WjColors.inkSoft,
      ),
      onTap: () => onSelectLevel(lvl),
    );
  }

  @override
  Widget build(BuildContext context) {
    final partitioned = partitionStageLevels(levels, completedIds);
    final upcoming = partitioned.upcoming;
    final completed = partitioned.completed;

    final completedWord = completed.length == 1 ? 'walk' : 'walks';
    final subtitle = completed.isEmpty
        ? 'Short 2–3 minute puzzles paired with a quiet reflection.'
        : upcoming.isEmpty
            ? 'All walks completed · Tap any walk below to revisit.'
            : '${completed.length} $completedWord completed · Take the next step at your own pace.';

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.9,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stage.name,
                style: WjTextStyles.title,
              ),
              const SizedBox(height: 4),
              Text(subtitle, style: WjTextStyles.caption),
              const SizedBox(height: 14),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  children: [
                    if (upcoming.isNotEmpty) ...[
                      _buildWalkTile(
                        upcoming.first,
                        done: false,
                        isUpNext: true,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (upcoming.length > 1) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: WjColors.gentle.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: WjColors.pathDot.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: WjColors.inkSoft,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Next walks unlock one step at a time as you finish each walk.',
                                style: WjTextStyles.caption,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (completed.isNotEmpty)
                      Theme(
                        data: Theme.of(ctx).copyWith(
                          dividerColor: Colors.transparent,
                        ),
                        child: ExpansionTile(
                          initiallyExpanded: upcoming.isEmpty,
                          tilePadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          childrenPadding: const EdgeInsets.only(top: 6),
                          leading: const Icon(
                            Icons.check_circle_outline_rounded,
                            color: WjColors.bgMid,
                          ),
                          title: Text(
                            'Completed (${completed.length})',
                            style: WjTextStyles.body.copyWith(
                              fontWeight: FontWeight.w700,
                              color: WjColors.inkSoft,
                            ),
                          ),
                          subtitle: upcoming.isNotEmpty
                              ? const Text(
                                  'Tap to revisit finished walks',
                                  style: WjTextStyles.caption,
                                )
                              : null,
                          children: [
                            for (final lvl in completed) ...[
                              _buildWalkTile(lvl, done: true),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
