import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

// 在原图坐标内，从根颈沿树干向上铺开，再向两侧展开树冠。
class Maturing extends CustomPainter {
  Maturing(this.tree, this.soil, this.age) : super(repaint: age);
  final ui.Image tree, soil;
  final Animation<double> age;

  @override
  void paint(Canvas canvas, Size size) {
    final t = age.value;
    if (t <= 0) return;
    if (t >= 1) {
      canvas.drawImage(tree, Offset.zero, Paint());
      return;
    }
    // 嫩叶在木心增粗时退去，避免遮罩边缘留下悬空叶尖。
    canvas.drawImage(
      soil,
      Offset.zero,
      Paint()
        ..color = Colors.white.withValues(
          alpha: const Interval(.12, .48, curve: Curves.easeInOut).transform(t),
        ),
    );
    final mask = Path();
    void spread(
      double x,
      double y,
      double rx,
      double ry,
      double start,
      double end,
    ) {
      final u = Curves.easeInOutSine.transform(
        ((t - start) / (end - start)).clamp(0, 1),
      );
      if (u > 0) {
        mask.addOval(
          Rect.fromCenter(
            center: Offset(x, y),
            width: rx * 2 * u,
            height: ry * 2 * u,
          ),
        );
      }
    }

    spread(443, 1370, 505, 230, 0, .62);
    spread(427, 1280, 151, 414, 0, .39);
    spread(433, 998, 157, 497, .22, .61);
    spread(415, 630, 205, 368, .40, .78);
    spread(321, 597, 308, 179, .54, .88);
    spread(527, 562, 366, 202, .57, .94);
    spread(370, 443, 408, 173, .62, .96);
    spread(434, 350, 286, 249, .68, 1);
    final bounds = Offset.zero & size;
    canvas.saveLayer(bounds, Paint());
    canvas.drawPath(
      mask,
      Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawImage(tree, Offset.zero, Paint()..blendMode = BlendMode.srcIn);
    canvas.restore();
  }

  @override
  bool shouldRepaint(Maturing old) =>
      tree != old.tree || soil != old.soil || age != old.age;
}

// 原画的木心、叶柄和轮廓控制点均使用 887 × 1774 原坐标。
class Sprouting extends CustomPainter {
  Sprouting(this.image, this.progress, this.soil) : super(repaint: progress);
  final ui.Image image, soil;
  final Animation<double> progress;
  static final trunk = Path()
    ..moveTo(451, 1300)
    ..cubicTo(446, 1278, 412, 1246, 407, 1212)
    ..cubicTo(395, 1150, 437, 1114, 448, 1060)
    ..cubicTo(466, 1015, 470, 954, 445, 918)
    ..cubicTo(421, 876, 390, 843, 391, 796)
    ..cubicTo(388, 744, 409, 704, 424, 675)
    ..cubicTo(440, 642, 442, 613, 450, 561);

  static final _stem = trunk.computeMetrics().first;

  // 每片叶的实际叶柄、叶尖及成熟叶幅。先展叶长，再展叶幅。
  static const leaves = [
    [408, 1162, 542, 1114, 34],
    [430, 1106, 295, 1080, 36],
    [457, 1040, 574, 1009, 42],
    [462, 1014, 286, 950, 53],
    [448, 938, 555, 870, 45],
    [426, 899, 267, 802, 55],
    [392, 839, 502, 768, 42],
    [391, 795, 268, 768, 46],
    [406, 731, 515, 695, 40],
    [422, 691, 317, 666, 35],
    [441, 628, 482, 581, 23],
    [441, 622, 369, 588, 24],
    [446, 588, 466, 513, 23],
  ];

  void drawBud(Canvas c, Offset at, double scale) {
    if (scale <= 0) return;
    c.save();
    c.translate(at.dx, at.dy);
    c.scale(scale, scale);
    for (final sign in [-1, 1]) {
      c.save();
      c.scale(sign.toDouble(), 1);
      final p = Path()
        ..moveTo(0, 1)
        ..quadraticBezierTo(5, -24, 27, -28)
        ..quadraticBezierTo(21, -6, 0, 1);
      c.drawPath(
        p,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 0),
            const Offset(22, -27),
            const [Color(0xff737423), Color(0xffc6b844)],
          ),
      );
      c.drawLine(
        Offset.zero,
        const Offset(21, -22),
        Paint()
          ..color = const Color(0xffd5bd57)
          ..strokeWidth = 1,
      );
      c.restore();
    }
    c.restore();
  }

  @override
  void paint(Canvas c, Size size) {
    final t = ((progress.value - .20) / .80).clamp(0.0, 1.0);
    final paint = Paint();
    c.drawImage(t >= 1 ? image : soil, Offset.zero, paint);
    if (t >= 1) return;
    if (t > 0) {
      c.save();
      c.clipRect(const Rect.fromLTRB(280, 1294, 598, 1430));
      c.drawImage(
        image,
        Offset.zero,
        Paint()
          ..color = Colors.white.withValues(
            alpha: Curves.easeInOut.transform((t / .28).clamp(0.0, 1.0)),
          ),
      );
      c.restore();
    }
    if (t == 0) return;
    final m = _stem;
    // 主茎中段匀速，最后一对叶片跟随顶芽展开，末尾只做短促收势。
    final advance = const Cubic(.28, .08, .72, .94).transform(t);
    final left = <Offset>[], right = <Offset>[];
    final steps = (advance * 70).ceil();
    for (var i = 0; i <= steps; i++) {
      final u = math.min(advance, i / 70);
      final v = m.getTangentForOffset(m.length * u)!;
      final n = Offset(-v.vector.dy, v.vector.dx);
      final width = (22 * (1 - u) + 7) * ((advance - u) * 16 + .08).clamp(0, 1);
      left.add(v.position + n * width);
      right.add(v.position - n * width);
    }
    final reveal = Path()..fillType = PathFillType.nonZero;
    if (advance > 0) reveal.addPolygon([...right, ...left.reversed], true);
    final tip = m.getTangentForOffset(m.length * advance)!.position;

    for (final (i, p) in leaves.indexed) {
      final a = Offset(p[0].toDouble(), p[1].toDouble());
      final delta = Offset(p[2].toDouble(), p[3].toDouble()) - a;
      final reached = ((a.dy - tip.dy) / math.min(66.0, a.dy - 561)).clamp(
        0.0,
        1.0,
      );
      final unfold = Curves.easeOut.transform(
        ((t - .17 - i * .044) / .24).clamp(0, 1),
      );
      final u = math.min(reached, unfold);
      if (u <= 0) continue;
      final end = delta.distance * u, width = p[4] * u;
      final leaf = Path()
        ..moveTo(-7, 0)
        ..cubicTo(end * .28, -width, end * .70, -width, end + 5, 0)
        ..cubicTo(end * .72, width, end * .24, width, -7, 0);
      final matrix = Matrix4.identity()..rotateZ(delta.direction);
      reveal.addPath(leaf, a, matrix4: matrix.storage);
    }
    c.save();
    c.clipPath(reveal);
    c.drawImage(image, Offset.zero, paint);
    c.restore();
    drawBud(
      c,
      tip,
      (t / .10).clamp(0.0, 1.0) * (1 - (t / .53).clamp(0.0, 1.0)),
    );
    // 叶缘最细的锯齿与根颈纹理在枝叶就位后归还原画。
    if (t > .94) {
      c.drawImage(
        image,
        Offset.zero,
        Paint()
          ..color = Colors.white.withValues(
            alpha: Curves.easeInOut.transform(((t - .94) / .06).clamp(0, 1)),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(Sprouting old) =>
      old.image != image || old.soil != soil || old.progress != progress;
}
