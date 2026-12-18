import 'dart:math' as math;
import 'dart:ui';
import 'fidelity_growth.dart';

// 中龄原稿坐标。低枝在母干背后先伸展，再逐步增厚，外梢和侧梢的叶面展开时间不同。
LowRightBough? lowRightBough(double age, Offset port) {
  if (!age.isFinite || age < 0 || age > .7) throw RangeError.value(age);
  if (age <= .42) return null;
  final t = (age - .42) / .28;
  const scale = .245;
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
              (x - 141) * scale * extent,
              (center - 787) * scale * extent +
                  (y - center) * scale * girth +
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

// 叶团跟随各自枝轴舒展，根盘和地线保持原位。
MiddleTrunk middleTrunk(double age) {
  if (!age.isFinite || age < .42 || age > .7) throw RangeError.value(age);
  const xs = [0, 320, 400, 560, 640, 1088],
      ys = [0, 405, 700, 840, 990, 1080, 1445];
  final uv = <Offset>[], positions = <Offset>[], indices = <int>[];
  final t = (age - .42) / .28;
  for (final y in ys) {
    for (final x in xs) {
      final i = uv.length;
      final delta = switch ((x, y)) {
        // 上冠向上抽高，左次冠与右肩各自展开。
        (0, 0) || (320, 0) => const Offset(-56, -32),
        (400, 0) => const Offset(-29, -32),
        (560, 0) => const Offset(4, -32),
        (_, 0) => const Offset(38, -32),
        (0, 405) || (320, 405) => const Offset(-52, -28),
        (400, 405) => const Offset(-23, -28),
        (560, 405) => const Offset(9, -28),
        (640, 405) => const Offset(35, -28),
        (1088, 405) => const Offset(67, -28),
        (0, 700) || (320, 700) => const Offset(-49, -24),
        (400, 700) => const Offset(-18, -27),
        (560, 700) => const Offset(17, -36),
        (640, 700) => const Offset(31, -33),
        (1088, 700) => const Offset(57, -45),
        (0, 840) || (320, 840) => const Offset(-40, -16),
        (400, 840) => const Offset(-7, -32),
        (560, 840) => const Offset(38, -32),
        (400, 990) => const Offset(6, -16),
        (560, 990) => const Offset(19, -16),
        _ => Offset.zero,
      };
      uv.add(Offset(x.toDouble(), y.toDouble()));
      positions.add(uv.last + delta * t);
      if (x != xs.last && y != ys.last) {
        final next = i + xs.length;
        indices.addAll([i, i + 1, next + 1, i, next + 1, next]);
      }
    }
  }
  return MiddleTrunk._(age, uv, positions, indices);
}

class MiddleTrunk {
  MiddleTrunk._(this.age, this.uv, this.positions, this.indices);
  final double age;
  final List<Offset> uv, positions;
  final List<int> indices;

  // 低枝母体三角由 (400,840)、(560,990)、(400,990) 构成。
  static const portTriangle = 35;
  Offset _vertex(List<Offset> points, int corner) =>
      points[indices[portTriangle * 3 + corner]];
  Offset get port =>
      _vertex(positions, 0) * .4 +
      _vertex(positions, 1) * .5 +
      _vertex(positions, 2) * .1;
  LowRightBough? get branch => lowRightBough(age, port);

  static double _cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;
  Offset project(Offset point) {
    // 投影位于树皮背后的早生组织。当前网格的每个单元按左上至右下拆成两片。
    for (var i = 0; i < indices.length; i += 3) {
      final a = indices[i], b = indices[i + 1], c = indices[i + 2];
      final ab = uv[b] - uv[a], ac = uv[c] - uv[a], ap = point - uv[a];
      final area = _cross(ab, ac);
      final u = _cross(ap, ac) / area, v = _cross(ab, ap) / area;
      if (u >= 0 && v >= 0 && u + v <= 1) {
        return positions[a] * (1 - u - v) + positions[b] * u + positions[c] * v;
      }
    }
    throw RangeError('早生组织超出中龄画布');
  }

  Offset sourceAtPort(Offset p) {
    final a = _vertex(positions, 0);
    final b = _vertex(positions, 1) - a, c = _vertex(positions, 2) - a;
    final u = _cross(p - a, c) / _cross(b, c),
        v = _cross(b, p - a) / _cross(b, c);
    if (u < 0 || v < 0 || u + v > 1) throw ArgumentError.value(p);
    return _vertex(uv, 0) * (1 - u - v) +
        _vertex(uv, 1) * u +
        _vertex(uv, 2) * v;
  }

  double minimumAreaTo(MiddleTrunk end) {
    var result = double.infinity;
    for (var i = 0; i < indices.length; i += 3) {
      double area(double t) {
        Offset at(int j) {
          final k = indices[i + j];
          return Offset.lerp(positions[k], end.positions[k], t)!;
        }

        return _cross(at(1) - at(0), at(2) - at(0)) / 2;
      }

      result = math.min(result, minQuadratic(area(0), area(.5), area(1)));
    }
    return result;
  }

  void draw(Canvas canvas, Image texture) =>
      drawGrowthMesh(canvas, texture, positions, uv, indices);
}
