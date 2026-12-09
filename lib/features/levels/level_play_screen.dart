import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/storage/local_profile.dart';
import '../decision/open_the_door_screen.dart';
import '../home_station/home_station_screen.dart';
import '../junction/map_view/junction_screen.dart';
import '../junction/stage_progress/progression_service.dart';
import '../junction/stage_progress/stage_config.dart';
import '../onboarding/first_journey/route_lane.dart';
import '../puzzles/engine/puzzle_controller.dart';
import '../puzzles/engine/puzzle_models.dart';
import '../puzzles/engine/puzzle_session_shell.dart';
import '../reflection/reflection_card.dart';
import 'level_models.dart';

/// Full 2–3 minute level loop: intro + puzzle -> ReflectionCard -> outcome saved
/// -> seamlessly continues into the next unfinished walk (or celebrates a newly
/// unlocked station / offers "Open the Door" after Bridge Line walk 13).
class LevelPlayScreen extends ConsumerStatefulWidget {
  const LevelPlayScreen({
    super.key,
    required this.level,
    required this.stage,
    required this.allStages,
    this.stageLevels = const [],
    this.lane,
  });

  final LevelSpec level;
  final StageConfig stage;
  final List<StageConfig> allStages;
  final List<LevelSpec> stageLevels;
  final Lane? lane;

  @override
  ConsumerState<LevelPlayScreen> createState() => _LevelPlayScreenState();
}

class _LevelPlayScreenState extends ConsumerState<LevelPlayScreen> {
  late LevelSpec _currentLevel;
  late PuzzleController _ctrl;
  final ScrollController _scrollCtrl = ScrollController();
  PuzzleResult? _puzzleResult;
  StageConfig? _unlockedNextStage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _currentLevel = widget.level;
    _ctrl = _createControllerFor(_currentLevel);
  }

  PuzzleController _createControllerFor(LevelSpec level) {
    final hintAfter =
        (level.puzzle.params['hintAfterMisses'] as num?)?.toInt() ?? 3;
    return PuzzleController(
      audio: ref.read(audioServiceProvider),
      hintAfterMisses: hintAfter,
      onFinished: (res) {
        if (!mounted) return;
        setState(() => _puzzleResult = res);
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(0);
        }
      },
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  LevelSpec? _findNextUnfinishedLevel(String justFinishedId) {
    if (widget.stageLevels.isEmpty) return null;
    final profile = ref.read(localProfileProvider);
    final completedIds = (profile?.recentOutcomes[widget.stage.id] ?? const [])
        .where((o) => o.completed)
        .map((o) => o.levelId)
        .toSet()
      ..add(justFinishedId);
    final upcoming =
        partitionStageLevels(widget.stageLevels, completedIds).upcoming;
    return upcoming.isNotEmpty ? upcoming.first : null;
  }

  void _advanceToLevel(LevelSpec next) {
    final oldCtrl = _ctrl;
    setState(() {
      _currentLevel = next;
      _ctrl = _createControllerFor(next);
      _puzzleResult = null;
      _unlockedNextStage = null;
      _saving = false;
    });
    oldCtrl.dispose();
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.jumpTo(0);
    }
  }

  void _advanceOrReturnToJunction(String justFinishedId) {
    if (!mounted) return;
    final next = _findNextUnfinishedLevel(justFinishedId);
    if (next != null) {
      _advanceToLevel(next);
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _recordAndOptionallyContinue({
    required bool curiosityTapped,
    required bool bibleContextExpanded,
    required bool reflectionCompleted,
    required bool pauseToJunction,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);

    final prevUnlocked =
        (ref.read(localProfileProvider)?.unlockedStages ?? const <String>[])
            .toSet();
    final puzzleRes = _puzzleResult;
    final completed =
        puzzleRes != null && !puzzleRes.skipped && puzzleRes.correct;
    final finishedId = _currentLevel.id;

    await ref.read(localProfileProvider.notifier).recordLevelOutcome(
          stages: widget.allStages,
          outcome: LevelOutcomeRecord(
            levelId: finishedId,
            stageId: widget.stage.id,
            completed: completed,
            curiosityTapped:
                curiosityTapped || (puzzleRes?.curiosityTaps ?? 0) > 0,
            reflectionCompleted: reflectionCompleted,
            bibleContextExpanded: bibleContextExpanded,
            interestTags: _currentLevel.interestTags,
            recordedAt: DateTime.now().toUtc(),
          ),
        );

    if (!mounted) return;

    if (pauseToJunction) {
      Navigator.of(context).pop();
      return;
    }

    // Check if completing this walk just opened a brand-new station line.
    final updatedProfile = ref.read(localProfileProvider);
    final newStageId = updatedProfile?.newlyOpenedStageId;
    if (newStageId != null && !prevUnlocked.contains(newStageId)) {
      final opened =
          widget.allStages.where((s) => s.id == newStageId).firstOrNull;
      if (opened != null) {
        unawaited(ref.read(audioServiceProvider).play(WjSfx.unlock));
        setState(() {
          _saving = false;
          _unlockedNextStage = opened;
        });
        return;
      }
    }

    // Right after Bridge Line's "A Gentle Knock" (Revelation 3:20), invite the
    // player into the quiet private "Open the Door" personal surrender moment.
    if (finishedId == 'bri-013' && updatedProfile?.surrenderedAt == null) {
      setState(() => _saving = false);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OpenTheDoorScreen(
            onContinueWalking: () => _advanceOrReturnToJunction(finishedId),
          ),
        ),
      );
      return;
    }

    _advanceOrReturnToJunction(finishedId);
  }

  Future<void> _exploreUnlockedStage(StageConfig stage) async {
    unawaited(ref.read(audioServiceProvider).play(WjSfx.tap));
    await ref.read(localProfileProvider.notifier).selectStage(stage.id);
    await ref.read(localProfileProvider.notifier).dismissNewLineBanner();
    if (!mounted) return;
    if (stage.id == 'home') {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => HomeStationScreen(stage: stage),
        ),
      );
      return;
    }
    Navigator.of(context).pop(stage.id);
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(puzzleRegistryProvider);
    final engine = registry[_currentLevel.puzzle.type];
    final inReflection = _puzzleResult != null && _unlockedNextStage == null;
    final inStageUnlock = _unlockedNextStage != null;

    return Scaffold(
      body: WjBackground(
        glowColor: widget.stage.palette.glowColor,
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
                                widget.stage.name,
                                style: WjTextStyles.caption.copyWith(
                                  color: WjColors.bgGlow,
                                ),
                              ),
                              Text(
                                _currentLevel.title,
                                style: WjTextStyles.title.copyWith(
                                  color: WjColors.path,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (!inReflection && !inStageUnlock) ...[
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
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      child: inStageUnlock
                          ? _NewLineUnlockedCard(
                              unlockedStage: _unlockedNextStage!,
                              currentStageName: widget.stage.name,
                              hasMoreHere:
                                  _findNextUnfinishedLevel(_currentLevel.id) !=
                                      null,
                              onExploreNew: () =>
                                  _exploreUnlockedStage(_unlockedNextStage!),
                              onKeepHere: () =>
                                  _advanceOrReturnToJunction(_currentLevel.id),
                            )
                          : inReflection
                              ? ReflectionCard(
                                  key: ValueKey('refl_${_currentLevel.id}'),
                                  stageId: widget.stage.id,
                                  lane: widget.lane,
                                  wisdomLine:
                                      _currentLevel.wisdomFor(widget.lane),
                                  reflection: _currentLevel.reflection,
                                  onDone: ({
                                    required curiosityTapped,
                                    required bibleContextExpanded,
                                    required reflectionCompleted,
                                  }) =>
                                      _recordAndOptionallyContinue(
                                    curiosityTapped: curiosityTapped,
                                    bibleContextExpanded: bibleContextExpanded,
                                    reflectionCompleted: reflectionCompleted,
                                    pauseToJunction: false,
                                  ),
                                  onPauseToJunction:
                                      widget.stageLevels.isNotEmpty
                                          ? () => _recordAndOptionallyContinue(
                                                curiosityTapped: false,
                                                bibleContextExpanded: false,
                                                reflectionCompleted: true,
                                                pauseToJunction: true,
                                              )
                                          : null,
                                )
                              : engine == null
                                  ? Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Text(
                                          'Unsupported puzzle type: ${_currentLevel.puzzle.type}',
                                        ),
                                      ),
                                    )
                                  : KeyedSubtree(
                                      key: ValueKey('puz_${_currentLevel.id}'),
                                      child: AnimatedBuilder(
                                        animation: _ctrl,
                                        builder: (context, _) {
                                          return Card(
                                            child: Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    _currentLevel
                                                        .introFor(widget.lane),
                                                    style: WjTextStyles.verse,
                                                  ),
                                                  const SizedBox(height: 16),
                                                  engine.build(
                                                    context,
                                                    _currentLevel.puzzle,
                                                    _ctrl,
                                                  ),
                                                  if (_ctrl.nudgeMessage !=
                                                      null) ...[
                                                    const SizedBox(height: 14),
                                                    _LevelGentleBanner(
                                                      message:
                                                          _ctrl.nudgeMessage!,
                                                      showHint:
                                                          _ctrl.hintSuggested,
                                                      onHint: _ctrl.hint,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          );
                                        },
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

class _NewLineUnlockedCard extends StatelessWidget {
  const _NewLineUnlockedCard({
    required this.unlockedStage,
    required this.currentStageName,
    required this.hasMoreHere,
    required this.onExploreNew,
    required this.onKeepHere,
  });

  final StageConfig unlockedStage;
  final String currentStageName;
  final bool hasMoreHere;
  final VoidCallback onExploreNew;
  final VoidCallback onKeepHere;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.auto_awesome_rounded,
              color: WjColors.bgMid,
              size: 44,
            ),
            const SizedBox(height: 12),
            const Text(
              'A new line is open!',
              textAlign: TextAlign.center,
              style: WjTextStyles.display,
            ),
            const SizedBox(height: 8),
            Text(
              '${unlockedStage.name} is now ready on your Junction with fresh puzzles and deeper reflections.',
              textAlign: TextAlign.center,
              style: WjTextStyles.body,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onExploreNew,
              icon: const Icon(Icons.directions_transit_rounded),
              label: Text('Explore ${unlockedStage.name}'),
            ),
            if (hasMoreHere) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: onKeepHere,
                child: Text('Keep walking in $currentStageName'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LevelGentleBanner extends StatelessWidget {
  const _LevelGentleBanner({
    required this.message,
    required this.showHint,
    required this.onHint,
  });

  final String message;
  final bool showHint;
  final VoidCallback onHint;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: WjColors.gentle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WjColors.pathDot.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.spa_rounded, color: WjColors.bgMid, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: WjTextStyles.body)),
          if (showHint)
            TextButton(onPressed: onHint, child: const Text('Show hint')),
        ],
      ),
    );
  }
}
