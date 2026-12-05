import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

/// Complete-the-phrase puzzle (`references/content-schema.md` §3).
///
/// Displays a calm sentence with one or more `____` blanks and tactile word
/// pills below that snap into each highlighted blank.
class CompletePhraseEngine implements PuzzleEngine {
  @override
  String get type => 'phrase';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final text = spec.params['text'] as String? ?? '';
    final blanks = (spec.params['blank'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);
    final options = (spec.params['options'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);
    final prompt = spec.params['prompt'] as String? ??
        'Choose the word that completes the thought.';

    return _CompletePhraseWidget(
      prompt: prompt,
      text: text,
      blanks: blanks,
      options: options,
      ctrl: ctrl,
    );
  }
}

class _CompletePhraseWidget extends StatefulWidget {
  const _CompletePhraseWidget({
    required this.prompt,
    required this.text,
    required this.blanks,
    required this.options,
    required this.ctrl,
  });

  final String prompt;
  final String text;
  final List<String> blanks;
  final List<String> options;
  final PuzzleController ctrl;

  @override
  State<_CompletePhraseWidget> createState() => _CompletePhraseWidgetState();
}

class _CompletePhraseWidgetState extends State<_CompletePhraseWidget> {
  late final List<String> _segments;
  late final List<String> _shuffledOptions;
  late final List<String?> _filled;
  int _activeBlank = 0;
  String? _softMissedOption;

  @override
  void initState() {
    super.initState();
    _segments = widget.text.split('____');
    _filled = List<String?>.filled(widget.blanks.length, null);
    _shuffledOptions = List<String>.from(widget.options);
    if (_shuffledOptions.length > 1) {
      final rng = math.Random(widget.text.hashCode);
      _shuffledOptions.shuffle(rng);
    }
    widget.ctrl.registerHintHandler(_handleHint);
  }

  void _handleHint() {
    if (_activeBlank >= widget.blanks.length) return;
    final expected = widget.blanks[_activeBlank];
    widget.ctrl.playJoin();
    setState(() {
      _filled[_activeBlank] = expected;
      _softMissedOption = null;
      _advanceActiveBlank();
    });
    if (_filled.every((e) => e != null)) {
      widget.ctrl.onComplete(correct: true);
    }
  }

  void _advanceActiveBlank() {
    final next = _filled.indexWhere((e) => e == null);
    _activeBlank = next == -1 ? widget.blanks.length : next;
  }

  void _onTapOption(String word) {
    if (widget.ctrl.completed || _activeBlank >= widget.blanks.length) return;
    final expected = widget.blanks[_activeBlank];
    if (word.trim().toLowerCase() == expected.trim().toLowerCase()) {
      widget.ctrl.clearNudge();
      widget.ctrl.onCorrect();
      setState(() {
        _filled[_activeBlank] = expected;
        _softMissedOption = null;
        _advanceActiveBlank();
      });
      if (_filled.every((e) => e != null)) {
        widget.ctrl.onComplete(correct: true);
      }
    } else {
      setState(() => _softMissedOption = word);
      widget.ctrl.onGentleMiss(
        nudge: 'Read the sentence slowly — another word fits even better.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    for (var i = 0; i < _segments.length; i++) {
      if (_segments[i].isNotEmpty) {
        spans.add(
          TextSpan(
            text: _segments[i],
            style: WjTextStyles.verse.copyWith(
              fontSize: 19,
              height: 1.7,
              color: WjColors.ink,
            ),
          ),
        );
      }
      if (i < widget.blanks.length) {
        final value = _filled[i];
        final isActive = i == _activeBlank;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: value != null
                    ? WjColors.bgMid.withValues(alpha: 0.16)
                    : isActive
                        ? WjColors.accentWarm.withValues(alpha: 0.35)
                        : WjColors.gentle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: value != null
                      ? WjColors.bgMid
                      : isActive
                          ? WjColors.accentWarm
                          : WjColors.pathDot,
                  width: isActive || value != null ? 1.8 : 1.1,
                ),
              ),
              child: Text(
                value ?? '   ?   ',
                style: WjTextStyles.body.copyWith(
                  fontWeight: FontWeight.w800,
                  color: value != null ? WjColors.bgMid : WjColors.inkSoft,
                ),
              ),
            ),
          ),
        );
      }
    }

    final usedWords = _filled.whereType<String>().map((e) => e.toLowerCase()).toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.prompt,
          style: WjTextStyles.caption.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: WjColors.gentle,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: WjColors.bgMid.withValues(alpha: 0.25),
            ),
          ),
          child: Text.rich(
            TextSpan(children: spans),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            for (final word in _shuffledOptions)
              Builder(
                builder: (_) {
                  final used = usedWords.contains(word.toLowerCase());
                  final missed = _softMissedOption == word;
                  return InkWell(
                    onTap: used ? null : () => _onTapOption(word),
                    borderRadius: BorderRadius.circular(14),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 160),
                      opacity: used ? 0.38 : 1.0,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 46),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: missed
                              ? WjColors.accentWarm.withValues(alpha: 0.22)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: missed
                                ? WjColors.accentWarm
                                : WjColors.bgMid.withValues(alpha: 0.45),
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          word,
                          style: WjTextStyles.body.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}
