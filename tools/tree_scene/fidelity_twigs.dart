import 'dart:ui';
import 'fidelity_canopy.dart';
import 'fidelity_growth.dart';

/// 仅提交可见席位的延展细枝，第一层使用成熟原稿内已有木轴。
class FidelityTwigs {
  FidelityTwigs(this.tree, this.page);
  final FidelityCanopy tree;
  final Image page;

  Iterable<int> chain(int index) sync* {
    while (index >= 15) {
      yield index;
      index = tree.branch(index).parent!;
    }
  }

  // 同一成熟母稿的四片木质带，按枝轴原方向采样，禁止反射纹理。
  GrowthMesh? mesh(int index, double progress) {
    if (progress == 0 || index < 15) return null;
    final b = tree.branch(index);
    final (start, end) = tree.strips[b.domain]!;
    final source = end - start;
    final across = Offset(-source.dy, source.dx) / source.distance;
    final uv = <Offset>[], xy = <Offset>[], indices = <int>[];
    for (var k = 0; k <= 10; k++) {
      final s = k / 10;
      final tangent = b.metric.getTangentForOffset(
        b.metric.length * progress * s,
      )!;
      final normal = Offset(-tangent.vector.dy, tangent.vector.dx);
      final taper = 1 - .65 * s * s;
      final width = b.radius * taper * progress;
      for (final sign in [-1, 1]) {
        xy.add(tangent.position + normal * (sign * width));
        uv.add(start + source * s + across * (sign * 5 * taper));
      }
      final j = k * 2;
      if (k > 0) indices.addAll([j - 2, j, j + 1, j - 2, j + 1, j - 1]);
    }
    return GrowthMesh(uv, xy, indices);
  }

  void drawBranch(Canvas canvas, GrowthMesh surface) {
    // 网格边缘没有抗锯齿。向外多铺一个设备像素，用实际轮廓裁出覆盖率。
    final xy = surface.positions;
    // 极短末梢的八成挂点距端面不足一个像素，按末端截面半径收圆。
    final tip = xy.last - xy[xy.length - 2];
    final outline = Path()..moveTo(xy.first.dx, xy.first.dy);
    for (var i = 2; i < xy.length; i += 2) {
      outline.lineTo(xy[i].dx, xy[i].dy);
    }
    outline.arcToPoint(xy.last, radius: Radius.circular(tip.distance / 2));
    for (var i = xy.length - 3; i >= 1; i -= 2) {
      outline.lineTo(xy[i].dx, xy[i].dy);
    }
    outline.close();
    final matrix = canvas.getTransform();
    final pixel = 1 / Offset(matrix[0], matrix[1]).distance;
    final extended = <Offset>[];
    for (var i = 0; i < xy.length; i += 2) {
      final span = xy[i + 1] - xy[i];
      final pad = span * (pixel / span.distance);
      final offset = i == xy.length - 2
          ? Offset(tip.dy, -tip.dx) * .5
          : Offset.zero;
      extended.addAll([xy[i] - pad + offset, xy[i + 1] + pad + offset]);
    }
    canvas.save();
    canvas.clipPath(outline);
    drawGrowthMesh(canvas, page, extended, surface.uv, surface.indices);
    canvas.restore();
  }

  Map<int, Offset> draw(
    Canvas canvas,
    Iterable<int> visible, {
    required double extent,
  }) {
    final active = {
      for (final i in visible)
        if (i < extent) ...chain(i),
    };
    final ports = <int, Offset>{};
    for (final i in active) {
      final progress = (extent - i).clamp(0.0, 1.0);
      drawBranch(canvas, mesh(i, progress)!);
      ports[i] = tree.branch(i).portAt(progress);
    }
    return ports;
  }
}
