import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Result screen at the end of First Journey (`references/onboarding-routing.md` §2).
///
/// Shows the Junction map with the first line lit and a warm one-line teaser.
/// Never displays lane ids, religion labels, or "prospect".
class JourneyResultScreen extends StatelessWidget {
  const JourneyResultScreen({
    super.key,
    required this.teaser,
    required this.onStart,
  });

  final String teaser;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: WjBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 210,
                      child: CustomPaint(
                        painter: _JunctionMapPreviewPainter(),
                        child: Semantics(
                          label:
                              'Junction map preview with Arrivals line lit toward the sparkle',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Your journey is ready.',
                              style: WjTextStyles.display,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              teaser,
                              style: WjTextStyles.verse,
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: WjColors.gentle,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.directions_transit_rounded,
                                    color: WjColors.bgMid,
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Arrivals · Platform Open',
                                          style: TextStyle(
                                            fontFamily: WjTextStyles.fontFamily,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                            color: WjColors.ink,
                                          ),
                                        ),
                                        Text(
                                          'You can change your path anytime in Settings.',
                                          style: WjTextStyles.caption,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: onStart,
                                child: const Text('Step onto Arrivals'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JunctionMapPreviewPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    // Two paths merging into one rising trunk toward the sparkle.
    final leftBranch = Path()
      ..moveTo(cx - 110, h - 10)
      ..quadraticBezierTo(cx - 45, h * 0.62, cx, h * 0.52);
    final rightBranch = Path()
      ..moveTo(cx + 110, h - 10)
      ..quadraticBezierTo(cx + 45, h * 0.62, cx, h * 0.52);
    final trunk = Path()
      ..moveTo(cx, h * 0.52)
      ..quadraticBezierTo(cx + 4, h * 0.30, cx + 14, h * 0.15);

    final dimRoad = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 14
      ..color = WjColors.path.withValues(alpha: 0.38);

    final litRoad = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 18
      ..color = WjColors.path;

    // Right branch + trunk subtly lit; left branch lit as Arrivals opener.
    canvas.drawPath(rightBranch, dimRoad);
    canvas.drawPath(trunk, dimRoad);
    canvas.drawPath(leftBranch, litRoad);

    // Sparkle at top.
    final sparkCenter = Offset(cx + 14, h * 0.14);
    final star = _starPath(sparkCenter.dx, sparkCenter.dy, 18);
    canvas.drawCircle(
      sparkCenter,
      30,
      Paint()..color = WjColors.bgGlow.withValues(alpha: 0.35),
    );
    canvas.drawPath(star, Paint()..color = WjColors.accentWarm);

    // Station dot on Arrivals (lit).
    final arrivalsNode = Offset(cx - 58, h * 0.68);
    canvas.drawCircle(
      arrivalsNode,
      14,
      Paint()..color = WjColors.figureLight,
    );
    canvas.drawCircle(
      arrivalsNode,
      14,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = WjColors.figureLightOutline,
    );

    // Small guide figure at the junction.
    _drawGuide(canvas, Offset(cx, h * 0.52));
  }

  void _drawGuide(Canvas canvas, Offset feet) {
    final fill = Paint()..color = WjColors.figureLight;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = WjColors.figureLightOutline;
    canvas.save();
    canvas.translate(feet.dx, feet.dy);
    canvas.scale(0.85);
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
