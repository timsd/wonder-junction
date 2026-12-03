import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/storage/local_profile.dart';
import '../junction/stage_progress/progression_service.dart';
import '../junction/stage_progress/stage_config.dart';
import '../onboarding/first_journey/route_lane.dart';
import '../puzzles/engine/puzzle_controller.dart';
import '../puzzles/engine/puzzle_models.dart';
import '../puzzles/engine/puzzle_session_shell.dart';
import '../reflection/reflection_card.dart';
import 'level_models.dart';

/// Full 2–3 minute level loop: intro + puzzle -> ReflectionCard -> outcome saved.
class LevelPlayScreen extends ConsumerStatefulWidget {
  const LevelPlayScreen({
    super.key,
    required this.level,
    required this.stage,
    required this.allStages,
    this.lane,
  });

  final LevelSpec level;
  final StageConfig stage;
  final List<StageConfig> allStages;
  final Lane? lane;

  @override
  ConsumerState<LevelPlayScreen> createState() => _LevelPlayScreenState();
}

class _LevelPlayScreenState extends ConsumerState<LevelPlayScreen> {
  late final PuzzleController _ctrl;
  PuzzleResult? _puzzleResult;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final hintAfter =
        (widget.level.puzzle.params['hintAfterMisses'] as num?)?.toInt() ?? 3;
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

    final puzzleRes = _puzzleResult;
    final completed = puzzleRes != null && !puzzleRes.skipped && puzzleRes.correct;

    await ref.read(localProfileProvider.notifier).recordLevelOutcome(
          stages: widget.allStages,
          outcome: LevelOutcomeRecord(
            levelId: widget.level.id,
            stageId: widget.stage.id,
            completed: completed,
            curiosityTapped:
                curiosityTapped || (puzzleRes?.curiosityTaps ?? 0) > 0,
            reflectionCompleted: reflectionCompleted,
            bibleContextExpanded: bibleContextExpanded,
            interestTags: widget.level.interestTags,
            recordedAt: DateTime.now().toUtc(),
          ),
        );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(puzzleRegistryProvider);
    final engine = registry[widget.level.puzzle.type];
    final inReflection = _puzzleResult != null;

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
                                widget.level.title,
                                style: WjTextStyles.title.copyWith(
                                  color: WjColors.path,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (!inReflection) ...[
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
                      child: inReflection
                          ? ReflectionCard(
                              stageId: widget.stage.id,
                              wisdomLine: widget.level.wisdomFor(widget.lane),
                              reflection: widget.level.reflection,
                              onDone: _finishReflection,
                            )
                          : engine == null
                              ? Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      'Unsupported puzzle type: ${widget.level.puzzle.type}',
                                    ),
                                  ),
                                )
                              : AnimatedBuilder(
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
                                              widget.level.introFor(widget.lane),
                                              style: WjTextStyles.verse,
                                            ),
                                            const SizedBox(height: 16),
                                            engine.build(
                                              context,
                                              widget.level.puzzle,
                                              _ctrl,
                                            ),
                                            if (_ctrl.nudgeMessage != null) ...[
                                              const SizedBox(height: 14),
                                              _LevelGentleBanner(
                                                message: _ctrl.nudgeMessage!,
                                                showHint: _ctrl.hintSuggested,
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
                ],
              ),
            ),
          ),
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
