import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

class _BankToken {
  const _BankToken({required this.id, required this.word});
  final int id;
  final String word;
}

/// Word / verse assembly puzzle (`references/content-schema.md` §3).
class WordAssemblyEngine implements PuzzleEngine {
  @override
  String get type => 'assembly';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final words = (spec.params['words'] as List<dynamic>? ?? const [])
        .map((e) => e as String)
        .toList(growable: false);
    final shuffle = spec.params['shuffle'] as bool? ?? true;
    final seed = (spec.params['seed'] as num?)?.toInt();

    return _WordAssemblyWidget(
      words: words,
      shuffle: shuffle,
      seed: seed,
      ctrl: ctrl,
    );
  }
}

class _WordAssemblyWidget extends StatefulWidget {
  const _WordAssemblyWidget({
    required this.words,
    required this.shuffle,
    required this.seed,
    required this.ctrl,
  });

  final List<String> words;
  final bool shuffle;
  final int? seed;
  final PuzzleController ctrl;

  @override
  State<_WordAssemblyWidget> createState() => _WordAssemblyWidgetState();
}

class _WordAssemblyWidgetState extends State<_WordAssemblyWidget> {
  late List<_BankToken> _bank;
  final List<_BankToken> _placed = [];
  int? _highlightedTokenId;

  @override
  void initState() {
    super.initState();
    _initBank();
    widget.ctrl.registerHintHandler(_handleHint);
  }

  void _initBank() {
    _bank = List.generate(
      widget.words.length,
      (i) => _BankToken(id: i, word: widget.words[i]),
    );
    if (widget.shuffle && _bank.length > 1) {
      final rng = math.Random(widget.seed ?? widget.words.join(' ').hashCode);
      _bank.shuffle(rng);
      // Avoid leaving a short phrase completely in original order by chance.
      if (_bank.asMap().entries.every((e) => e.value.id == e.key)) {
        final first = _bank.removeAt(0);
        _bank.add(first);
      }
    }
  }

  void _handleHint() {
    if (_placed.length >= widget.words.length) return;
    final neededWord = widget.words[_placed.length];
    final token = _bank.where((t) => t.word == neededWord).firstOrNull;
    if (token == null) return;
    widget.ctrl.playJoin();
    setState(() {
      _bank.remove(token);
      _placed.add(token);
      _highlightedTokenId = null;
    });
    if (_placed.length == widget.words.length) {
      widget.ctrl.onComplete(correct: true);
    }
  }

  void _onTapToken(_BankToken token) {
    if (widget.ctrl.completed) return;
    final expected = widget.words[_placed.length];
    if (token.word == expected) {
      widget.ctrl.clearNudge();
      widget.ctrl.onCorrect();
      setState(() {
        _bank.remove(token);
        _placed.add(token);
        _highlightedTokenId = null;
      });
      if (_placed.length == widget.words.length) {
        widget.ctrl.onComplete(correct: true);
      }
    } else {
      setState(() => _highlightedTokenId = token.id);
      widget.ctrl.onGentleMiss(
        nudge: 'Almost — look for the word that flows next in the phrase.',
      );
    }
  }

  void _reset() {
    if (widget.ctrl.completed) return;
    widget.ctrl.playPick();
    widget.ctrl.clearNudge();
    setState(() {
      _placed.clear();
      _highlightedTokenId = null;
      _initBank();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Tap the words in order to complete the thought.',
                style: WjTextStyles.caption,
              ),
            ),
            if (_placed.isNotEmpty)
              IconButton(
                tooltip: 'Start phrase over',
                onPressed: _reset,
                icon: const Icon(
                  Icons.refresh_rounded,
                  color: WjColors.inkSoft,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: WjColors.gentle,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: WjColors.pathDot.withValues(alpha: 0.5)),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < widget.words.length; i++)
                if (i < _placed.length)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: WjColors.figureLight,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: WjColors.figureLightOutline,
                        width: 1.2,
                      ),
                    ),
                    child: Text(
                      _placed[i].word,
                      style: WjTextStyles.body.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else
                  Container(
                    width: 64,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == _placed.length
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: i == _placed.length
                            ? WjColors.bgMid
                            : WjColors.pathDot.withValues(alpha: 0.4),
                        width: i == _placed.length ? 1.8 : 1.0,
                      ),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: WjTextStyles.caption,
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [
            for (final token in _bank)
              ActionChip(
                label: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Text(
                    token.word,
                    style: WjTextStyles.body.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                backgroundColor: _highlightedTokenId == token.id
                    ? WjColors.gentle
                    : Colors.white,
                side: BorderSide(
                  color: _highlightedTokenId == token.id
                      ? WjColors.inkSoft
                      : WjColors.pathDot,
                ),
                onPressed: () => _onTapToken(token),
              ),
          ],
        ),
      ],
    );
  }
}
