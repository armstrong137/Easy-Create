import 'dart:ui';
import 'fidelity_live_crown.dart';
import 'fidelity_growth.dart';
import 'fidelity_bough.dart';

class SaplingGrowth {
  SaplingGrowth(this.bridge, Map<String, dynamic> data)
    : ages = (data['ages'] as List).cast<double>(),
      rootDrop = (data['rootDrop'] as List).cast<int>(),
      coverY = [for (final row in data['cover']) row[0] as int],
      cover = [for (final row in data['cover']) (row as List).cast<num>()],
      rows = [for (final row in data['rows']) (row as List).cast<num>()];
  final SeedlingBridge bridge;
  final List<double> ages;
  final List<int> coverY, rootDrop;
  final List<List<num>> rows, cover;

  // 木体接合后保留内层并跟随母体，避免半透明树皮下的色差在交接瞬间消失。
  late final _inner = at(.42).young;
  late final _innerEnd = _inner.positions
      .map(
        (point) =>
            middleTrunkEnd.project(point.translate(0, 11)).translate(0, -11),
      )
      .toList();
  late final middleTrunkEnd = middleTrunk(.7);
  GrowthMesh get innerEnd => GrowthMesh(_inner.uv, _innerEnd, _inner.indices);
  double get innerMinimumArea =>
      minArea(_inner, GrowthMesh(_inner.uv, _innerEnd, _inner.indices));
  void draw(
    Canvas canvas,
    double age,
    Image seed,
    Image middle,
    Image branch, {
    LiveCrown? crown,
  }) {
    if (age <= .18) {
      final pose = seedlingPose(age);
      canvas.save();
      canvas.translate(544, 1325);
      canvas.scale(810 / 1222 * 1088 / 1254);
      canvas.translate(-523.5, -1316);
      pose.draw(canvas, seed);
      canvas.restore();
    } else if (age <= .42) {
      at(age).draw(canvas, seed, middle, crown: crown);
    } else {
      final trunk = middleTrunk(age);
      canvas.save();
      canvas.translate(0, -11);
      trunk.branch?.draw(canvas, branch);
      final t = (age - .42) / .28;
      drawGrowthMesh(
        canvas,
        seed,
        [
          for (var i = 0; i < _innerEnd.length; i++)
            Offset.lerp(_inner.positions[i], _innerEnd[i], t)!.translate(0, 11),
        ],
        _inner.uv,
        _inner.indices,
      );
      drawGrowthMesh(
        canvas,
        middle,
        trunk.positions,
        trunk.uv,
        trunk.indices,
        crown: crown,
      );
      canvas.restore();
    }
  }

  // 固定局部姿态，运行时只在线性区间内求当前坐标，便于审计每一对姿态之间的最小面积。
  late final keys = ages.map(_pose).toList();

  SaplingFrame at(double age) {
    if (!age.isFinite || age < .18 || age > .42) throw RangeError.value(age);
    // 中段新旧冠同步移动，给交接留出更长时间。映射导数至少 0.65，端点固定。
    final u = (age - .18) / .24;
    age += .24 * 1.4 * u * (1 - u) * (.5 - u);
    final i = ages.indexWhere((k) => k >= age, 1) - 1;
    final t = (age - ages[i]) / (ages[i + 1] - ages[i]);
    final start = keys[i], end = keys[i + 1];
    List<Offset> lerp(List<Offset> a, List<Offset> b) => [
      for (var k = 0; k < a.length; k++) Offset.lerp(a[k], b[k], t)!,
    ];
    return SaplingFrame(
      GrowthMesh(
        start.young.uv,
        lerp(start.young.positions, end.young.positions),
        start.young.indices,
      ),
      start.uv,
      lerp(start.xy, end.xy),
      start.indices,
    );
  }

  SaplingFrame _pose(double age) {
    final young = bridge.at(age);
    final t = (age - .18) / .24;
    final uv = <Offset>[], xy = <Offset>[], indices = <int>[];
    double unfold(double delay) {
      final u = ((t - delay) / (1 - delay)).clamp(0.0, 1.0);
      return u * u * (3 - 2 * u);
    }

    // 分叉和叶团延后舒展。接点两侧各自伸长，中间木质增厚，共享行边。
    for (final row in rows) {
      final [y, x, sx, sy, left, right] = row.map((e) => e.toDouble()).toList();
      final port = young.project(Offset(sx, sy));
      final center = Offset.lerp(port, Offset(x, y - 11), unfold(0))!;
      final half = y > 800 ? 36.0 : 16.0;
      final start = xy.length;
      for (final edge in [0.0, x - half, x, x + half, 1088.0]) {
        final dx = edge - x;
        final core = dx.clamp(-half, half);
        final base = unfold(dx < 0 ? left : right);
        final spread =
            base +
            base *
                (1 - base) *
                (1.82 - base) *
                ((920 - y) / 200).clamp(0.0, 1.0);
        final offset =
            core * t + (dx - core) * (spread + .02 * t * (1 - spread));
        uv.add(Offset(edge, y));
        xy.add(center + Offset(offset, 0));
      }
      if (start > 0) {
        for (var i = start - 5; i < start - 1; i++) {
          indices.addAll([i, i + 1, i + 6, i, i + 6, i + 5]);
        }
      }
    }
    final width = young.uv.indexWhere((p) => p.dy > 0);
    final positions = <Offset>[], seedUV = <Offset>[], triangles = <int>[];
    // 按原三角对角线把每行分段，保留 .18 端点的精确投影。
    void push(Offset p, Offset target, double targetCore) {
      seedUV.add(p);
      final old = young.project(p);
      final flat = young.project(Offset(530, p.dy));
      final aligned = Offset.lerp(
        old,
        Offset(old.dx, flat.dy),
        (t / .40).clamp(0.0, 1.0),
      )!;
      final reach = ((t - .45) / .40).clamp(0.0, 1.0);
      final handoff = reach * reach * (3 - 2 * reach);

      final depth =
          unfold(.20) +
          (handoff - unfold(.20)) * ((900 - p.dy) / 120).clamp(0.0, 1.0);
      final later =
          unfold(.64) +
          (handoff - unfold(.64)) * ((850 - p.dy) / 70).clamp(0.0, 1.0);
      final k = (p.dy / 650).clamp(0.0, 1.0);
      final top = switch (p.dy) {
        680 => xy[22],
        700 => xy[27],
        720 => xy[32],
        750 => xy[37],
        780 => xy[42],
        _ => Offset.lerp(xy[7], xy[17], .15 + .85 * k)!,
      };
      // 旧冠收束后对齐完整木心截面，避免跨过弯曲枝轴形成竖纹。
      final settle = ((age - .38) / .02).clamp(0.0, 1.0);
      final tucked = Offset.lerp(
        target,
        top,
        (1 - unfold(.69)) * (1 - settle) * ((850 - p.dy) / 70).clamp(0.0, 1.0),
      )!;
      final axis = Offset.lerp(flat, tucked, later)!;
      var x = target.dx;
      for (var q = 7; q < xy.length; q += 5) {
        final a = xy[q - 5], b = xy[q];
        if (axis.dy >= a.dy && axis.dy <= b.dy) {
          final at = Offset.lerp(a, b, (axis.dy - a.dy) / (b.dy - a.dy))!;
          x = at.dx + target.dx - targetCore;
          break;
        }
      }
      if (age >= .38 && axis.dy < 850) {
        for (var i = 1; i < cover.length; i++) {
          final a = cover[i - 1], b = cover[i];
          if (axis.dy < a[3] || axis.dy > b[3]) continue;
          final u = (axis.dy - a[3]) / (b[3] - a[3]);
          final center = a[2] + (b[2] - a[2]) * u;
          x = center + target.dx - targetCore;
          break;
        }
      }
      x += (target.dx - x) * unfold(.85);
      positions.add(
        Offset(
          aligned.dx + (x - aligned.dx) * depth,
          aligned.dy + (tucked.dy - aligned.dy) * later,
        ),
      );
    }

    Offset target(int r, int c) {
      final [_, axis, x, y, radius, edge] = cover[r]
          .map((e) => e.toDouble())
          .toList();
      final dx = young.uv[c].dx - axis;
      final core = dx.clamp(-60.0, 60.0);
      return Offset(x + core * radius / 60 + (dx - core) * edge, y);
    }

    for (var r = 0; r < cover.length - 1; r++) {
      final upper = young.uv.lastWhere((p) => p.dy <= coverY[r]).dy;
      final lower = young.uv.firstWhere((p) => p.dy > coverY[r]).dy;
      for (var col = 0; col < width - 1; col++) {
        final first = positions.length;
        for (final k in [r, r + 1]) {
          final y = coverY[k].toDouble();
          final f = (y - upper) / (lower - upper);
          final left = Offset(young.uv[col].dx, y),
              right = Offset(young.uv[col + 1].dx, y);
          final a = target(k, col), b = target(k, col + 1);
          final core = cover[k][2].toDouble();
          push(left, a, core);
          push(Offset.lerp(left, right, f)!, Offset.lerp(a, b, f)!, core);
          push(right, b, core);
        }
        final i = first;
        if (coverY[r] > upper) triangles.addAll([i, i + 1, i + 4]);
        triangles.addAll([i, i + 4, i + 3, i + 1, i + 2, i + 5]);
        if (coverY[r + 1] < lower) triangles.addAll([i + 1, i + 5, i + 4]);
      }
    }
    // 按各姿态实测的根趾离地量同步下移新旧根层，过渡止于最低阅读挂点下方。
    final drop = rootDrop[ages.indexOf(age)];
    for (final layer in [positions, xy]) {
      for (var i = 0; i < layer.length; i++) {
        final p = layer[i];
        layer[i] = p.translate(0, drop * ((p.dy - 1100) / 180).clamp(0.0, 1.0));
      }
    }
    return SaplingFrame(
      GrowthMesh(seedUV, positions, triangles),
      uv,
      xy,
      indices,
    );
  }
}

class SaplingFrame {
  SaplingFrame(this.young, this.uv, this.xy, this.indices);
  final GrowthMesh young;
  final List<Offset> uv, xy;
  final List<int> indices;

  GrowthMesh get surface => GrowthMesh(uv, xy, indices);
  void draw(Canvas canvas, Image seed, Image middle, {LiveCrown? crown}) {
    young.draw(canvas, seed);
    if (xy.first == xy[1]) return;
    // 每个截面有五个顶点。先让幼苗独立承担树皮，待该段枝叶横向
    // 舒展后再显露中龄纹理，避免将千像素宽的叶面压成木心黑线。
    final colors = <Color>[];
    for (int i = 0; i < xy.length; i += 5) {
      final span = (xy[i + 4].dx - xy[i].dx) / (uv[i + 4].dx - uv[i].dx);
      final t = ((span - .14) / .22).clamp(0.0, 1.0);
      final color = const Color(
        0xffffffff,
      ).withValues(alpha: t * t * (3 - 2 * t));
      for (int j = 0; j < 5; j++) {
        colors.add(color);
      }
    }
    if (colors.every((c) => c.a == 0)) return;
    drawGrowthMesh(
      canvas,
      middle,
      xy,
      uv,
      indices,
      crown: crown,
      colors: colors.every((c) => c.a == 1) ? null : colors,
    );
  }
}
