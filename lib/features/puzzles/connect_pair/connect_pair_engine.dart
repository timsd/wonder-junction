import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

/// Connect-the-pair puzzle (`references/content-schema.md` §3).
///
/// Players tap an item on the left and link it with its matching partner on
/// the right. Matched pairs glow with numbered calm link badges.
class ConnectPairEngine implements PuzzleEngine {
  @override
  String get type => 'connect';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final prompt = spec.params['prompt'] as String? ??
        'Connect each card on the left with its match on the right.';
    final left = (spec.params['left'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);
    final right = (spec.params['right'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);
    final rawPairs = spec.params['pairs'] as List<dynamic>? ?? const [];
    final pairs = <int, int>{};
    for (final p in rawPairs) {
      if (p is List && p.length >= 2) {
        pairs[(p[0] as num).toInt()] = (p[1] as num).toInt();
      }
    }
    if (pairs.isEmpty) {
      final n = math.min(left.length, right.length);
      for (var i = 0; i < n; i++) {
        pairs[i] = i;
      }
    }

    return _ConnectPairWidget(
      prompt: prompt,
      left: left,
      right: right,
      pairs: pairs,
      ctrl: ctrl,
    );
  }
}

class _ConnectPairWidget extends StatefulWidget {
  const _ConnectPairWidget({
    required this.prompt,
    required this.left,
    required this.right,
    required this.pairs,
    required this.ctrl,
  });

  final String prompt;
  final List<String> left;
  final List<String> right;
  final Map<int, int> pairs;
  final PuzzleController ctrl;

  @override
  State<_ConnectPairWidget> createState() => _ConnectPairWidgetState();
}

class _ConnectPairWidgetState extends State<_ConnectPairWidget> {
  static const _badgePalette = <Color>[
    Color(0xFF3E6F9E),
    Color(0xFF4F8A6B),
    Color(0xFFC48A2A),
    Color(0xFF7B5EA7),
    Color(0xFF3B878C),
  ];

  late List<int> _rightOrder;
  int? _selectedLeft;
  int? _selectedRight;
  final Map<int, int> _matchedLeftToRight = {};
  final Map<int, int> _matchedPairNumber = {};
  int? _missedRight;

  @override
  void initState() {
    super.initState();
    _rightOrder = List<int>.generate(widget.right.length, (i) => i);
    if (_rightOrder.length > 1) {
      final rng = math.Random(widget.left.join('|').hashCode);
      _rightOrder.shuffle(rng);
      if (_rightOrder.asMap().entries.every((e) => e.value == e.key)) {
        final first = _rightOrder.removeAt(0);
        _rightOrder.add(first);
      }
    }
    widget.ctrl.registerHintHandler(_handleHint);
  }

  void _handleHint() {
    for (final entry in widget.pairs.entries) {
      if (!_matchedLeftToRight.containsKey(entry.key)) {
        widget.ctrl.playJoin();
        setState(() {
          _selectedLeft = null;
          _selectedRight = null;
          _missedRight = null;
          _matchedLeftToRight[entry.key] = entry.value;
          _matchedPairNumber[entry.key] = _matchedLeftToRight.length;
        });
        if (_matchedLeftToRight.length >= widget.pairs.length) {
          widget.ctrl.onComplete(correct: true);
        }
        return;
      }
    }
  }

  void _tryPair(int leftIdx, int rightIdx) {
    final expectedRight = widget.pairs[leftIdx];
    if (expectedRight == rightIdx) {
      widget.ctrl.clearNudge();
      widget.ctrl.onCorrect();
      setState(() {
        _matchedLeftToRight[leftIdx] = rightIdx;
        _matchedPairNumber[leftIdx] = _matchedLeftToRight.length;
        _selectedLeft = null;
        _selectedRight = null;
        _missedRight = null;
      });
      if (_matchedLeftToRight.length >= widget.pairs.length) {
        widget.ctrl.onComplete(correct: true);
      }
    } else {
      setState(() {
        _missedRight = rightIdx;
        _selectedRight = null;
      });
      widget.ctrl.onGentleMiss(
        nudge: 'Those two belong to different threads — try another match.',
      );
    }
  }

  void _tapLeft(int leftIdx) {
    if (widget.ctrl.completed || _matchedLeftToRight.containsKey(leftIdx)) {
      return;
    }
    widget.ctrl.playPick();
    if (_selectedRight != null) {
      _tryPair(leftIdx, _selectedRight!);
    } else {
      setState(() {
        _selectedLeft = _selectedLeft == leftIdx ? null : leftIdx;
        _missedRight = null;
      });
    }
  }

  void _tapRight(int rightIdx) {
    if (widget.ctrl.completed || _matchedLeftToRight.containsValue(rightIdx)) {
      return;
    }
    widget.ctrl.playPick();
    if (_selectedLeft != null) {
      _tryPair(_selectedLeft!, rightIdx);
    } else {
      setState(() {
        _selectedRight = _selectedRight == rightIdx ? null : rightIdx;
        _missedRight = null;
      });
    }
  }

  int? _pairNumberForRight(int rightIdx) {
    for (final e in _matchedLeftToRight.entries) {
      if (e.value == rightIdx) return _matchedPairNumber[e.key];
    }
    return null;
  }

  Color _badgeColor(int pairNumber) =>
      _badgePalette[(pairNumber - 1) % _badgePalette.length];

  @override
  Widget build(BuildContext context) {
    final count = math.max(widget.left.length, _rightOrder.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.prompt,
          style: WjTextStyles.caption.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  for (var i = 0; i < widget.left.length; i++) ...[
                    _ConnectCard(
                      text: widget.left[i],
                      selected: _selectedLeft == i,
                      pairNumber: _matchedPairNumber[i],
                      badgeColor: _matchedPairNumber[i] != null
                          ? _badgeColor(_matchedPairNumber[i]!)
                          : null,
                      onTap: () => _tapLeft(i),
                    ),
                    if (i < count - 1) const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  for (var pos = 0; pos < _rightOrder.length; pos++) ...[
                    Builder(
                      builder: (_) {
                        final rightIdx = _rightOrder[pos];
                        final pairNum = _pairNumberForRight(rightIdx);
                        return _ConnectCard(
                          text: widget.right[rightIdx],
                          selected: _selectedRight == rightIdx,
                          softMiss: _missedRight == rightIdx,
                          pairNumber: pairNum,
                          badgeColor:
                              pairNum != null ? _badgeColor(pairNum) : null,
                          onTap: () => _tapRight(rightIdx),
                        );
                      },
                    ),
                    if (pos < count - 1) const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ConnectCard extends StatelessWidget {
  const _ConnectCard({
    required this.text,
    required this.selected,
    required this.onTap,
    this.softMiss = false,
    this.pairNumber,
    this.badgeColor,
  });

  final String text;
  final bool selected;
  final bool softMiss;
  final int? pairNumber;
  final Color? badgeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final matched = pairNumber != null;
    final borderColor = matched
        ? (badgeColor ?? WjColors.bgMid)
        : selected
            ? WjColors.bgMid
            : softMiss
                ? WjColors.accentWarm
                : WjColors.pathDot.withValues(alpha: 0.55);

    return InkWell(
      onTap: matched ? null : onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: matched
              ? (badgeColor ?? WjColors.bgMid).withValues(alpha: 0.12)
              : selected
                  ? WjColors.gentle
                  : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: borderColor,
            width: selected || matched ? 2.0 : 1.2,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: WjTextStyles.body.copyWith(
                  fontSize: 14,
                  fontWeight: matched || selected
                      ? FontWeight.w700
                      : FontWeight.w600,
                ),
              ),
            ),
            if (matched) ...[
              const SizedBox(width: 6),
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: badgeColor ?? WjColors.bgMid,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$pairNumber',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
