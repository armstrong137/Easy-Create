import 'dart:math' as math;
import 'dart:ui';
import 'fidelity_growth.dart';

// 中龄原稿坐标。低枝在母干背后先伸展，再逐步增厚，外梢和侧梢的叶面展开时间不同。
LowRightBough? lowRightBough(double age, Offset port) {
  if (!age.isFinite || age < 0 || age > .7) throw RangeError.value(age);
  if (age <= .42) return null;
  final t = (age - .42) / .28;
  final extent = t * (2 - t);
  const xs = [0, 141, 400, 700, 820, 963, 1100, 1250, 1400, 1600, 1774];
  const ys = [0, 200, 400, 550, 675, 787, 887];
  final uv = <Offset>[], vertices = <Offset>[], indices = <int>[];
  for (final y in ys) {
    for (final x in xs) {
      final i = uv.length;
      final local = Offset(x.toDouble(), y.toDouble());
      uv.add(local);
      final u = ((x - 141) / 1450).clamp(0.0, 1.0);
      final center = 787 - (x - 141) * .42;
      final bud = x >= 1250 ? t * t : t;
      final leaf = ((center - y) / 300).clamp(0.0, 1.0);
      final girth = t * (1.52 - .52 * t) * (1 - leaf * .32 * (1 - bud));
      vertices.add(
        port +
            Offset(
              (x - 141) * .205 * extent,
              (center - 787) * .205 * extent +
                  (y - center) * .205 * girth +
                  42 * u * u * t * (1 - t),
            ),
      );
      if (x != xs.last && y != ys.last) {
        final next = i + xs.length;
        indices.addAll([i, i + 1, next + 1, i, next + 1, next]);
      }
    }
  }
  return LowRightBough(uv, vertices, indices);
}

class LowRightBough {
  LowRightBough(this.uv, this.positions, this.indices);
  final List<Offset> uv, positions;
  final List<int> indices;
  Offset get root => positions[uv.indexOf(const Offset(141, 787))];
  double get minimumArea {
    var area = double.infinity;
    for (var i = 0; i < indices.length; i += 3) {
      final origin = positions[indices[i]];
      final a = positions[indices[i + 1]] - origin,
          b = positions[indices[i + 2]] - origin;
      area = math.min(area, (a.dx * b.dy - a.dy * b.dx) / 2);
    }
    return area;
  }

  void draw(Canvas canvas, Image image) =>
      drawGrowthMesh(canvas, image, positions, uv, indices);
}
