import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

/// Journey-step ordering puzzle (`type: 'order'`).
///
/// Players tap cards in their natural story or wisdom sequence to light up a
/// numbered milestone path from start to finish.
class SequenceOrderEngine implements PuzzleEngine {
  @override
  String get type => 'order';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final prompt = spec.params['prompt'] as String? ??
        'Tap the steps in order to light the path forward.';
    final steps = (spec.params['steps'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);

    return _SequenceOrderWidget(
      prompt: prompt,
      steps: steps,
      ctrl: ctrl,
    );
  }
}

class _SequenceOrderWidget extends StatefulWidget {
  const _SequenceOrderWidget({
    required this.prompt,
    required this.steps,
    required this.ctrl,
  });

  final String prompt;
  final List<String> steps;
  final PuzzleController ctrl;

  @override
  State<_SequenceOrderWidget> createState() => _SequenceOrderWidgetState();
}

class _SequenceOrderWidgetState extends State<_SequenceOrderWidget> {
  late List<int> _remainingIndices;
  final List<int> _placedIndices = [];
  int? _missedIdx;

  @override
  void initState() {
    super.initState();
    _remainingIndices = List<int>.generate(widget.steps.length, (i) => i);
    if (_remainingIndices.length > 1) {
      final rng = math.Random(widget.steps.join('~').hashCode);
      _remainingIndices.shuffle(rng);
      if (_remainingIndices.asMap().entries.every((e) => e.value == e.key)) {
        final first = _remainingIndices.removeAt(0);
        _remainingIndices.add(first);
      }
    }
    widget.ctrl.registerHintHandler(_handleHint);
  }

  void _handleHint() {
    if (_placedIndices.length >= widget.steps.length) return;
    final expected = _placedIndices.length;
    widget.ctrl.playJoin();
    setState(() {
      _remainingIndices.remove(expected);
      _placedIndices.add(expected);
      _missedIdx = null;
    });
    if (_placedIndices.length >= widget.steps.length) {
      widget.ctrl.onComplete(correct: true);
    }
  }

  void _onTapStep(int stepIdx) {
    if (widget.ctrl.completed) return;
    final expected = _placedIndices.length;
    if (stepIdx == expected) {
      widget.ctrl.clearNudge();
      widget.ctrl.onCorrect();
      setState(() {
        _remainingIndices.remove(stepIdx);
        _placedIndices.add(stepIdx);
        _missedIdx = null;
      });
      if (_placedIndices.length >= widget.steps.length) {
        widget.ctrl.onComplete(correct: true);
      }
    } else {
      setState(() => _missedIdx = stepIdx);
      widget.ctrl.onGentleMiss(
        nudge: 'Think of what happens first on this path — try another step.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.prompt,
          style: WjTextStyles.caption.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        // Numbered glowing milestone path
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: WjColors.gentle,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: WjColors.bgMid.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            children: [
              for (var i = 0; i < widget.steps.length; i++) ...[
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i < _placedIndices.length
                            ? WjColors.bgMid
                            : i == _placedIndices.length
                                ? WjColors.accentWarm
                                : Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i <= _placedIndices.length
                              ? Colors.transparent
                              : WjColors.pathDot,
                        ),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: i < _placedIndices.length
                              ? Colors.white
                              : WjColors.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        i < _placedIndices.length
                            ? widget.steps[_placedIndices[i]]
                            : i == _placedIndices.length
                                ? 'Choose step ${i + 1} below...'
                                : 'Waiting for step ${i + 1}',
                        style: WjTextStyles.body.copyWith(
                          fontSize: 14,
                          fontWeight: i < _placedIndices.length
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i < _placedIndices.length
                              ? WjColors.ink
                              : WjColors.inkSoft,
                        ),
                      ),
                    ),
                  ],
                ),
                if (i < widget.steps.length - 1) const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        if (_remainingIndices.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final idx in _remainingIndices) ...[
            InkWell(
              onTap: () => _onTapStep(idx),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: _missedIdx == idx
                      ? WjColors.accentWarm.withValues(alpha: 0.22)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _missedIdx == idx
                        ? WjColors.accentWarm
                        : WjColors.pathDot.withValues(alpha: 0.6),
                    width: 1.3,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.add_circle_outline_rounded,
                      color: WjColors.bgMid,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.steps[idx],
                        style: WjTextStyles.body.copyWith(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}
