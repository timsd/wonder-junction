import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../stage_progress/stage_config.dart';

/// Custom-painted Junction path with lit branches, station nodes, Guide figure,
/// and place-growth props (lamps, benches, trees, village) per `visual-style.md` §3.
class JunctionMapPainter extends CustomPainter {
  JunctionMapPainter({
    required this.stages,
    required this.unlockedStageIds,
    required this.selectedStageId,
    required this.activeStageId,
    required this.growthCount,
    this.stageProgress = 0.0,
  });

  final List<StageConfig> stages;
  final Set<String> unlockedStageIds;
  final String selectedStageId;
  final String activeStageId;
  final int growthCount;

  /// Normalized (0..1) progress along the active stage toward the next station.
  final double stageProgress;

  /// Normalized (0..1) station node anchors matching the Junction geometry.
  static List<Offset> nodeOffsets(Size size, int count) {
    final w = size.width;
    final h = size.height;
    final anchors = <Offset>[
      Offset(w * 0.28, h * 0.80), // Arrivals (left incoming branch)
      Offset(w * 0.64, h * 0.65), // Crossroads (junction merge)
      Offset(w * 0.42, h * 0.48), // Lantern Line (trunk bend)
      Offset(w * 0.58, h * 0.31), // Bridge Line (upper crossing)
      Offset(w * 0.50, h * 0.14), // Home Station (below sparkle)
    ];
    if (count <= anchors.length) {
      return anchors.sublist(0, count);
    }
    return anchors;
  }

  /// Hit-tests tap [position] against rendered station nodes.
  static int? hitTestNode(Size size, int count, Offset position) {
    final nodes = nodeOffsets(size, count);
    for (var i = 0; i < nodes.length; i++) {
      if ((nodes[i] - position).distance <= 32.0) {
        return i;
      }
    }
    return null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final nodes = nodeOffsets(size, stages.length);

    // Feeder branches converging toward Crossroads.
    final leftBranch = Path()
      ..moveTo(w * 0.10, h * 0.96)
      ..quadraticBezierTo(w * 0.18, h * 0.85, nodes[0].dx, nodes[0].dy)
      ..quadraticBezierTo(w * 0.45, h * 0.76, w * 0.50, h * 0.69);

    final rightBranch = Path()
      ..moveTo(w * 0.90, h * 0.96)
      ..quadraticBezierTo(w * 0.72, h * 0.80, w * 0.50, h * 0.69);

    final unlitRoad = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 18
      ..color = WjColors.path.withValues(alpha: 0.28);

    final litRoad = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 20
      ..color = WjColors.path;

    final shadowRoad = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 22
      ..color = WjColors.figureDarkOutline.withValues(alpha: 0.18);

    // Draw base branches (left is always lit with Arrivals; right stays soft path).
    canvas.drawPath(leftBranch.shift(const Offset(3, 5)), shadowRoad);
    canvas.drawPath(rightBranch, unlitRoad);
    canvas.drawPath(leftBranch, litRoad);

    // Draw trunk segments between consecutive stations.
    if (nodes.length >= 2) {
      // Connect merge point to Crossroads, then each subsequent station.
      _drawSegment(
        canvas,
        Offset(w * 0.50, h * 0.69),
        nodes[1],
        unlockedStageIds.contains(stages[1].id),
        litRoad,
        unlitRoad,
        shadowRoad,
      );
      for (var i = 1; i < nodes.length - 1; i++) {
        final nextUnlocked = unlockedStageIds.contains(stages[i + 1].id);
        _drawSegment(
          canvas,
          nodes[i],
          nodes[i + 1],
          nextUnlocked,
          litRoad,
          unlitRoad,
          shadowRoad,
        );
      }
    }

    // Centerline dots on lit paths.
    final dotPaint = Paint()..color = WjColors.pathDot.withValues(alpha: 0.78);
    for (final pt in [
      Offset(w * 0.19, h * 0.88),
      Offset(w * 0.39, h * 0.75),
      if (nodes.length > 2 && unlockedStageIds.contains(stages[2].id))
        Offset.lerp(nodes[1], nodes[2], 0.5)!,
      if (nodes.length > 3 && unlockedStageIds.contains(stages[3].id))
        Offset.lerp(nodes[2], nodes[3], 0.5)!,
      if (nodes.length > 4 && unlockedStageIds.contains(stages[4].id))
        Offset.lerp(nodes[3], nodes[4], 0.5)!,
    ]) {
      canvas.drawCircle(pt, 2.8, dotPaint);
    }

    // Place-growth props beside the path (trees, lamp, bench, village).
    _drawGrowthProps(canvas, size);

    // Sparkle above Home Station (shown cleanly until Bridge Line is reached).
    final reachedBridge = (stages.length >= 4 &&
            unlockedStageIds.contains(stages[3].id)) ||
        (stages.length >= 5 && unlockedStageIds.contains(stages[4].id));
    final sparkCenter = Offset(w * 0.50, h * 0.045);
    canvas.drawCircle(
      sparkCenter,
      26,
      Paint()..color = WjColors.bgGlow.withValues(alpha: 0.42),
    );
    canvas.drawPath(
      _starPath(sparkCenter.dx, sparkCenter.dy, 15),
      Paint()..color = WjColors.accentWarm,
    );

    // Warm Home Station sanctuary house renders once the player reaches Bridge Line;
    // earlier in the journey only the hopeful star light glows ahead.
    if (nodes.length >= 5 && reachedBridge) {
      final homeUnlocked = unlockedStageIds.contains(stages[4].id);
      _drawHomeStationArt(canvas, nodes[4], homeUnlocked);
    }

    // Draw station nodes first, then the Guide gliding smoothly along the path.
    final activeIdx = stages.indexWhere((s) => s.id == activeStageId);
    final progressClamped = stageProgress.clamp(0.0, 1.0);

    // Light the road progressively as the player walks toward the next station.
    if (activeIdx >= 0 &&
        activeIdx < nodes.length - 1 &&
        progressClamped > 0 &&
        !unlockedStageIds.contains(stages[activeIdx + 1].id)) {
      final segPath = _segmentPathForStage(nodes, size, activeIdx);
      final metrics = segPath.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final m = metrics.first;
        final partial = m.extractPath(0, m.length * progressClamped);
        canvas.drawPath(partial.shift(const Offset(3, 5)), shadowRoad);
        canvas.drawPath(partial, litRoad);
      }
    }

    for (var i = 0; i < nodes.length; i++) {
      final stage = stages[i];
      final pos = nodes[i];
      final unlocked = unlockedStageIds.contains(stage.id);
      final selected = stage.id == selectedStageId;

      if (selected) {
        canvas.drawCircle(
          pos,
          24,
          Paint()..color = Colors.white.withValues(alpha: 0.36),
        );
      }

      final radius = selected ? 17.0 : 14.0;
      canvas.drawCircle(
        pos,
        radius,
        Paint()
          ..color = unlocked ? stage.palette.nodeAccent : WjColors.figureDark,
      );
      canvas.drawCircle(
        pos,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = selected ? 3.2 : 2.4
          ..color = unlocked
              ? WjColors.figureLightOutline
              : WjColors.figureDarkOutline,
      );
    }

    // Place Guide figure gradually moving along the path toward the next junction.
    if (activeIdx >= 0 && activeIdx < nodes.length) {
      Offset guideAnchor = Offset(
        nodes[activeIdx].dx + 22,
        nodes[activeIdx].dy + 12,
      );
      if (activeIdx < nodes.length - 1 && progressClamped > 0.01) {
        final nextUnlocked = unlockedStageIds.contains(stages[activeIdx + 1].id);
        final visualFraction =
            nextUnlocked ? progressClamped : (progressClamped * 0.90);
        final segPath = _segmentPathForStage(nodes, size, activeIdx);
        final metrics = segPath.computeMetrics().toList();
        if (metrics.isNotEmpty) {
          final m = metrics.first;
          final tangent = m.getTangentForOffset(m.length * visualFraction);
          if (tangent != null) {
            guideAnchor = Offset(tangent.position.dx, tangent.position.dy + 4);
          }
        }
      }
      // Warm soft halo beneath the moving Guide figure.
      canvas.drawCircle(
        Offset(guideAnchor.dx, guideAnchor.dy - 10),
        17,
        Paint()..color = WjColors.accentWarm.withValues(alpha: 0.28),
      );
      _drawGuide(canvas, guideAnchor);
    }
  }

  Path _segmentPathForStage(List<Offset> nodes, Size size, int stageIndex) {
    final a = nodes[stageIndex];
    final b = nodes[stageIndex + 1];
    if (stageIndex == 0) {
      final merge = Offset(size.width * 0.50, size.height * 0.69);
      return Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(merge.dx, merge.dy, b.dx, b.dy);
    }
    final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final ctrl = Offset(mid.dx + (a.dx < b.dx ? -18 : 18), mid.dy);
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(ctrl.dx, ctrl.dy, b.dx, b.dy);
  }

  void _drawSegment(
    Canvas canvas,
    Offset a,
    Offset b,
    bool lit,
    Paint litRoad,
    Paint unlitRoad,
    Paint shadowRoad,
  ) {
    final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    final ctrl = Offset(mid.dx + (a.dx < b.dx ? -18 : 18), mid.dy);
    final p = Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(ctrl.dx, ctrl.dy, b.dx, b.dy);
    if (lit) {
      canvas.drawPath(p.shift(const Offset(3, 5)), shadowRoad);
      canvas.drawPath(p, litRoad);
    } else {
      canvas.drawPath(p, unlitRoad);
    }
  }

  void _drawGrowthProps(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Gentle trees always frame the station quietly; more items grow with play.
    _drawTree(canvas, Offset(w * 0.14, h * 0.66), 0.9);
    if (growthCount >= 1) {
      _drawLampPost(canvas, Offset(w * 0.40, h * 0.85));
    }
    if (growthCount >= 3) {
      _drawBench(canvas, Offset(w * 0.78, h * 0.76));
    }
    if (growthCount >= 6) {
      _drawTree(canvas, Offset(w * 0.84, h * 0.56), 1.0);
    }
    if (growthCount >= 10) {
      _drawLampPost(canvas, Offset(w * 0.24, h * 0.48));
    }
    if (growthCount >= 14) {
      _drawTree(canvas, Offset(w * 0.76, h * 0.36), 0.85);
    }
    if (growthCount >= 18) {
      _drawCottage(canvas, Offset(w * 0.26, h * 0.22));
    }
  }

  void _drawTree(Canvas canvas, Offset base, double scale) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(scale);
    canvas.drawLine(
      Offset.zero,
      const Offset(0, -14),
      Paint()
        ..color = WjColors.figureDarkOutline
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(0, -22),
      11,
      Paint()..color = WjColors.pathDot,
    );
    canvas.drawCircle(
      const Offset(0, -22),
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = WjColors.figureLightOutline,
    );
    canvas.restore();
  }

  void _drawLampPost(Canvas canvas, Offset base) {
    canvas.drawLine(
      base,
      Offset(base.dx, base.dy - 24),
      Paint()
        ..color = WjColors.figureDarkOutline
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(base.dx, base.dy - 26),
      8,
      Paint()..color = WjColors.accentWarm.withValues(alpha: 0.45),
    );
    canvas.drawCircle(
      Offset(base.dx, base.dy - 26),
      4.5,
      Paint()..color = WjColors.accentWarm,
    );
  }

  void _drawBench(Canvas canvas, Offset center) {
    final benchPaint = Paint()
      ..color = WjColors.path
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(center.dx - 11, center.dy),
      Offset(center.dx + 11, center.dy),
      benchPaint,
    );
    canvas.drawLine(
      Offset(center.dx - 8, center.dy),
      Offset(center.dx - 8, center.dy + 6),
      benchPaint,
    );
    canvas.drawLine(
      Offset(center.dx + 8, center.dy),
      Offset(center.dx + 8, center.dy + 6),
      benchPaint,
    );
  }

  void _drawCottage(Canvas canvas, Offset center) {
    final roof = Path()
      ..moveTo(center.dx - 14, center.dy)
      ..lineTo(center.dx, center.dy - 12)
      ..lineTo(center.dx + 14, center.dy)
      ..close();
    canvas.drawRect(
      Rect.fromCenter(center: Offset(center.dx, center.dy + 7), width: 22, height: 14),
      Paint()..color = WjColors.path,
    );
    canvas.drawPath(roof, Paint()..color = WjColors.accentWarm);
  }

  /// Warm Home Station sanctuary house & glowing doorway lantern at the final stop.
  void _drawHomeStationArt(Canvas canvas, Offset nodeCenter, bool unlocked) {
    final center = Offset(nodeCenter.dx, nodeCenter.dy - 22);
    final wallColor = unlocked
        ? WjColors.path
        : WjColors.path.withValues(alpha: 0.34);
    final roofColor = unlocked
        ? WjColors.stageGold
        : WjColors.figureDarkOutline.withValues(alpha: 0.55);
    final outlineColor = unlocked
        ? WjColors.figureLightOutline
        : WjColors.figureDarkOutline.withValues(alpha: 0.65);

    if (unlocked) {
      canvas.drawCircle(
        Offset(center.dx, center.dy - 2),
        34,
        Paint()..color = WjColors.stageGold.withValues(alpha: 0.22),
      );
      canvas.drawCircle(
        Offset(center.dx, center.dy + 2),
        22,
        Paint()..color = WjColors.accentWarm.withValues(alpha: 0.28),
      );
    }

    // House walls
    final walls = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(center.dx, center.dy + 6),
        width: 38,
        height: 22,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(walls, Paint()..color = wallColor);
    canvas.drawRRect(
      walls,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = outlineColor,
    );

    // Chimney
    canvas.drawRect(
      Rect.fromLTWH(center.dx + 8, center.dy - 17, 5.5, 11),
      Paint()..color = unlocked ? WjColors.stageSunrise : outlineColor,
    );

    // Pitched welcome roof
    final roof = Path()
      ..moveTo(center.dx - 24, center.dy - 3)
      ..lineTo(center.dx, center.dy - 20)
      ..lineTo(center.dx + 24, center.dy - 3)
      ..close();
    canvas.drawPath(roof, Paint()..color = roofColor);
    canvas.drawPath(
      roof,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..color = outlineColor,
    );

    // Arched glowing doorway ("Open the Door")
    final doorRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(center.dx - 5.5, center.dy + 3, 11, 14),
      topLeft: const Radius.circular(5.5),
      topRight: const Radius.circular(5.5),
    );
    canvas.drawRRect(
      doorRect,
      Paint()
        ..color = unlocked
            ? WjColors.accentWarm
            : WjColors.figureDark.withValues(alpha: 0.7),
    );

    // Warm side windows
    final windowPaint = Paint()
      ..color = unlocked
          ? const Color(0xFFFEF08A)
          : WjColors.figureDark.withValues(alpha: 0.55);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(center.dx - 15, center.dy + 2, 6, 6),
        const Radius.circular(1.5),
      ),
      windowPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(center.dx + 9, center.dy + 2, 6, 6),
        const Radius.circular(1.5),
      ),
      windowPaint,
    );

    // Porch lantern dot right beside the doorway
    if (unlocked) {
      canvas.drawCircle(
        Offset(center.dx + 23, center.dy + 5),
        5.5,
        Paint()..color = WjColors.accentWarm.withValues(alpha: 0.45),
      );
      canvas.drawCircle(
        Offset(center.dx + 23, center.dy + 5),
        2.6,
        Paint()..color = const Color(0xFFFFFBEB),
      );
    }
  }

  void _drawGuide(Canvas canvas, Offset feet) {
    final fill = Paint()..color = WjColors.figureLight;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = WjColors.figureLightOutline;
    canvas.save();
    canvas.translate(feet.dx, feet.dy);
    canvas.scale(0.68);
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-11, -25, 22, 25),
      const Radius.circular(10),
    );
    canvas.drawRRect(body, fill);
    canvas.drawRRect(body, stroke);
    canvas.drawCircle(const Offset(0, -35), 9.6, fill);
    canvas.drawCircle(const Offset(0, -35), 9.6, stroke);
    canvas.restore();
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
  bool shouldRepaint(covariant JunctionMapPainter old) {
    return old.selectedStageId != selectedStageId ||
        old.activeStageId != activeStageId ||
        old.growthCount != growthCount ||
        old.stageProgress != stageProgress ||
        old.unlockedStageIds.length != unlockedStageIds.length;
  }
}
