import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 一幅横向延展的远山。只在尺寸或日夜配色改变时重绘，触控穿透到正文。
class PaperHorizon extends StatelessWidget {
  const PaperHorizon({super.key, this.night = false});
  final bool night;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _Ridges(night),
        size: const Size(double.infinity, 145),
      ),
    ),
  );
}

class _Ridges extends CustomPainter {
  const _Ridges(this.night);
  final bool night;
  @override
  void paint(Canvas c, Size size) {
    final w = size.width;
    final h = size.height;
    final gold = night ? const Color(0xffefd39a) : const Color(0xffc49a55);
    final ink = night ? const Color(0xff91cbb6) : const Color(0xff346558);
    final random = math.Random(26);
    final pen = Paint();
    final moon = Offset(w * .72, h * .34);
    c.drawCircle(
      moon,
      17,
      pen..color = gold.withValues(alpha: night ? .32 : .21),
    );
    c.drawCircle(
      moon,
      22,
      pen
        ..color = gold.withValues(alpha: .32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65,
    );
    for (final (a, b, r) in [
      (.38, .34, 5.0),
      (.42, .29, 3.0),
      (.45, .32, 3.5),
    ]) {
      final x = w * a, y = h * b;
      c.drawPath(
        Path()
          ..moveTo(x - r, y - r * .3)
          ..quadraticBezierTo(x - 1, y - r * .2, x, y + 1)
          ..quadraticBezierTo(x + r * .45, y - r * .5, x + r, y - r * .6),
        pen
          ..color = ink.withValues(alpha: .42)
          ..strokeWidth = .9,
      );
    }
    pen.style = PaintingStyle.fill;
    for (var layer = 0; layer < 4; layer++) {
      final points = <Offset>[];
      final contour = Path()..moveTo(0, h);
      var noise = 0.0;
      for (var x = 0.0; x < w + 2; x += 1.5) {
        final u = x / w;
        noise = noise * .86 + (random.nextDouble() - .5) * 2.8;
        final profile =
            .51 +
            .12 * layer +
            .11 * math.sin(u * 7 + layer * 2.4) +
            .049 * math.sin(u * 19 + layer * .8) +
            .026 * math.sin(u * 39 + layer);
        final y = h * profile + noise;
        points.add(Offset(x, y));
        contour.lineTo(x, y);
      }
      contour
        ..lineTo(w, h)
        ..close();
      final opacity = .09 + .045 * layer;
      pen.shader =
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              ink.withValues(alpha: opacity),
              ink.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromLTRB(0, h * (.4 + .12 * layer), w, h * (.72 + .1 * layer)),
          );
      c.drawPath(contour, pen);
      pen.shader = null;
      if (layer >= 2) {
        for (final p in points) {
          if (random.nextDouble() > .45 || (p.dx - w * .5).abs() < w * .26) {
            continue;
          }
          final tree = 2 + random.nextDouble() * 9;
          c.drawPath(
            Path()
              ..moveTo(p.dx - 1.7, p.dy + 1)
              ..lineTo(p.dx, p.dy - tree)
              ..lineTo(p.dx + 1.9, p.dy + 2)
              ..close(),
            pen..color = ink.withValues(alpha: .09),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Ridges old) => old.night != night;
}
