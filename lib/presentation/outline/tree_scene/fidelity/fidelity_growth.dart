import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWasm, kIsWeb;
import 'fidelity_live_crown.dart';

// 仅覆盖幼苗到首次伸展。所有坐标均在幼苗源稿内，不复用成熟树轮廓。
const seedlingAges = [0.0, .04, .09, .14, .18];
const _rows = [0, 300, 500, 650, 750, 850, 960, 1100, 1200, 1320, 1448];
const _cols = [0, 300, 420, 490, 530, 575, 630, 760, 1086];
const _rise = [0.0, 21.0, 58.0, 105.0, 140.0];
const _bend = [0.0, -3.0, -4.0, 4.0, 12.0];
const _left = [0.0, .03, .075, .09, .1];
const _right = [0.0, .01, .03, .08, .13];
const _girth = [0.0, .01, .04, .1, .17];

Offset _key(int k, int x, int y) {
  final aboveRoot = ((1200 - y) / 450).clamp(0.0, 1.0);
  final crown = ((850 - y) / 200).clamp(0.0, 1.0);
  // 低位只沿幼干截面加粗，进入冠层后左右分枝各自展开。
  final axis = y >= 1100
      ? 520
      : y >= 850
      ? 470
      : 530;
  final dx = (x - axis).toDouble();
  final side = dx < 0 ? _left[k] : _right[k];
  final spread =
      dx * side * crown +
      dx.clamp(-55.0, 55.0) * _girth[k] * (1 - crown) * aboveRoot;
  final curve = _bend[k] * aboveRoot * (y >= 850 ? -1 : 1);
  final extension =
      _rise[k] * aboveRoot * (1 + .12 * ((650 - y) / 650).clamp(0.0, 1.0));
  return Offset(x + curve + spread, y - extension);
}

SeedlingPose seedlingPose(double age) {
  if (!age.isFinite || age < 0 || age > .18) throw RangeError.value(age);
  final end = seedlingAges.indexWhere((a) => a >= age, 1);
  final start = end - 1;
  final t =
      (age - seedlingAges[start]) / (seedlingAges[end] - seedlingAges[start]);
  final uv = <Offset>[], positions = <Offset>[], indices = <int>[];
  final n = _cols.length;
  for (final y in _rows) {
    for (final x in _cols) {
      final i = uv.length;
      uv.add(Offset(x.toDouble(), y.toDouble()));
      positions.add(
        y >= 1200
            ? uv.last
            : Offset.lerp(_key(start, x, y), _key(end, x, y), t)!,
      );
      if (x != _cols.last && y != _rows.last) {
        indices.addAll([i, i + 1, i + n + 1, i, i + n + 1, i + n]);
      }
    }
  }
  return SeedlingPose(uv, positions, indices);
}

class GrowthMesh {
  final List<Offset> uv, positions;
  final List<int> indices;
  GrowthMesh(this.uv, this.positions, this.indices);
  void draw(Canvas canvas, Image texture, {LiveCrown? crown}) =>
      drawGrowthMesh(canvas, texture, positions, uv, indices, crown: crown);
}

class SeedlingPose extends GrowthMesh {
  SeedlingPose(super.uv, super.positions, super.indices);

  Offset get fork => project(const Offset(524, 740));

  // 沿与绘制索引相同的左上至右下对角线选三角，重心权重取自原始 UV。
  Offset project(Offset point) => _binding(
    point,
  ).entries.fold(Offset.zero, (sum, e) => sum + positions[e.key] * e.value);
  Map<int, double> _binding(Offset point) {
    final column = _cols.indexWhere((v) => v >= point.dx, 1);
    final row = _rows.indexWhere((v) => v >= point.dy, 1);
    if (column < 0 || row < 0 || point.dx < 0 || point.dy < 0) {
      throw ArgumentError.value(point);
    }
    final x =
        (point.dx - _cols[column - 1]) / (_cols[column] - _cols[column - 1]);
    final y = (point.dy - _rows[row - 1]) / (_rows[row] - _rows[row - 1]);
    final i = (row - 1) * _cols.length + column - 1;
    final other = x > y ? i + 1 : i + _cols.length;
    return {
      i: 1 - math.max(x, y),
      other: (x - y).abs(),
      i + _cols.length + 1: math.min(x, y),
    };
  }
}

void drawGrowthMesh(
  Canvas canvas,
  Image texture,
  List<Offset> positions,
  List<Offset> uv,
  List<int> indices, {
  LiveCrown? crown,
  List<Color>? colors,
}) {
  final mesh = Vertices(
    VertexMode.triangles,
    positions,
    textureCoordinates: uv,
    colors: colors,
    indices: indices,
  );
  final shader = ImageShader(
    // CanvasKit 释放着色器时会释放传入的句柄，下一帧仍需使用原图。
    kIsWeb && !kIsWasm ? texture.clone() : texture,
    TileMode.clamp,
    TileMode.clamp,
    Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
    filterQuality: FilterQuality.high,
  );
  void paint(FragmentShader? local) => canvas.drawVertices(
    mesh,
    colors == null ? BlendMode.srcOver : BlendMode.modulate,
    Paint()..shader = local ?? shader,
  );
  try {
    if (crown == null) {
      paint(null);
    } else {
      crown.draw(canvas, paint, areas: crown.project(uv, positions, indices));
    }
  } finally {
    mesh.dispose();
    shader.dispose();
  }
}

// 用区间两端和中点求二次函数，检查其内部极小值。
double minQuadratic(double from, double mid, double to) {
  final a = 2 * (from + to - 2 * mid);
  final b = to - from - a;
  final edge = math.min(from, to);
  if (a <= 0 || b >= 0 || -b >= 2 * a) return edge;
  return math.min(edge, from - b * b / (4 * a));
}

double minArea(GrowthMesh from, GrowthMesh to) {
  var result = double.infinity;
  for (var i = 0; i < from.indices.length; i += 3) {
    double area(double t) {
      Offset at(int j) {
        final n = from.indices[i + j];
        return Offset.lerp(from.positions[n], to.positions[n], t)!;
      }

      final a = at(1) - at(0), b = at(2) - at(0);
      return (a.dx * b.dy - a.dy * b.dx) / 2;
    }

    result = math.min(result, minQuadratic(area(0), area(.5), area(1)));
  }
  return result;
}

// 竖屏全景以成熟画布为世界坐标。中龄由实际地线平移后提供接点。
class SeedlingBridge {
  late final SeedlingPose _start;
  late final List<Offset> _end;
  SeedlingBridge(List<Offset> source, List<Offset> target) {
    final seed = seedlingPose(.18);
    _start = SeedlingPose(seed.uv, [
      for (final p in seed.positions)
        const Offset(544, 1325) +
            (p - const Offset(523.5, 1316)) * (810 / 1222 * 1088 / 1254),
    ], seed.indices);
    // 逐截面设置树心、冠幅及纵向伸展，左外枝下弯，根盘保持地线。
    const heights = [0, 370, 575, 693, 811, 890, 975, 1085, 1166, 1290, 1415];
    const axis = [540, 530, 514, 490, 472, 465, 474, 511, 527, 533, 533];
    const width = [.92, .94, .92, .78, .68, .78, .87, .9, .95, .89, .89];
    // 右肩上扬，末段向外延伸；固定肩点，位移在相邻截面收束。
    Offset rightBranch(int row, int x) {
      if (x <= 575 || row == 0 || row >= 5) return Offset.zero;
      final delta = x == 630 ? const Offset(29, -58) : const Offset(135, -91);
      return delta * const [0.0, .4, 1.0, 1.0, .55][row];
    }

    _end = [
      for (var row = 0; row < _rows.length; row++)
        for (final x in _cols)
          rightBranch(row, x) +
              Offset(
                axis[row] + (x - 530) * width[row],
                heights[row] +
                    (row == 2 || row == 3 ? 90.0 : 0.0) *
                        ((490 - x) / 190).clamp(0, 1),
              ),
    ];
    final rest = SeedlingPose(seed.uv, _end, seed.indices);
    // 将剩余位移按同一三角的重心权重作最小平方修正。
    for (var k = 0; k < source.length; k++) {
      final weights = seed._binding(source[k]);
      final squared = weights.values.fold(0.0, (sum, w) => sum + w * w);
      final correction = (target[k] - rest.project(source[k])) / squared;
      for (final e in weights.entries) {
        _end[e.key] += correction * e.value;
      }
    }
  }
  SeedlingPose at(double age) {
    if (!age.isFinite || age < .18 || age > .42) throw RangeError.value(age);
    return SeedlingPose(_start.uv, [
      for (var i = 0; i < _end.length; i++)
        Offset.lerp(_start.positions[i], _end[i], (age - .18) / .24)!,
    ], _start.indices);
  }
}
