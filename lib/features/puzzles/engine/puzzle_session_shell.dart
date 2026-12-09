import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/audio/audio_service.dart';
import '../calm_sort/calm_sort_engine.dart';
import '../complete_phrase/complete_phrase_engine.dart';
import '../connect_pair/connect_pair_engine.dart';
import '../path_puzzle/path_puzzle_engine.dart';
import '../scenario_choice/scenario_choice_engine.dart';
import '../sequence_order/sequence_order_engine.dart';
import '../stepping_stones/stepping_stones_engine.dart';
import '../word_assembly/word_assembly_engine.dart';
import 'puzzle_controller.dart';
import 'puzzle_engine.dart';
import 'puzzle_models.dart';

final puzzleRegistryProvider = Provider<Map<String, PuzzleEngine>>((ref) {
  final engines = <PuzzleEngine>[
    PathPuzzleEngine(),
    WordAssemblyEngine(),
    ScenarioChoiceEngine(),
    CalmSortEngine(),
    ConnectPairEngine(),
    CompletePhraseEngine(),
    SequenceOrderEngine(),
    SteppingStonesEngine(),
  ];
  return {for (final e in engines) e.type: e};
});

/// Calm host shell for playing any [PuzzleSpec] with gentle nudges,
/// optional hints after 3 misses, and skip support.
class PuzzleSessionShell extends ConsumerStatefulWidget {
  const PuzzleSessionShell({
    super.key,
    required this.title,
    required this.intro,
    required this.spec,
    required this.onComplete,
    this.glowColor = WjColors.bgGlow,
  });

  final String title;
  final String intro;
  final PuzzleSpec spec;
  final void Function(PuzzleResult result) onComplete;
  final Color glowColor;

  @override
  ConsumerState<PuzzleSessionShell> createState() => _PuzzleSessionShellState();
}

class _PuzzleSessionShellState extends ConsumerState<PuzzleSessionShell> {
  late final PuzzleController _ctrl;
  PuzzleResult? _result;

  @override
  void initState() {
    super.initState();
    final hintAfter =
        (widget.spec.params['hintAfterMisses'] as num?)?.toInt() ?? 3;
    _ctrl = PuzzleController(
      audio: ref.read(audioServiceProvider),
      hintAfterMisses: hintAfter,
      onFinished: (res) {
        if (!mounted) return;
        setState(() => _result = res);
      },
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(puzzleRegistryProvider);
    final engine = registry[widget.spec.type];

    return Scaffold(
      body: WjBackground(
        glowColor: widget.glowColor,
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
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: WjColors.path,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            widget.title,
                            style: WjTextStyles.title.copyWith(
                              color: WjColors.path,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_result == null) ...[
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
                    child: _result != null
                        ? _PuzzleCompletedCard(
                            result: _result!,
                            onContinue: () => widget.onComplete(_result!),
                          )
                        : engine == null
                            ? Center(
                                child: Card(
                                  margin: const EdgeInsets.all(24),
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      'Unsupported puzzle type: ${widget.spec.type}',
                                    ),
                                  ),
                                ),
                              )
                            : AnimatedBuilder(
                                animation: _ctrl,
                                builder: (context, _) {
                                  return SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      8,
                                      20,
                                      24,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Card(
                                          child: Padding(
                                            padding: const EdgeInsets.all(20),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  widget.intro,
                                                  style: WjTextStyles.verse,
                                                ),
                                                const SizedBox(height: 16),
                                                engine.build(
                                                  context,
                                                  widget.spec,
                                                  _ctrl,
                                                ),
                                                if (_ctrl.nudgeMessage !=
                                                    null) ...[
                                                  const SizedBox(height: 14),
                                                  _GentleNudgeBanner(
                                                    message:
                                                        _ctrl.nudgeMessage!,
                                                    showHintAction:
                                                        _ctrl.hintSuggested,
                                                    onHint: _ctrl.hint,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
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

class _GentleNudgeBanner extends StatelessWidget {
  const _GentleNudgeBanner({
    required this.message,
    required this.showHintAction,
    required this.onHint,
  });

  final String message;
  final bool showHintAction;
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
          const Icon(
            Icons.spa_rounded,
            color: WjColors.bgMid,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: WjTextStyles.body),
          ),
          if (showHintAction)
            TextButton(
              onPressed: onHint,
              child: const Text('Show hint'),
            ),
        ],
      ),
    );
  }
}

class _PuzzleCompletedCard extends StatelessWidget {
  const _PuzzleCompletedCard({
    required this.result,
    required this.onContinue,
  });

  final PuzzleResult result;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  color: WjColors.bgMid,
                  size: 40,
                ),
                const SizedBox(height: 12),
                Text(
                  result.skipped ? 'Step set aside calmly' : 'Path joined',
                  textAlign: TextAlign.center,
                  style: WjTextStyles.display,
                ),
                const SizedBox(height: 8),
                Text(
                  result.skipped
                      ? 'You can revisit this puzzle anytime from your Junction.'
                      : 'Take a quiet breath before stepping on.',
                  textAlign: TextAlign.center,
                  style: WjTextStyles.body,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onContinue,
                  child: const Text('Return to Junction'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
