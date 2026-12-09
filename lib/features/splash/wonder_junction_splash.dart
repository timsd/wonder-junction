// Wonder Junction opening animation (Flutter).
// Mirrors out/splash/wonder_junction_splash.svg frame for frame, using wj_splash_geometry.dart.
//
// Setup:
//  1. Put both .dart files in lib/features/splash/.
//  2. Bundle Nunito (ExtraBold 800) in pubspec.yaml under family "Nunito".
//  3. Use it as the first route:
//       WonderJunctionSplash(
//         quick: hasSeenFullSplash,           // returning users: ~1.6 s
//         onFinished: () => context.go(hasProfile ? '/junction' : '/first-journey'),
//       )
//
// NOTE: written without a Flutter toolchain in the authoring environment. Run `flutter analyze`
// and fix anything it reports before shipping.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'wj_splash_geometry.dart';

const _bgDeep = Color(0xFF17701F);
const _bgMid = Color(0xFF2C9F2C);
const _bgBright = Color(0xFF6FDC36);
const _bgGlow = Color(0xFFD4FF8A);
const _pathTop = Color(0xFFEEFBDD);
const _pathBot = Color(0xFFFFFFFF);
const _pathDot = Color(0xFF8FD35A);
const _light = Color(0xFFB4F55C);
const _outL = Color(0xFF106018);
const _dark = Color(0xFF0C4A14);
const _outD = Color(0xFF052E0A);
const _spark = Color(0xFFFFF6C2);
const _cream = Color(0xFFF6FCEE);

class WonderJunctionSplash extends StatefulWidget {
  const WonderJunctionSplash({super.key, required this.onFinished, this.quick = false});

  final VoidCallback onFinished;

  /// Short fade-in of the finished logo (returning users, reduce-motion).
  final bool quick;

  @override
  State<WonderJunctionSplash> createState() => _WonderJunctionSplashState();
}

class _WonderJunctionSplashState extends State<WonderJunctionSplash> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  bool _quick = false;
  bool _done = false;
  ui.Image? _aliveLogo;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this);
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && !_done) {
        _done = true;
        widget.onFinished();
      }
    });
    unawaited(_loadAliveLogo());
  }

  Future<void> _loadAliveLogo() async {
    try {
      final data = await rootBundle.load('assets/brand/logo/alive_logo.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 64,
        targetHeight: 64,
      );
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() => _aliveLogo = frame.image);
      } else {
        frame.image.dispose();
      }
    } catch (_) {
      // Fallback cleanly to text-only if asset cannot decode in headless tests.
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _done) return;
    _quick = widget.quick || MediaQuery.of(context).disableAnimations;
    _c.duration = Duration(milliseconds: _quick ? 1600 : (WjTimeline.playUntil * 1000).round());
    _c.forward();
  }

  @override
  void dispose() {
    _aliveLogo?.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Wonder Junction, designed by ALIVE-NG',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final secs = _c.value * (_c.duration!.inMilliseconds / 1000.0);
          return CustomPaint(
            size: Size.infinite,
            painter: WjSplashPainter(
              t: _quick ? 5.9 : secs, // 5.9 s = fully composed logo
              fade: _quick ? (secs / 0.5).clamp(0.0, 1.0) : null,
              aliveLogo: _aliveLogo,
            ),
          );
        },
      ),
    );
  }
}

double _ss(double u) => u * u * (3 - 2 * u);
double _clamp(double u) => u < 0 ? 0 : (u > 1 ? 1 : u);
double _prog(double t, String k) {
  final ab = WjTimeline.t[k]!;
  return _ss(_clamp((t - ab[0]) / (ab[1] - ab[0])));
}

double _backOut(double u, [double k = 1.7]) {
  final x = _clamp(u) - 1;
  return x * x * ((k + 1) * x + k) + 1;
}

Offset _lerp(Offset a, Offset b, double u) => Offset(a.dx + (b.dx - a.dx) * u, a.dy + (b.dy - a.dy) * u);

class WjSplashPainter extends CustomPainter {
  WjSplashPainter({required this.t, this.fade, this.aliveLogo});

  final double t; // seconds on the splash timeline
  final double? fade; // overrides the global fade-in (quick mode)
  final ui.Image? aliveLogo;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;

    // Global fade (in at start; the app navigates away before the SVG's fade-out).
    final tl = WjTimeline.t;
    final globalOpacity = fade ?? _clamp(t / tl['fadeIn']![1]);
    canvas.drawRect(full, Paint()..color = _bgDeep);
    canvas.saveLayer(full, Paint()..color = Color.fromRGBO(255, 255, 255, globalOpacity));

    // Background glow grows from 0.3 s to 2.4 s.
    final glow = _ss(_clamp((t - 0.3) / 2.1));
    final bgShader = ui.Gradient.radial(
      Offset(size.width * 0.63, size.height * 0.20),
      size.longestSide * 0.95,
      const [_bgGlow, _bgBright, _bgMid, _bgDeep],
      const [0.0, 0.26, 0.62, 1.0],
    );
    canvas.drawRect(full, Paint()..shader = bgShader..color = Color.fromRGBO(255, 255, 255, glow));

    // Fit the 360 x 640 design into the screen, centered.
    final s = math.min(size.width / 360, size.height / 640);
    canvas.save();
    canvas.translate((size.width - 360 * s) / 2, (size.height - 640 * s) / 2);
    canvas.scale(s);

    _paintArt(canvas);
    _paintTexts(canvas);

    canvas.restore();
    canvas.restore();
  }

  // ---------------------------------------------------------------- art
  void _paintArt(Canvas canvas) {
    canvas.save();
    canvas.translate(WjGeometry.artOffsetX, WjGeometry.artOffsetY);

    // Paths, faded out toward the bottom of the art area.
    const bounds = Rect.fromLTWH(-40, -40, 440, 460);
    canvas.saveLayer(bounds, Paint());
    final ab = _prog(t, 'drawAb');
    final tt = _prog(t, 'drawT');
    _drawPath(canvas, WjGeometry.aLeft, WjGeometry.aRight, ab);
    _drawPath(canvas, WjGeometry.bLeft, WjGeometry.bRight, ab);
    _drawPath(canvas, WjGeometry.tLeft, WjGeometry.tRight, tt);
    final dotOpacity = _prog(t, 'dots');
    if (dotOpacity > 0) {
      final p = Paint()..color = _pathDot.withValues(alpha: 0.75 * dotOpacity);
      for (final d in WjGeometry.dots) {
        canvas.drawCircle(Offset(d[0], d[1]), d[2], p);
      }
    }
    canvas.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          const Offset(0, -40),
          const Offset(0, 420),
          const [Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
          const [0.0, 0.72, 0.97],
        ),
    );
    canvas.restore();

    final sparkScale = _sparkScale();

    // Glow behind the sparkle.
    final double glowR = 74.0 * math.min<double>(sparkScale, 1.0) +
        60.0 * math.max<double>(sparkScale - 1.0, 0.0);
    if (glowR > 0.5) {
      canvas.drawCircle(
        WjGeometry.spark,
        glowR,
        Paint()
          ..shader = ui.Gradient.radial(
            WjGeometry.spark,
            glowR,
            [
              const Color(0xF2FFFFFF),
              _bgGlow.withValues(alpha: 0.55),
              _bgGlow.withValues(alpha: 0.0),
            ],
            const [0.0, 0.35, 1.0],
          ),
      );
    }

    // Waiting people: dark, then light when the hand touches them.
    final figPop = _backOut((t - WjTimeline.t['figs']![0]) / (WjTimeline.t['figs']![1] - WjTimeline.t['figs']![0]));
    if (t >= WjTimeline.t['figs']![0]) {
      _drawFigure(canvas, WjGeometry.figA, WjGeometry.figScale * figPop, _turn('turnA'));
      _drawFigure(canvas, WjGeometry.figB, WjGeometry.figScale * figPop, _turn('turnB'));
    }
    _drawRing(canvas, WjGeometry.figA, 'ringA');
    _drawRing(canvas, WjGeometry.figB, 'ringB');

    // Guide + arm.
    final gk = WjTimeline.t['guide']!;
    if (t >= gk[0]) {
      final gp = _backOut((t - gk[0]) / (gk[1] - gk[0]));
      _drawFigure(canvas, WjGeometry.guideFeet, WjGeometry.guideScale * gp, 1.0);
      final armOpacity = _clamp((t - (gk[0] + 0.25)) / (gk[1] - (gk[0] + 0.25)));
      _drawArm(canvas, _armEnd(), armOpacity);
    }

    // Sparkle and its little companions.
    if (sparkScale > 0) {
      canvas.save();
      canvas.translate(WjGeometry.spark.dx, WjGeometry.spark.dy);
      canvas.scale(sparkScale);
      final star = _starPath(0, 0, 36);
      canvas.drawPath(star, Paint()..color = _spark);
      canvas.drawPath(
        star,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      );
      canvas.restore();
    }
    final smallOp = t < WjTimeline.t['spark']![1] ? 0.0 : (0.55 + 0.4 * math.sin(t * 2.6)).clamp(0.0, 1.0);
    if (smallOp > 0) {
      final p = Paint()..color = _spark.withValues(alpha: smallOp);
      canvas.drawPath(_starPath(WjGeometry.spark.dx - 38, WjGeometry.spark.dy + 24, 10), p);
      canvas.drawPath(_starPath(WjGeometry.spark.dx + 34, WjGeometry.spark.dy + 34, 8), p);
    }

    canvas.restore();
  }

  void _drawPath(Canvas canvas, List<Offset> left, List<Offset> right, double p) {
    if (p <= 0) return;
    final k = p * WjGeometry.n;
    final i = k.floor().clamp(0, WjGeometry.n);
    final frac = k - i;
    final l = <Offset>[...left.sublist(0, i + 1)];
    final r = <Offset>[...right.sublist(0, i + 1)];
    if (i < WjGeometry.n && frac > 0) {
      l.add(_lerp(left[i], left[i + 1], frac));
      r.add(_lerp(right[i], right[i + 1], frac));
    }
    if (l.length < 2) return;
    final path = Path()..moveTo(l.first.dx, l.first.dy);
    for (final pt in l.skip(1)) {
      path.lineTo(pt.dx, pt.dy);
    }
    for (final pt in r.reversed) {
      path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas.drawPath(path.shift(const Offset(5, 7)), Paint()..color = const Color(0x380A4A12));
    canvas.drawPath(
      path,
      Paint()..shader = ui.Gradient.linear(const Offset(0, 400), const Offset(0, 80), const [_pathBot, _pathTop]),
    );
  }

  /// 0 = dark (waiting), 1 = light (joined).
  double _turn(String key) => _prog(t, key);

  void _drawFigure(Canvas canvas, Offset feet, double scale, double lightAmount) {
    if (scale <= 0) return;
    final fill = Color.lerp(_dark, _light, lightAmount)!;
    final stroke = Color.lerp(_outD, _outL, lightAmount)!;
    canvas.save();
    canvas.translate(feet.dx, feet.dy);
    canvas.scale(scale);
    final fp = Paint()..color = fill;
    final sp = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = stroke;
    final body = RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -25, 22, 25), const Radius.circular(10));
    canvas.drawRRect(body, fp);
    canvas.drawRRect(body, sp);
    canvas.drawCircle(const Offset(0, -35), 9.6, fp);
    canvas.drawCircle(const Offset(0, -35), 9.6, sp);
    canvas.restore();
  }

  void _drawRing(Canvas canvas, Offset feet, String key) {
    final ab = WjTimeline.t[key]!;
    if (t < ab[0] || t > ab[1]) return;
    final u = (t - ab[0]) / (ab[1] - ab[0]);
    final center = Offset(feet.dx, feet.dy - 14 * WjGeometry.figScale);
    canvas.drawCircle(
      center,
      10 + 30 * u,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..color = Colors.white.withValues(alpha: 0.9 * (1 - u)),
    );
  }

  Offset _armEnd() {
    final a = Offset(WjGeometry.figA.dx + 6, WjGeometry.figA.dy - 14 * WjGeometry.figScale);
    final b = Offset(WjGeometry.figB.dx - 6, WjGeometry.figB.dy - 14 * WjGeometry.figScale);
    final tl = WjTimeline.t;
    if (t < tl['reachA']![0]) return WjGeometry.rest;
    if (t < tl['reachA']![1]) return _lerp(WjGeometry.rest, a, _prog(t, 'reachA'));
    if (t < tl['backA']![0]) return a;
    if (t < tl['backA']![1]) return _lerp(a, WjGeometry.rest, _prog(t, 'backA'));
    if (t < tl['reachB']![0]) return WjGeometry.rest;
    if (t < tl['reachB']![1]) return _lerp(WjGeometry.rest, b, _prog(t, 'reachB'));
    if (t < tl['backB']![0]) return b;
    if (t < tl['backB']![1]) return _lerp(b, WjGeometry.rest, _prog(t, 'backB'));
    if (t < tl['armUp']![0]) return WjGeometry.rest;
    return _lerp(WjGeometry.rest, WjGeometry.pointUp, _prog(t, 'armUp'));
  }

  void _drawArm(Canvas canvas, Offset end, double opacity) {
    if (opacity <= 0) return;
    final from = WjGeometry.shoulder;
    Paint line(double w, Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w
      ..color = c.withValues(alpha: opacity);
    canvas.drawLine(from, end, line(12, _outL));
    canvas.drawLine(from, end, line(6, _light));
    canvas.drawCircle(end, 10.5, Paint()..color = _outL.withValues(alpha: opacity));
    canvas.drawCircle(end, 7.3, Paint()..color = _light.withValues(alpha: opacity));
  }

  double _sparkScale() {
    final tl = WjTimeline.t;
    final a = tl['spark']![0], b = tl['spark']![1];
    if (t < a) return 0;
    if (t < b) return _backOut((t - a) / (b - a));
    var s = 1.0 + 0.06 * math.sin((t - b) * 2 * math.pi / 2.2);
    final bu = tl['burst']!;
    if (t >= bu[0] && t <= bu[1]) {
      s += 0.32 * math.sin(math.pi * (t - bu[0]) / (bu[1] - bu[0]));
    }
    return s;
  }

  Path _starPath(double cx, double cy, double r, [double inner = 0.22]) {
    final p = Path();
    for (var k = 0; k < 8; k++) {
      final a = math.pi / 4 * k - math.pi / 2;
      final rr = k.isEven ? r : r * inner;
      final x = cx + rr * math.cos(a), y = cy + rr * math.sin(a);
      if (k == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    return p..close();
  }

  // ---------------------------------------------------------------- text
  void _paintTexts(Canvas canvas) {
    final wOp = _prog(t, 'word');
    if (wOp > 0) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'Wonder Junction',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontWeight: FontWeight.w800,
            fontSize: 35,
            letterSpacing: 0.5,
            color: _cream.withValues(alpha: wOp),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dy = ui.lerpDouble(16, 0, _prog(t, 'word'))!;
      tp.paint(
        canvas,
        Offset((360 - tp.width) / 2, WjGeometry.wordBaseline + dy - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic)),
      );
    }
    final cOp = _prog(t, 'caption') * 0.85;
    if (cOp > 0) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'DESIGNED BY ALIVE-NG',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontWeight: FontWeight.w800,
            fontSize: 14,
            letterSpacing: 3.4,
            color: _bgGlow.withValues(alpha: cOp),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final logo = aliveLogo;
      const logoSize = 20.0;
      const logoGap = 8.0;
      final totalWidth = logo != null ? (logoSize + logoGap + tp.width) : tp.width;
      final startX = (360 - totalWidth + 3.4) / 2;
      final textTop = WjGeometry.captionBaseline - tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      if (logo != null) {
        final src = Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble());
        final dst = Rect.fromLTWH(startX, textTop + (tp.height - logoSize) / 2, logoSize, logoSize);
        canvas.drawImageRect(
          logo,
          src,
          dst,
          Paint()
            ..filterQuality = FilterQuality.high
            ..color = Color.fromRGBO(255, 255, 255, cOp),
        );
        tp.paint(canvas, Offset(startX + logoSize + logoGap, textTop));
      } else {
        tp.paint(canvas, Offset(startX, textTop));
      }
    }
  }

  @override
  bool shouldRepaint(covariant WjSplashPainter old) =>
      old.t != t || old.fade != fade || old.aliveLogo != aliveLogo;
}
