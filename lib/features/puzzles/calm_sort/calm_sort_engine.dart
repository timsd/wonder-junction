import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

class _SortCardItem {
  const _SortCardItem({
    required this.text,
    required this.bucket,
  });

  final String text;
  final String bucket; // 'left' | 'right'
}

/// Calm two-basket sorting puzzle (`type: 'sort'`) crafted for Arrivals.
///
/// Players swipe or tap each everyday thought into either the "Set Down"
/// basket or the "Carry Forward" basket, watching the stack lighten smoothly.
class CalmSortEngine implements PuzzleEngine {
  @override
  String get type => 'sort';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final prompt = spec.params['prompt'] as String? ??
        'Sort each card gently — set down what weighs on you and carry forward what brings peace.';
    final leftLabel = spec.params['leftLabel'] as String? ?? 'Set Down';
    final rightLabel = spec.params['rightLabel'] as String? ?? 'Carry Forward';
    final rawCards = spec.params['cards'] as List<dynamic>? ?? const [];
    final cards = rawCards
        .whereType<Map<String, dynamic>>()
        .map(
          (m) => _SortCardItem(
            text: (m['text'] ?? '').toString(),
            bucket: (m['bucket'] ?? 'right').toString(),
          ),
        )
        .where((c) => c.text.isNotEmpty)
        .toList(growable: false);

    return _CalmSortWidget(
      prompt: prompt,
      leftLabel: leftLabel,
      rightLabel: rightLabel,
      cards: cards,
      ctrl: ctrl,
    );
  }
}

class _CalmSortWidget extends StatefulWidget {
  const _CalmSortWidget({
    required this.prompt,
    required this.leftLabel,
    required this.rightLabel,
    required this.cards,
    required this.ctrl,
  });

  final String prompt;
  final String leftLabel;
  final String rightLabel;
  final List<_SortCardItem> cards;
  final PuzzleController ctrl;

  @override
  State<_CalmSortWidget> createState() => _CalmSortWidgetState();
}

class _CalmSortWidgetState extends State<_CalmSortWidget> {
  late List<_SortCardItem> _deck;
  int _index = 0;
  int _leftCount = 0;
  int _rightCount = 0;
  String? _hintBucket;
  String? _missedBucket;

  @override
  void initState() {
    super.initState();
    _deck = List<_SortCardItem>.from(widget.cards);
    if (_deck.length > 2) {
      final rng = math.Random(widget.prompt.hashCode);
      _deck.shuffle(rng);
    }
    widget.ctrl.registerHintHandler(_handleHint);
  }

  void _handleHint() {
    if (widget.ctrl.completed || _index >= _deck.length) return;
    final expected = _deck[_index].bucket;
    widget.ctrl.playPick();
    setState(() {
      _hintBucket = expected;
      _missedBucket = null;
    });
  }

  void _chooseBucket(String bucket) {
    if (widget.ctrl.completed || _index >= _deck.length) return;
    final current = _deck[_index];
    if (current.bucket == bucket) {
      widget.ctrl.clearNudge();
      widget.ctrl.onCorrect();
      setState(() {
        if (bucket == 'left') {
          _leftCount++;
        } else {
          _rightCount++;
        }
        _index++;
        _hintBucket = null;
        _missedBucket = null;
      });
      if (_index >= _deck.length) {
        widget.ctrl.onComplete(correct: true);
      }
    } else {
      setState(() => _missedBucket = bucket);
      widget.ctrl.onGentleMiss(
        nudge: bucket == 'left'
            ? 'This one actually brings peace — try carrying it forward.'
            : 'This one weighs the heart down — try setting it down gently.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _deck.length;
    final done = _index >= total;
    final current = done ? null : _deck[_index];
    final progress = total == 0 ? 1.0 : (_index / total).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.prompt,
          style: WjTextStyles.caption.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: WjColors.gentle,
                  color: WjColors.bgMid,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${math.min(_index + 1, total)} of $total',
              style: WjTextStyles.caption.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (current != null)
          GestureDetector(
            onHorizontalDragEnd: (details) {
              final v = details.primaryVelocity ?? 0;
              if (v < -180) {
                _chooseBucket('left');
              } else if (v > 180) {
                _chooseBucket('right');
              }
            },
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Container(
                key: ValueKey('sort_card_$_index'),
                width: double.infinity,
                constraints: const BoxConstraints(minHeight: 118),
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: WjColors.gentle,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: WjColors.bgMid.withValues(alpha: 0.35),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.spa_outlined,
                      color: WjColors.bgMid,
                      size: 24,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      current.text,
                      textAlign: TextAlign.center,
                      style: WjTextStyles.title.copyWith(fontSize: 19),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _SortBasketButton(
                key: const ValueKey('sort_bucket_left'),
                icon: Icons.south_west_rounded,
                label: widget.leftLabel,
                count: _leftCount,
                highlighted: _hintBucket == 'left',
                softMissed: _missedBucket == 'left',
                onTap: () => _chooseBucket('left'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _SortBasketButton(
                key: const ValueKey('sort_bucket_right'),
                icon: Icons.north_east_rounded,
                label: widget.rightLabel,
                count: _rightCount,
                highlighted: _hintBucket == 'right',
                softMissed: _missedBucket == 'right',
                onTap: () => _chooseBucket('right'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Tap a basket or swipe the card left or right.',
          textAlign: TextAlign.center,
          style: WjTextStyles.caption,
        ),
      ],
    );
  }
}

class _SortBasketButton extends StatelessWidget {
  const _SortBasketButton({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.highlighted,
    required this.softMissed,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool highlighted;
  final bool softMissed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = highlighted
        ? WjColors.bgMid
        : softMissed
            ? WjColors.accentWarm
            : WjColors.pathDot.withValues(alpha: 0.65);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        constraints: const BoxConstraints(minHeight: 74),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: highlighted
              ? WjColors.bgMid.withValues(alpha: 0.14)
              : softMissed
                  ? WjColors.accentWarm.withValues(alpha: 0.18)
                  : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: border,
            width: highlighted ? 2.2 : 1.3,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: WjColors.bgMid, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: WjTextStyles.body.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(height: 2),
              Text(
                '$count sorted',
                style: WjTextStyles.caption.copyWith(fontSize: 11),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
