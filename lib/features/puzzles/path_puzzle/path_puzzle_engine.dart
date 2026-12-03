import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../engine/puzzle_controller.dart';
import '../engine/puzzle_engine.dart';
import '../engine/puzzle_models.dart';

class _PathFigureSpec {
  const _PathFigureSpec({required this.label, required this.matchSlot});
  final String label;
  final String matchSlot;
}

class _PathSlotSpec {
  const _PathSlotSpec({required this.id, required this.label});
  final String id;
  final String label;
}

/// Alive signature path puzzle (`references/flutter-architecture.md` §7).
///
/// A guide stands mid-path; the player drags the guide's hand (or taps a
/// waiting figure and a path slot) to welcome each figure onto the road.
class PathPuzzleEngine implements PuzzleEngine {
  @override
  String get type => 'path';

  @override
  Widget build(BuildContext context, PuzzleSpec spec, PuzzleController ctrl) {
    final figures = (spec.params['figures'] as List<dynamic>? ?? const [])
        .map((e) {
          final m = e as Map<String, dynamic>;
          return _PathFigureSpec(
            label: m['label'] as String,
            matchSlot: m['matchSlot'] as String,
          );
        })
        .toList(growable: false);

    final slots = (spec.params['slots'] as List<dynamic>? ?? const [])
        .map((e) {
          final m = e as Map<String, dynamic>;
          return _PathSlotSpec(
            id: m['id'] as String,
            label: m['label'] as String,
          );
        })
        .toList(growable: false);

    final sequential = (spec.params['order'] as String? ?? 'free') == 'sequence';

    return _PathPuzzleWidget(
      figures: figures,
      slots: slots,
      sequential: sequential,
      ctrl: ctrl,
    );
  }
}

class _PathPuzzleWidget extends StatefulWidget {
  const _PathPuzzleWidget({
    required this.figures,
    required this.slots,
    required this.sequential,
    required this.ctrl,
  });

  final List<_PathFigureSpec> figures;
  final List<_PathSlotSpec> slots;
  final bool sequential;
  final PuzzleController ctrl;

  @override
  State<_PathPuzzleWidget> createState() => _PathPuzzleWidgetState();
}

class _PathPuzzleWidgetState extends State<_PathPuzzleWidget>
    with TickerProviderStateMixin {
  int? _selectedFigureIdx;
  int? _hintFigureIdx;
  final Map<String, int> _joinedBySlot = {}; // slotId -> figureIdx

  // Pull & join animation state
  late final AnimationController _pullCtrl;
  late final Animation<double> _pullAnim;
  late final AnimationController _ringCtrl;

  int? _animatingFigureIdx;
  String? _animatingSlotId;
  int? _ringFigureSlotIdx;

  // Interactive drag state (hand or figure drag)
  Offset? _dragPos;
  int? _dragFigureIdx;

  @override
  void initState() {
    super.initState();
    _pullCtrl = AnimationController(vsync: this, duration: WjMotion.pull);
    _pullAnim = CurvedAnimation(parent: _pullCtrl, curve: WjMotion.defaultCurve);
    _ringCtrl = AnimationController(vsync: this, duration: WjMotion.medium);

    widget.ctrl.registerHintHandler(_handleHint);
  }

  @override
  void dispose() {
    _pullCtrl.dispose();
    _ringCtrl.dispose();
    super.dispose();
  }

  Set<int> get _joinedFigureIndices => _joinedBySlot.values.toSet();

  int? get _nextExpectedFigureIndex {
    final joined = _joinedFigureIndices;
    for (var i = 0; i < widget.figures.length; i++) {
      if (!joined.contains(i)) return i;
    }
    return null;
  }

  void _handleHint() {
    final idx = _nextExpectedFigureIndex;
    if (idx == null) return;
    setState(() {
      _selectedFigureIdx = idx;
      _hintFigureIdx = idx;
    });
  }

  Future<void> _attemptJoin(int figureIdx, int slotIdx) async {
    if (_animatingFigureIdx != null || widget.ctrl.completed) return;
    final fig = widget.figures[figureIdx];
    final slot = widget.slots[slotIdx];

    if (_joinedFigureIndices.contains(figureIdx)) return;

    if (widget.sequential && figureIdx != _nextExpectedFigureIndex) {
      widget.ctrl.onGentleMiss(
        nudge: 'Let us invite the next waiting traveller along the path first.',
      );
      return;
    }

    if (_joinedBySlot.containsKey(slot.id) || fig.matchSlot != slot.id) {
      widget.ctrl.onGentleMiss(
        nudge:
            '${fig.label} is looking for a different resting spot along the path.',
      );
      return;
    }

    widget.ctrl.clearNudge();
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    if (reduceMotion) {
      widget.ctrl.playJoin();
      setState(() {
        _joinedBySlot[slot.id] = figureIdx;
        _selectedFigureIdx = null;
        _hintFigureIdx = null;
      });
    } else {
      widget.ctrl.playPull();
      setState(() {
        _animatingFigureIdx = figureIdx;
        _animatingSlotId = slot.id;
        _selectedFigureIdx = null;
        _hintFigureIdx = null;
      });
      await _pullCtrl.forward(from: 0.0);
      if (!mounted) return;
      widget.ctrl.playJoin();
      setState(() {
        _joinedBySlot[slot.id] = figureIdx;
        _animatingFigureIdx = null;
        _animatingSlotId = null;
        _ringFigureSlotIdx = slotIdx;
      });
      await _ringCtrl.forward(from: 0.0);
      if (!mounted) return;
      setState(() => _ringFigureSlotIdx = null);
    }

    if (_joinedBySlot.length == widget.figures.length && mounted) {
      widget.ctrl.onComplete(correct: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final joined = _joinedFigureIndices;
    final hintSlotId = _hintFigureIdx != null
        ? widget.figures[_hintFigureIdx!].matchSlot
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _selectedFigureIdx != null
              ? 'Tap the matching place on the path for ${widget.figures[_selectedFigureIdx!].label}.'
              : 'Tap or drag a waiting traveller onto their welcoming spot on the path.',
          style: WjTextStyles.caption,
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: WjBackground(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final canvasSize = Size(constraints.maxWidth, 270);
                final geom = _PathLayout(
                  size: canvasSize,
                  figureCount: widget.figures.length,
                  slotCount: widget.slots.length,
                );

                return GestureDetector(
                  onTapUp: (details) {
                    final pos = details.localPosition;
                    final figHit = geom.hitTestFigure(pos, joined);
                    if (figHit != null) {
                      widget.ctrl.playPick();
                      setState(() => _selectedFigureIdx = figHit);
                      return;
                    }
                    final slotHit = geom.hitTestSlot(pos);
                    if (slotHit != null && _selectedFigureIdx != null) {
                      _attemptJoin(_selectedFigureIdx!, slotHit);
                    }
                  },
                  onPanStart: (details) {
                    final figHit = geom.hitTestFigure(
                      details.localPosition,
                      joined,
                    );
                    if (figHit != null) {
                      widget.ctrl.playPick();
                      setState(() {
                        _dragFigureIdx = figHit;
                        _selectedFigureIdx = figHit;
                        _dragPos = details.localPosition;
                      });
                    } else if (_selectedFigureIdx != null &&
                        (details.localPosition - geom.handRest).distance <= 36) {
                      setState(() {
                        _dragFigureIdx = _selectedFigureIdx;
                        _dragPos = details.localPosition;
                      });
                    }
                  },
                  onPanUpdate: (details) {
                    if (_dragFigureIdx == null) return;
                    setState(() => _dragPos = details.localPosition);
                  },
                  onPanEnd: (_) {
                    final idx = _dragFigureIdx;
                    final pos = _dragPos;
                    setState(() {
                      _dragFigureIdx = null;
                      _dragPos = null;
                    });
                    if (idx != null && pos != null) {
                      final slotHit = geom.hitTestSlot(pos);
                      if (slotHit != null) {
                        _attemptJoin(idx, slotHit);
                      }
                    }
                  },
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_pullAnim, _ringCtrl]),
                    builder: (context, _) {
                      return CustomPaint(
                        size: canvasSize,
                        painter: _PathPuzzlePainter(
                          geom: geom,
                          figures: widget.figures,
                          slots: widget.slots,
                          joinedBySlot: _joinedBySlot,
                          selectedFigureIdx: _selectedFigureIdx,
                          hintFigureIdx: _hintFigureIdx,
                          hintSlotId: hintSlotId,
                          animatingFigureIdx: _animatingFigureIdx,
                          animatingSlotId: _animatingSlotId,
                          pullProgress: _pullAnim.value,
                          ringSlotIdx: _ringFigureSlotIdx,
                          ringProgress: _ringCtrl.value,
                          dragPos: _dragPos,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Accessible one-tap controls mirroring the canvas for keyboard & TalkBack
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < widget.figures.length; i++)
              if (!joined.contains(i))
                ChoiceChip(
                  label: Text(widget.figures[i].label),
                  selected: _selectedFigureIdx == i,
                  selectedColor: WjColors.figureLight,
                  backgroundColor: WjColors.gentle,
                  avatar: Icon(
                    Icons.person_outline_rounded,
                    size: 18,
                    color: _selectedFigureIdx == i
                        ? WjColors.ink
                        : WjColors.figureDark,
                  ),
                  onSelected: (_) {
                    widget.ctrl.playPick();
                    setState(() => _selectedFigureIdx = i);
                  },
                ),
          ],
        ),
        if (_selectedFigureIdx != null) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var s = 0; s < widget.slots.length; s++)
                if (!_joinedBySlot.containsKey(widget.slots[s].id))
                  ActionChip(
                    label: Text('Place at ${widget.slots[s].label}'),
                    backgroundColor: hintSlotId == widget.slots[s].id
                        ? WjColors.accentWarm.withValues(alpha: 0.55)
                        : Colors.white,
                    side: BorderSide(
                      color: hintSlotId == widget.slots[s].id
                          ? WjColors.bgMid
                          : WjColors.pathDot,
                    ),
                    onPressed: () => _attemptJoin(_selectedFigureIdx!, s),
                  ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PathLayout {
  _PathLayout({
    required this.size,
    required this.figureCount,
    required this.slotCount,
  })  : guideFeet = Offset(size.width * 0.50, size.height * 0.50),
        shoulder = Offset(size.width * 0.50 + 10, size.height * 0.50 - 24),
        handRest = Offset(size.width * 0.50 + 22, size.height * 0.50 - 12),
        waitingPositions = _computeWaiting(size, figureCount),
        slotPositions = _computeSlots(size, slotCount);

  final Size size;
  final int figureCount;
  final int slotCount;
  final Offset guideFeet;
  final Offset shoulder;
  final Offset handRest;
  final List<Offset> waitingPositions;
  final List<Offset> slotPositions;

  static List<Offset> _computeWaiting(Size s, int count) {
    final res = <Offset>[];
    for (var i = 0; i < count; i++) {
      final isLeft = i.isEven;
      final row = i ~/ 2;
      final rows = (count + 1) ~/ 2;
      final yFrac = rows <= 1 ? 0.65 : 0.44 + (row / (rows - 1)) * 0.36;
      final xFrac = isLeft ? 0.14 : 0.86;
      res.add(Offset(s.width * xFrac, s.height * yFrac));
    }
    return res;
  }

  static List<Offset> _computeSlots(Size s, int count) {
    final res = <Offset>[];
    for (var i = 0; i < count; i++) {
      final t = count <= 1 ? 0.5 : i / (count - 1);
      final y = s.height * (0.83 - t * 0.60);
      final x = s.width * 0.50 + math.sin(t * math.pi * 1.4) * (s.width * 0.10);
      res.add(Offset(x, y));
    }
    return res;
  }

  int? hitTestFigure(Offset pos, Set<int> joined) {
    for (var i = 0; i < waitingPositions.length; i++) {
      if (joined.contains(i)) continue;
      final center = Offset(waitingPositions[i].dx, waitingPositions[i].dy - 18);
      if ((center - pos).distance <= 32) return i;
    }
    return null;
  }

  int? hitTestSlot(Offset pos) {
    for (var i = 0; i < slotPositions.length; i++) {
      if ((slotPositions[i] - pos).distance <= 32) return i;
    }
    return null;
  }
}

class _PathPuzzlePainter extends CustomPainter {
  _PathPuzzlePainter({
    required this.geom,
    required this.figures,
    required this.slots,
    required this.joinedBySlot,
    required this.selectedFigureIdx,
    required this.hintFigureIdx,
    required this.hintSlotId,
    required this.animatingFigureIdx,
    required this.animatingSlotId,
    required this.pullProgress,
    required this.ringSlotIdx,
    required this.ringProgress,
    required this.dragPos,
  });

  final _PathLayout geom;
  final List<_PathFigureSpec> figures;
  final List<_PathSlotSpec> slots;
  final Map<String, int> joinedBySlot;
  final int? selectedFigureIdx;
  final int? hintFigureIdx;
  final String? hintSlotId;
  final int? animatingFigureIdx;
  final String? animatingSlotId;
  final double pullProgress;
  final int? ringSlotIdx;
  final double ringProgress;
  final Offset? dragPos;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Tapered winding road
    final road = Path()
      ..moveTo(w * 0.36, h * 0.96)
      ..quadraticBezierTo(w * 0.42, h * 0.65, w * 0.47, h * 0.40)
      ..quadraticBezierTo(w * 0.49, h * 0.24, w * 0.50, h * 0.12)
      ..lineTo(w * 0.55, h * 0.12)
      ..quadraticBezierTo(w * 0.57, h * 0.25, w * 0.58, h * 0.42)
      ..quadraticBezierTo(w * 0.63, h * 0.68, w * 0.66, h * 0.96)
      ..close();

    canvas.drawPath(
      road.shift(const Offset(4, 6)),
      Paint()..color = WjColors.figureDarkOutline.withValues(alpha: 0.20),
    );
    canvas.drawPath(road, Paint()..color = WjColors.path);

    // Centerline dots
    final dotPaint = Paint()..color = WjColors.pathDot.withValues(alpha: 0.75);
    for (var i = 0; i < 6; i++) {
      final t = i / 5;
      final y = h * (0.88 - t * 0.70);
      final x = w * 0.51 + math.sin(t * math.pi * 1.4) * (w * 0.04);
      canvas.drawCircle(Offset(x, y), 3.0 - t * 0.8, dotPaint);
    }

    // Sparkle at top
    canvas.drawPath(
      _starPath(w * 0.525, h * 0.075, 13),
      Paint()..color = WjColors.accentWarm,
    );

    // Draw slots on the path
    for (var s = 0; s < slots.length; s++) {
      final slot = slots[s];
      final pos = geom.slotPositions[s];
      final joinedFigIdx = joinedBySlot[slot.id];
      final isHint = hintSlotId == slot.id;

      if (joinedFigIdx == null) {
        canvas.drawCircle(
          pos,
          17,
          Paint()
            ..color = isHint
                ? WjColors.accentWarm.withValues(alpha: 0.55)
                : WjColors.gentle,
        );
        canvas.drawCircle(
          pos,
          17,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = isHint ? 2.6 : 1.6
            ..color = isHint ? WjColors.bgMid : WjColors.pathDot,
        );
        _paintLabel(canvas, slot.label, Offset(pos.dx, pos.dy + 23), onPath: true);
      } else {
        final fig = figures[joinedFigIdx];
        _drawFigure(canvas, pos, 0.78, light: true);
        _paintLabel(canvas, fig.label, Offset(pos.dx, pos.dy + 13), onPath: true);
      }

      if (ringSlotIdx == s) {
        final r = 8.0 + 26.0 * ringProgress;
        canvas.drawCircle(
          Offset(pos.dx, pos.dy - 10),
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0
            ..color = Colors.white.withValues(alpha: 0.9 * (1 - ringProgress)),
        );
      }
    }

    // Draw waiting figures off-path
    final joinedSet = joinedBySlot.values.toSet();
    for (var i = 0; i < figures.length; i++) {
      if (joinedSet.contains(i) || animatingFigureIdx == i) continue;
      final pos = geom.waitingPositions[i];
      final selected = selectedFigureIdx == i || hintFigureIdx == i;
      if (selected) {
        canvas.drawCircle(
          Offset(pos.dx, pos.dy - 16),
          23,
          Paint()..color = WjColors.bgGlow.withValues(alpha: 0.55),
        );
      }
      _drawFigure(canvas, pos, 0.95, light: false);
      _paintLabel(canvas, figures[i].label, Offset(pos.dx, pos.dy + 13));
    }

    // Draw Guide + arm (reaching/pulling if active, else dragging or resting)
    _drawFigure(canvas, geom.guideFeet, 1.08, light: true);
    Offset handEnd = geom.handRest;
    if (dragPos != null) {
      handEnd = dragPos!;
    } else if (animatingFigureIdx != null && animatingSlotId != null) {
      final from = geom.waitingPositions[animatingFigureIdx!];
      final slotIdx = slots.indexWhere((s) => s.id == animatingSlotId);
      final to = slotIdx >= 0 ? geom.slotPositions[slotIdx] : geom.handRest;
      final figPos = Offset.lerp(from, to, pullProgress)!;
      handEnd = Offset(figPos.dx, figPos.dy - 12);
      _drawFigure(
        canvas,
        figPos,
        0.95 - 0.17 * pullProgress,
        light: pullProgress > 0.6,
      );
    } else if (selectedFigureIdx != null) {
      final target = geom.waitingPositions[selectedFigureIdx!];
      handEnd = Offset.lerp(geom.handRest, Offset(target.dx, target.dy - 14), 0.45)!;
    }
    _drawArm(canvas, geom.shoulder, handEnd);
  }

  void _drawFigure(Canvas canvas, Offset feet, double scale, {required bool light}) {
    final fill = light ? WjColors.figureLight : WjColors.figureDark;
    final stroke =
        light ? WjColors.figureLightOutline : WjColors.figureDarkOutline;
    canvas.save();
    canvas.translate(feet.dx, feet.dy);
    canvas.scale(scale);
    final fp = Paint()..color = fill;
    final sp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = stroke;
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-11, -25, 22, 25),
      const Radius.circular(10),
    );
    canvas.drawRRect(body, fp);
    canvas.drawRRect(body, sp);
    canvas.drawCircle(const Offset(0, -35), 9.6, fp);
    canvas.drawCircle(const Offset(0, -35), 9.6, sp);
    canvas.restore();
  }

  void _drawArm(Canvas canvas, Offset from, Offset end) {
    Paint line(double w, Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = c;
    canvas.drawLine(from, end, line(12, WjColors.figureLightOutline));
    canvas.drawLine(from, end, line(6, WjColors.figureLight));
    canvas.drawCircle(end, 10.5, Paint()..color = WjColors.figureLightOutline);
    canvas.drawCircle(end, 7.3, Paint()..color = WjColors.figureLight);
  }

  void _paintLabel(Canvas canvas, String text, Offset center, {bool onPath = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: WjTextStyles.fontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: onPath ? WjColors.ink : WjColors.path,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final bgRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: tp.width + 12,
        height: tp.height + 4,
      ),
      const Radius.circular(999),
    );
    canvas.drawRRect(
      bgRect,
      Paint()
        ..color = onPath
            ? WjColors.gentle.withValues(alpha: 0.92)
            : WjColors.figureDarkOutline.withValues(alpha: 0.65),
    );
    tp.paint(
      canvas,
      Offset(center.dx - tp.width / 2, center.dy - tp.height / 2),
    );
  }

  Path _starPath(double cx, double cy, double r) {
    final p = Path();
    for (var k = 0; k < 8; k++) {
      final a = math.pi / 4 * k - math.pi / 2;
      final rr = k.isEven ? r : r * 0.24;
      final x = cx + rr * math.cos(a);
      final y = cy + rr * math.sin(a);
      if (k == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    return p..close();
  }

  @override
  bool shouldRepaint(covariant _PathPuzzlePainter old) => true;
}
