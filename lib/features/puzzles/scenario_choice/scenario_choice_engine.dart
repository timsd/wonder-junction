import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

class _ScenarioChoiceOption {
  const _ScenarioChoiceOption({
    required this.text,
    required this.outcome,
    required this.wise,
  });

  final String text;
  final String outcome;
  final bool wise;
}

/// Scenario choice puzzle (`references/content-schema.md` §3).
///
/// Every choice shows a gentle outcome; no choice is shamed.
class ScenarioChoiceEngine implements PuzzleEngine {
  @override
  String get type => 'scenario';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final prompt = spec.params['prompt'] as String? ?? '';
    final choices = (spec.params['choices'] as List<dynamic>? ?? const [])
        .map((e) {
          final m = e as Map<String, dynamic>;
          return _ScenarioChoiceOption(
            text: m['text'] as String,
            outcome: m['outcome'] as String,
            wise: m['wise'] as bool? ?? false,
          );
        })
        .toList(growable: false);

    return _ScenarioChoiceWidget(
      prompt: prompt,
      choices: choices,
      ctrl: ctrl,
    );
  }
}

class _ScenarioChoiceWidget extends StatefulWidget {
  const _ScenarioChoiceWidget({
    required this.prompt,
    required this.choices,
    required this.ctrl,
  });

  final String prompt;
  final List<_ScenarioChoiceOption> choices;
  final PuzzleController ctrl;

  @override
  State<_ScenarioChoiceWidget> createState() => _ScenarioChoiceWidgetState();
}

class _ScenarioChoiceWidgetState extends State<_ScenarioChoiceWidget> {
  int? _selectedIdx;
  int? _hintIdx;

  @override
  void initState() {
    super.initState();
    widget.ctrl.registerHintHandler(_handleHint);
  }

  void _handleHint() {
    final wiseIdx = widget.choices.indexWhere((c) => c.wise);
    if (wiseIdx >= 0) {
      setState(() => _hintIdx = wiseIdx);
    }
  }

  void _selectChoice(int idx) {
    if (widget.ctrl.completed) return;
    final choice = widget.choices[idx];
    setState(() => _selectedIdx = idx);

    if (choice.wise) {
      widget.ctrl.clearNudge();
      widget.ctrl.onCorrect();
    } else {
      widget.ctrl.onGentleMiss(
        nudge: 'Notice how that feels — you can also explore another response.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected =
        _selectedIdx != null ? widget.choices[_selectedIdx!] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.prompt.isNotEmpty) ...[
          Text(widget.prompt, style: WjTextStyles.body),
          const SizedBox(height: 16),
        ],
        for (var i = 0; i < widget.choices.length; i++) ...[
          _ScenarioTile(
            text: widget.choices[i].text,
            selected: _selectedIdx == i,
            hinted: _hintIdx == i,
            onTap: () => _selectChoice(i),
          ),
          const SizedBox(height: 10),
        ],
        if (selected != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: selected.wise
                  ? WjColors.figureLight.withValues(alpha: 0.35)
                  : WjColors.gentle,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected.wise ? WjColors.bgMid : WjColors.pathDot,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      selected.wise
                          ? Icons.auto_awesome_rounded
                          : Icons.chat_bubble_outline_rounded,
                      color: WjColors.bgMid,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(selected.outcome, style: WjTextStyles.body),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (selected.wise)
                  FilledButton(
                    onPressed: () => widget.ctrl.onComplete(correct: true),
                    child: const Text('Finish'),
                  )
                else
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => widget.ctrl.onComplete(correct: true),
                      child: const Text('Continue anyway'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ScenarioTile extends StatelessWidget {
  const _ScenarioTile({
    required this.text,
    required this.selected,
    required this.hinted,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final bool hinted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: text,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: WjMotion.fast,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: selected
                ? WjColors.gentle
                : hinted
                    ? WjColors.accentWarm.withValues(alpha: 0.25)
                    : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected || hinted
                  ? WjColors.bgMid
                  : WjColors.pathDot.withValues(alpha: 0.5),
              width: selected || hinted ? 2.0 : 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? WjColors.bgMid : WjColors.inkSoft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: WjTextStyles.body.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
