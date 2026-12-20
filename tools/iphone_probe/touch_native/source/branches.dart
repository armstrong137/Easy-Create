import 'dart:ui' as ui;
import 'dart:math' as math;
import 'package:flutter/material.dart';

class BranchSlot {
  BranchSlot(
    this.asset,
    this.bounds,
    this.root,
    this.bottom,
    this.text,
    this.left,
  );
  // 透明枝图按原有 branches/layout.json 的裁区放回母稿。
  final String asset;
  final Rect bounds;
  final Offset root, bottom, text;
  final bool left;
  // 从母稿实际木心取样，避免窄金纹沿展开遮罩的宽轴穿过底纸。
  late final ui.PathMetric axis = _vein().computeMetrics().first;
  Path _vein() {
    final p = Path()..moveTo(root.dx, root.dy);
    if (left && text.dy < 1000) {
      return p
        ..cubicTo(335, 969, 315, 945, 269, 942)
        ..cubicTo(232, 943, 209, 967, 176, 961);
    }
    if (left) {
      return p
        ..cubicTo(339, 1215, 313, 1192, 279, 1197)
        ..cubicTo(241, 1200, 210, 1236, 175, 1231);
    }
    if (text.dy < 800) {
      return p
        ..cubicTo(544, 790, 537, 747, 578, 734)
        ..cubicTo(636, 719, 661, 766, 704, 770);
    }
    if (text.dy < 950) {
      return p
        ..cubicTo(500, 892, 530, 878, 554, 889)
        ..cubicTo(605, 920, 610, 884, 637, 890)
        ..cubicTo(656, 892, 663, 932, 703, 931);
    }
    if (text.dy < 1150) {
      return p
        ..cubicTo(480, 1110, 500, 1122, 526, 1094)
        ..cubicTo(582, 1030, 589, 1087, 624, 1072)
        ..cubicTo(670, 1055, 652, 1115, 703, 1116);
    }
    return p
      ..cubicTo(498, 1203, 533, 1199, 560, 1220)
      ..cubicTo(602, 1259, 616, 1232, 639, 1237)
      ..cubicTo(666, 1241, 658, 1283, 704, 1283);
  }

  // 每个固定枝位只测量一次木轴和两侧边框。
  late final rims = {
    for (final side in [-1, 1]) side: _rim(side),
  };
  ui.PathMetric _rim(int side) {
    final x = paper.center.dx + side * (paper.width / 2 + 6);
    final start = bottom;
    final rim = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(x, start.dy + 2, x, paper.bottom - 11)
      ..cubicTo(
        x + side * 3,
        paper.center.dy + 12,
        x - side * 2,
        paper.center.dy - 17,
        x,
        paper.top + 12,
      )
      ..quadraticBezierTo(x, paper.top - 7, paper.center.dx, paper.top - 5);
    return rim.computeMetrics().first;
  }

  Rect get paper => Rect.fromCenter(
    center: text,
    width: left ? 104 : 80,
    height: left ? 167 : 118,
  );
  Rect get crown => Rect.fromLTRB(
    left ? 48 : 600,
    text.dy - (left ? 153 : 101),
    left ? 302 : 795,
    text.dy + (left ? 110 : 75),
  );
  late final Path foliage = _foliage();
  Path _foliage() {
    if (left) {
      return Path()
        ..addRRect(RRect.fromRectAndRadius(crown, const Radius.circular(19)));
    }
    final p = Path()
      ..addPolygon(const [
        Offset(-98, 6),
        Offset(-82, -26),
        Offset(-53, -17),
        Offset(-55, -57),
        Offset(-29, -74),
        Offset(7, -75),
        Offset(16, -100),
        Offset(84, -101),
        Offset(87, -77),
        Offset(49, -57),
        Offset(52, 15),
        Offset(81, 11),
        Offset(91, 38),
        Offset(49, 61),
        Offset(23, 73),
        Offset(-18, 74),
        Offset(-52, 62),
        Offset(-101, 41),
      ], true);
    return p.shift(text);
  }
}

final slots = [
  BranchSlot(
    'branches/chapter-upper',
    Rect.fromLTWH(32, 695, 370, 339),
    Offset(364, 985),
    Offset(176, 955),
    Offset(175, 862),
    true,
  ),
  BranchSlot(
    'branches/chapter-lower',
    Rect.fromLTWH(32, 990, 370, 302),
    Offset(372, 1241),
    Offset(175, 1227),
    Offset(175, 1135),
    true,
  ),
  BranchSlot(
    'branches/upper-first',
    Rect.fromLTWH(441, 596, 363, 266),
    Offset(477, 821),
    Offset(704, 770),
    Offset(702, 701),
    false,
  ),
  BranchSlot(
    'branches/upper-second',
    Rect.fromLTWH(424, 774, 383, 189),
    Offset(468, 925),
    Offset(703, 931),
    Offset(704, 865),
    false,
  ),
  BranchSlot(
    'branches/lower-first',
    Rect.fromLTWH(407, 951, 399, 228),
    Offset(446, 1148),
    Offset(703, 1116),
    Offset(702, 1049),
    false,
  ),
  BranchSlot(
    'branches/lower-second',
    Rect.fromLTWH(428, 1122, 377, 194),
    Offset(469, 1245),
    Offset(704, 1283),
    Offset(703, 1213),
    false,
  ),
];

class GrowingBranch extends CustomPainter {
  GrowingBranch(this.image, this.slot, this.progress, this.selected)
    : super(repaint: progress);
  final ui.Image image;
  final BranchSlot slot;
  final Animation<double> progress;
  final bool selected;
  @override
  void paint(Canvas c, Size size) {
    final t = progress.value;
    if (t <= 0) return;
    final bounds = slot.bounds;
    c.save();
    c.translate(-bounds.left, -bounds.top);
    c.clipRect(bounds, doAntiAlias: false);
    final length = Curves.easeInOut.transform((t / .51).clamp(0, 1));
    // 只在生长时合成动态遮罩。定型后直接画已裁好的透明枝，翻页和进退无需再模糊。
    final ink = Paint()..filterQuality = FilterQuality.low;
    if (t < 1) {
      c.saveLayer(bounds, Paint());
      _birthMask(c, t);
      if (t > .86) {
        c.drawRect(
          bounds,
          Paint()..color = Colors.white.withValues(alpha: (t - .86) / .14),
        );
      }
      ink.blendMode = BlendMode.srcIn;
    }
    c.drawImage(image, bounds.topLeft, ink);
    if (t < 1) c.restore();
    if (t < .50) {
      final advance = Curves.easeInOut.transform((t / .46).clamp(0, 1));
      final axis = slot.axis;
      final tip = axis.getTangentForOffset(axis.length * advance)!;
      final curl = math.sin(advance * math.pi);
      final bud = Path()
        ..moveTo(-5, 0)
        ..quadraticBezierTo(1, -5, 11, -5 * curl - 1)
        ..quadraticBezierTo(4, 3, -5, 0);
      c.save();
      c.translate(tip.position.dx, tip.position.dy);
      c.rotate(tip.angle);
      final scale = (t / .07).clamp(0, 1) * ((.50 - t) / .08).clamp(0, 1);
      c.scale(scale.toDouble(), scale.toDouble());
      c.drawPath(bud, Paint()..color = const Color(0xff95772f));
      c.restore();
    }
    if (selected) {
      final gold = Paint()
        ..color = const Color(0xffffcf65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      final vein = slot.axis;
      c.drawPath(vein.extractPath(0, vein.length * length), gold);
      if (t > .93) {
        final r = slot.paper;
        final p = Path()
          ..moveTo(r.center.dx, r.top)
          ..cubicTo(
            r.left + 6,
            r.top + 1,
            r.left,
            r.top + 13,
            r.left,
            r.top + 26,
          )
          ..quadraticBezierTo(r.left + 1, r.center.dy, r.left, r.bottom - 23)
          ..quadraticBezierTo(r.left + 4, r.bottom - 1, r.center.dx, r.bottom)
          ..quadraticBezierTo(r.right - 3, r.bottom - 1, r.right, r.bottom - 22)
          ..lineTo(r.right, r.top + 24)
          ..quadraticBezierTo(r.right - 1, r.top + 3, r.center.dx, r.top)
          ..close();
        gold.color = const Color(
          0xffffb536,
        ).withValues(alpha: ((t - .93) / .07).clamp(0, 1));
        c.drawPath(p, gold..strokeWidth = 5);
      }
    }
    c.restore();
  }

  // 托枝和藤条沿木轴长出，已走过的部分逐渐变厚，尖梢保持收窄。
  void _ribbon(Canvas c, ui.PathMetric metric, double advance, double radius) {
    if (advance <= 0) return;
    final left = <Offset>[], right = <Offset>[];
    final steps = (metric.length * advance / 4).ceil().clamp(1, 150);
    for (var i = 0; i <= steps; i++) {
      final u = advance * i / steps;
      final tangent = metric.getTangentForOffset(metric.length * u)!;
      final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
      final thick = radius * ((advance - u) * 6 + .06).clamp(0, 1);
      left.add(tangent.position + normal * thick);
      right.add(tangent.position - normal * thick);
    }
    c.drawPath(
      Path()..addPolygon([...left, ...right.reversed], true),
      Paint()
        ..color = Colors.white
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
  }

  void _birthMask(Canvas c, double t) {
    double phase(double a, double b) =>
        Curves.easeInOut.transform(((t - a) / (b - a)).clamp(0, 1));
    _ribbon(c, slot.axis, phase(0, .46), 23);
    final paper = slot.paper;
    for (final side in [-1, 1]) {
      final rim = slot.rims[side]!;
      _ribbon(c, rim, phase(side < 0 ? 0.39 : .47, side < 0 ? 0.73 : .79), 12);
    }
    final unfold = phase(.65, .90);
    if (unfold > 0) {
      final r = Rect.fromCenter(
        center: Offset(
          paper.center.dx,
          paper.bottom - paper.height * unfold / 2,
        ),
        width: (paper.width + 8) * math.sqrt(unfold),
        height: (paper.height + 6) * unfold,
      );
      c.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(12)),
        Paint()
          ..color = Colors.white
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
    // 两侧叶梢依次成形，最后恢复母稿的全部细枝与叶缘。
    for (final side in [-1, 1]) {
      final leaf = phase(side < 0 ? 0.70 : .77, side < 0 ? 0.94 : 1);
      if (leaf == 0) continue;
      c.save();
      c.clipRect(
        Rect.fromLTRB(
          side < 0
              ? ui.lerpDouble(slot.paper.left, slot.crown.left, leaf)!
              : slot.text.dx,
          ui.lerpDouble(slot.paper.top, slot.crown.top, leaf)!,
          side < 0
              ? slot.text.dx
              : ui.lerpDouble(slot.paper.right, slot.crown.right, leaf)!,
          slot.crown.bottom,
        ),
      );
      c.drawPath(
        slot.foliage,
        Paint()
          ..color = Colors.white.withValues(alpha: leaf)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      c.restore();
    }
  }

  @override
  bool shouldRepaint(GrowingBranch old) =>
      image != old.image ||
      slot != old.slot ||
      progress != old.progress ||
      selected != old.selected;
}
