import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

/// Calm 4×4 spatial path-finding puzzle (`type: 'stones'`).
///
/// Players step orthogonally from the Start tile to the Wonder goal tile,
/// stepping across every glowing virtue stone while stepping around blocked
/// stones. Tapping the previous tile steps back smoothly, and Hint illuminates
/// the exact next valid step along the solution path.
class SteppingStonesEngine implements PuzzleEngine {
  @override
  String get type => 'stones';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final prompt = spec.params['prompt'] as String? ??
        'Step from Start to Wonder, collecting each glowing stone along the way.';
    final size = (spec.params['gridSize'] as num?)?.toInt() ?? 4;
    final rawSolution = (spec.params['solution'] as List<dynamic>? ?? const [])
        .map((e) => (e as num).toInt())
        .toList(growable: false);
    final blocked = (spec.params['blocked'] as List<dynamic>? ?? const [])
        .map((e) => (e as num).toInt())
        .toSet();
    final rawVirtues =
        spec.params['virtues'] as Map<String, dynamic>? ?? const {};
    final virtues = <int, String>{
      for (final e in rawVirtues.entries)
        if (int.tryParse(e.key) != null) int.parse(e.key): e.value.toString(),
    };
    final start = (spec.params['start'] as num?)?.toInt() ??
        (rawSolution.isNotEmpty ? rawSolution.first : 0);
    final goal = (spec.params['goal'] as num?)?.toInt() ??
        (rawSolution.isNotEmpty ? rawSolution.last : (size * size) - 1);
    final startLabel = spec.params['startLabel'] as String? ?? 'Start';
    final goalLabel = spec.params['goalLabel'] as String? ?? 'Wonder';

    return _SteppingStonesWidget(
      prompt: prompt,
      gridSize: size,
      start: start,
      goal: goal,
      startLabel: startLabel,
      goalLabel: goalLabel,
      blocked: blocked,
      virtues: virtues,
      solution: rawSolution,
      ctrl: ctrl,
    );
  }
}

class _SteppingStonesWidget extends StatefulWidget {
  const _SteppingStonesWidget({
    required this.prompt,
    required this.gridSize,
    required this.start,
    required this.goal,
    required this.startLabel,
    required this.goalLabel,
    required this.blocked,
    required this.virtues,
    required this.solution,
    required this.ctrl,
  });

  final String prompt;
  final int gridSize;
  final int start;
  final int goal;
  final String startLabel;
  final String goalLabel;
  final Set<int> blocked;
  final Map<int, String> virtues;
  final List<int> solution;
  final PuzzleController ctrl;

  @override
  State<_SteppingStonesWidget> createState() => _SteppingStonesWidgetState();
}

class _SteppingStonesWidgetState extends State<_SteppingStonesWidget> {
  late List<int> _path;
  int? _hintTile;
  int? _softMissTile;

  @override
  void initState() {
    super.initState();
    _path = [widget.start];
    widget.ctrl.registerHintHandler(_handleHint);
  }

  bool _isAdjacent(int a, int b) {
    final ar = a ~/ widget.gridSize;
    final ac = a % widget.gridSize;
    final br = b ~/ widget.gridSize;
    final bc = b % widget.gridSize;
    return (ar - br).abs() + (ac - bc).abs() == 1;
  }

  Set<int> get _collectedVirtues =>
      widget.virtues.keys.where(_path.contains).toSet();

  bool get _allVirtuesCollected =>
      widget.virtues.keys.every(_path.contains);

  void _handleHint() {
    if (widget.ctrl.completed || widget.solution.isEmpty) return;

    // Find longest prefix of current path matching the canonical solution.
    var matchLen = 0;
    while (matchLen < _path.length &&
        matchLen < widget.solution.length &&
        _path[matchLen] == widget.solution[matchLen]) {
      matchLen++;
    }

    if (matchLen < _path.length) {
      // Gently rewind off-track steps to the last matching stone on solution.
      final trimmed = _path.sublist(0, math.max(1, matchLen));
      final nextStep =
          trimmed.length < widget.solution.length ? widget.solution[trimmed.length] : null;
      widget.ctrl.playPick();
      setState(() {
        _path = trimmed;
        _hintTile = nextStep;
        _softMissTile = null;
      });
      return;
    }

    if (matchLen < widget.solution.length) {
      final nextTile = widget.solution[matchLen];
      widget.ctrl.playJoin();
      setState(() {
        _path = [..._path, nextTile];
        _hintTile = null;
        _softMissTile = null;
      });
      if (nextTile == widget.goal && _allVirtuesCollected) {
        widget.ctrl.onComplete(correct: true);
      }
    }
  }

  void _resetPath() {
    if (widget.ctrl.completed) return;
    widget.ctrl.playPick();
    widget.ctrl.clearNudge();
    setState(() {
      _path = [widget.start];
      _hintTile = null;
      _softMissTile = null;
    });
  }

  void _onTapTile(int index) {
    if (widget.ctrl.completed) return;

    // Tapping an earlier tile in the current path steps back smoothly to it.
    final existingIdx = _path.indexOf(index);
    if (existingIdx != -1) {
      if (existingIdx < _path.length - 1) {
        widget.ctrl.playPick();
        widget.ctrl.clearNudge();
        setState(() {
          _path = _path.sublist(0, existingIdx + 1);
          _hintTile = null;
          _softMissTile = null;
        });
      }
      return;
    }

    if (widget.blocked.contains(index)) {
      setState(() => _softMissTile = index);
      widget.ctrl.onGentleMiss(
        nudge: 'That stone is resting — step around it onto an open tile.',
      );
      return;
    }

    final current = _path.last;
    if (!_isAdjacent(current, index)) {
      setState(() => _softMissTile = index);
      widget.ctrl.onGentleMiss(
        nudge: 'Take one adjacent step at a time (up, down, left, or right).',
      );
      return;
    }

    if (index == widget.goal && !_allVirtuesCollected) {
      setState(() => _softMissTile = index);
      widget.ctrl.onGentleMiss(
        nudge: 'Gather every glowing stone before stepping onto ${widget.goalLabel}.',
      );
      return;
    }

    widget.ctrl.clearNudge();
    if (widget.virtues.containsKey(index) || index == widget.goal) {
      widget.ctrl.onCorrect();
    } else {
      widget.ctrl.playPick();
    }

    setState(() {
      _path = [..._path, index];
      _hintTile = null;
      _softMissTile = null;
    });

    if (index == widget.goal && _allVirtuesCollected) {
      widget.ctrl.onComplete(correct: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalTiles = widget.gridSize * widget.gridSize;
    final collected = _collectedVirtues.length;
    final totalVirtues = widget.virtues.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.prompt,
                style: WjTextStyles.caption.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _path.length > 1 ? _resetPath : null,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Reset'),
            ),
          ],
        ),
        if (totalVirtues > 0) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in widget.virtues.entries)
                Builder(
                  builder: (_) {
                    final got = _path.contains(entry.key);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: got
                            ? WjColors.bgMid.withValues(alpha: 0.16)
                            : WjColors.gentle,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: got
                              ? WjColors.bgMid
                              : WjColors.pathDot.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            got
                                ? Icons.check_circle_rounded
                                : Icons.auto_awesome_outlined,
                            size: 14,
                            color: got ? WjColors.bgMid : WjColors.inkSoft,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            entry.value,
                            style: WjTextStyles.caption.copyWith(
                              fontWeight: FontWeight.w700,
                              color: got ? WjColors.bgMid : WjColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 4),
                child: Text(
                  '$collected/$totalVirtues gathered',
                  style: WjTextStyles.caption,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        AspectRatio(
          aspectRatio: 1,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _StonePathLinePainter(
                    gridSize: widget.gridSize,
                    path: _path,
                  ),
                ),
              ),
              GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: widget.gridSize,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                ),
                itemCount: totalTiles,
                itemBuilder: (context, idx) {
                  final stepOrder = _path.indexOf(idx);
                  final inPath = stepOrder != -1;
                  final isCurrent = _path.last == idx;
                  final isStart = idx == widget.start;
                  final isGoal = idx == widget.goal;
                  final isBlocked = widget.blocked.contains(idx);
                  final virtue = widget.virtues[idx];
                  final isHinted = _hintTile == idx;
                  final isMissed = _softMissTile == idx;

                  Color bg;
                  Color border;
                  if (isBlocked) {
                    bg = WjColors.pathDot.withValues(alpha: 0.22);
                    border = Colors.transparent;
                  } else if (isCurrent) {
                    bg = WjColors.bgMid;
                    border = WjColors.accentWarm;
                  } else if (inPath) {
                    bg = WjColors.bgMid.withValues(alpha: 0.18);
                    border = WjColors.bgMid;
                  } else if (isGoal) {
                    bg = WjColors.accentWarm.withValues(alpha: 0.25);
                    border = WjColors.accentWarm;
                  } else if (virtue != null) {
                    bg = WjColors.gentle;
                    border = WjColors.bgMid.withValues(alpha: 0.65);
                  } else if (isHinted) {
                    bg = WjColors.accentWarm.withValues(alpha: 0.3);
                    border = WjColors.accentWarm;
                  } else {
                    bg = Colors.white;
                    border = isMissed
                        ? WjColors.accentWarm
                        : WjColors.pathDot.withValues(alpha: 0.45);
                  }

                  final fg = isCurrent ? Colors.white : WjColors.ink;

                  return Semantics(
                    button: !isBlocked,
                    label: isStart
                        ? widget.startLabel
                        : isGoal
                            ? widget.goalLabel
                            : virtue ?? (isBlocked ? 'Blocked stone' : 'Stone ${idx + 1}'),
                    child: InkWell(
                      key: ValueKey('stone_$idx'),
                      onTap: () => _onTapTile(idx),
                      borderRadius: BorderRadius.circular(16),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 170),
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: border,
                            width: isCurrent || isHinted ? 2.2 : 1.3,
                          ),
                        ),
                        child: Center(
                          child: isBlocked
                              ? Icon(
                                  Icons.terrain_rounded,
                                  color: WjColors.inkSoft.withValues(alpha: 0.4),
                                  size: 22,
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isStart)
                                      Icon(
                                        Icons.flag_rounded,
                                        size: 18,
                                        color: fg,
                                      )
                                    else if (isGoal)
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 20,
                                        color: fg,
                                      )
                                    else if (virtue != null)
                                      Icon(
                                        inPath
                                            ? Icons.check_circle_rounded
                                            : Icons.flare_rounded,
                                        size: 18,
                                        color: isCurrent
                                            ? Colors.white
                                            : WjColors.bgMid,
                                      )
                                    else if (inPath)
                                      Text(
                                        '${stepOrder + 1}',
                                        style: TextStyle(
                                          color: fg,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                        ),
                                      )
                                    else
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: WjColors.pathDot
                                              .withValues(alpha: 0.7),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    if (isStart || isGoal || virtue != null) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        isStart
                                            ? widget.startLabel
                                            : isGoal
                                                ? widget.goalLabel
                                                : virtue!,
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: fg,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Tip: Tap an earlier stone to step back, or tap Hint for the next glowing step.',
          textAlign: TextAlign.center,
          style: WjTextStyles.caption,
        ),
      ],
    );
  }
}

class _StonePathLinePainter extends CustomPainter {
  const _StonePathLinePainter({
    required this.gridSize,
    required this.path,
  });

  final int gridSize;
  final List<int> path;

  @override
  void paint(Canvas canvas, Size size) {
    if (path.length < 2) return;
    const spacing = 10.0;
    final cellW = (size.width - spacing * (gridSize - 1)) / gridSize;
    final cellH = (size.height - spacing * (gridSize - 1)) / gridSize;

    Offset centerOf(int idx) {
      final r = idx ~/ gridSize;
      final c = idx % gridSize;
      return Offset(
        c * (cellW + spacing) + cellW / 2,
        r * (cellH + spacing) + cellH / 2,
      );
    }

    final paint = Paint()
      ..color = WjColors.bgMid.withValues(alpha: 0.45)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final line = Path();
    final first = centerOf(path.first);
    line.moveTo(first.dx, first.dy);
    for (var i = 1; i < path.length; i++) {
      final pt = centerOf(path[i]);
      line.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(line, paint);
  }

  @override
  bool shouldRepaint(covariant _StonePathLinePainter oldDelegate) =>
      oldDelegate.path != path || oldDelegate.gridSize != gridSize;
}
