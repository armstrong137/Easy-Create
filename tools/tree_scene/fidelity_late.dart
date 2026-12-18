import 'dart:ui';
import 'fidelity_live_crown.dart';
import 'fidelity_bough.dart';
import 'fidelity_growth.dart';
import 'fidelity_sapling.dart';

class LateGrowth {
  static const columns = 7;
  LateGrowth(this.early, Map<String, dynamic> data)
    : ages = (data['ages'] as List).cast<double>(),
      rows = [for (final row in data['rows']) (row as List).cast<num>()],
      branchAxis = [
        for (final p in data['branch'])
          Offset(p[0].toDouble(), p[1].toDouble()),
      ];
  final SaplingGrowth early;
  final List<double> ages;
  final List<List<num>> rows;
  final List<Offset> branchAxis;
  MiddleTrunk get trunk => early.middleTrunkEnd;
  static const shift = Offset(0, -11);
  late final poses = ages.map(_pose).toList();

  static double _ease(double t) {
    final u = t.clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  GrowthMesh _pose(double age) {
    final t = ((age - .7) / .3).clamp(0.0, 1.0);
    final uv = <Offset>[], xy = <Offset>[], tri = <int>[];
    for (final row in rows) {
      final [y, x, u, v, r, left, right] = row
          .map((n) => n.toDouble())
          .toList();
      final source = trunk.project(Offset(u, v)) + shift;
      // 顶冠从中龄分叉内部展开，纵向升幅与横向展枝同步，避免幼态长出垂直叶带。
      final rise = y <= 911 ? 1 - (1 - t) * (1 - t) * (1 - t) : _ease(t);
      // 顶梢先到达原冠高度，肩枝和根部沿用各自的展开进度。
      final tip = ((700 - y) / 460).clamp(0.0, 1.0);
      final rest = (1 - t) * (1 - t);
      final lift = (1 - rise) * (1 - rest * rest) * tip;
      // 根趾先落地再向两侧伸展，避免接替旧根时悬空。
      final ground = ((y - 1150) / 175).clamp(0.0, 1.0);
      final center = Offset.lerp(
        source,
        Offset(x, y),
        rise + lift,
      )!.translate(0, (y - source.dy) * (1 - rise) * ground * _ease(t / .55));
      final first = xy.length;
      // 在木轴和外冠之间增加两条固定肩线，主干增粗不再推移外沿。
      final shoulderRadius = r + 150;
      for (final edge in [
        0.0,
        x - shoulderRadius,
        x - r,
        x,
        x + r,
        x + shoulderRadius,
        1088.0,
      ]) {
        final dx = edge - x;
        final core = dx.clamp(-r, r);
        // 根趾随主干同步展宽，根颈以上保留原有左右枝延迟。
        final delay = (dx < 0 ? left : right) * (1 - _ease(ground));
        // 冠顶和侧枝先舒展，向下过渡到根盘原有时序。
        final remaining = ((1 - t) * (1 + delay)).clamp(0.0, 1.0);
        final s = _ease((t - delay) / (1 - delay));
        final base = s + s * (1 - s) * (y < 900 ? .85 : .32);
        final reach =
            1 - remaining * remaining * remaining * remaining * remaining;
        // 左侧枝先向中龄侧冠展开，根盘和低枝挂点不提前。
        final shoulder = ((911 - y) / 205).clamp(0.0, 1.0);
        final advance = shoulder * (dx < 0 ? .65 : .38) + tip * .32;
        final spread =
            base +
            (reach - base) * ((1080 - y) / 169).clamp(0.0, 1.0) +
            (1 - reach) * reach * advance;

        // 冠内木轴随侧枝一起展宽，避免叶簇展开后中央木纹仍压成竖线。
        // 主干在旧木轴收束之前展宽，避免近景新皮被压成细带。
        final trunkWidth =
            _ease(t) +
            (1 - _ease(t)) * _ease(t / .5) * .78 * _ease((y - 765) / 146);
        final girth =
            trunkWidth +
            (rise - trunkWidth) * ((500 - y) / 200).clamp(0.0, 1.0);
        final neck = _ease((y - 315) / 195) * (1 - _ease((y - 765) / 146));
        final extra = dx.abs() <= r
            ? core * (1 - girth) * _ease(t / .5) * .78 * neck
            : 0.0;
        uv.add(Offset(edge, y));
        xy.add(
          center +
              Offset(
                core * girth +
                    extra +
                    (dx - core) * (spread + .04 * girth * (1 - spread)),
                0,
              ),
        );
      }
      if (first == 0) continue;
      // 冠顶和根盘沿用原对角线。过渡行只细分含肩线的那条边。
      bool split(double h) => h > 315 && h < 911;
      final top = split(uv[first - columns].dy), bottom = split(y);
      for (var col = 0; col < columns - 1;) {
        final side = col == 0 || col == columns - 3;
        final span = side && !(top && bottom) ? 2 : 1;
        final a = first - columns + col, b = first + col;
        if (span == 2 && top) {
          tri.addAll([a, a + 1, b + 2, a + 1, a + 2, b + 2]);
        } else {
          tri.addAll([a, a + span, b + span]);
        }
        if (span == 2 && bottom) {
          tri.addAll([a, b + 2, b + 1, a, b + 1, b]);
        } else {
          tri.addAll([a, b + span, b]);
        }
        col += span;
      }
    }
    return GrowthMesh(uv, xy, tri);
  }

  late final frames = poses
      .asMap()
      .entries
      .map((e) => _frame(e.value, ages[e.key]))
      .toList();

  LateFrame _frame(GrowthMesh outer, double age) {
    final root =
        outer.positions[rows.indexWhere(
                  (row) => row[0] == branchAxis.first.dy,
                ) *
                columns +
            columns ~/ 2];
    final t = (age - .7) / .3;
    final origin = trunk.port + shift;
    final inside = _ease((t - .40) / .55);
    // 老组织沿现有木轴被包入新皮，保证原母干三角的重心始终等于低枝根部。
    Offset inner(Offset p) {
      final d = p - origin;
      // 母干下移时保留旧冠的高度，直至新冠接替。
      final hold = ((700 - p.dy) / 360).clamp(0.0, 1.0);
      // 仅枝颈随端口平移，冠梢与根盘留在原处直至新组织覆盖。
      final side = ((d.dx.abs() - 120) / 70).clamp(0.0, 1.0);
      final crown = ((790 + 210 * side - p.dy) / 110).clamp(0.0, 1.0);
      final foot = ((p.dy - 990) / 78).clamp(0.0, 1.0);
      final release = _ease((t - .6) / .35);
      // 冠下旧干随新干向左弯入，避开上方树冠、低枝根部和根盘。
      final neck = _ease((p.dy - 450) / 160) * (1 - _ease((p.dy - 610) / 140));
      final bend = 20 * neck * (1 - side) * _ease((t - .17) / .19);
      return root -
          Offset(
                (root.dx - origin.dx) * (crown + foot) + bend,
                (root.dy - origin.dy) * (hold + foot),
              ) *
              (1 - release) +
          Offset.lerp(
            d,
            Offset(d.dx * .075 + d.dy * .065, d.dy * .62),
            inside * (1 - (crown + foot) * (1 - release)),
          )!;
    }

    final b = trunk.branch!;
    final tips = <Offset>[];
    for (var i = 0; i < b.positions.length; i++) {
      final col = i % branchAxis.length;
      final d = b.positions[i] - trunk.port;
      final aim = col == 0
          ? const Offset(-10, 0)
          : branchAxis[col == branchAxis.length - 1 ? col : col - 1] -
                branchAxis.first;
      // 沿低枝自身的斜轴量厚度，母枝展宽时把旧枝收入木心。
      final depth = b.uv[i].dy - 787 + (b.uv[i].dx - 141) * .42;
      tips.add(
        root + Offset.lerp(d, aim + Offset(0, depth * .01), _ease(t / .42))!,
      );
    }
    final under = early.innerEnd;
    return LateFrame(
      outer,
      GrowthMesh(trunk.uv, [
        for (final p in trunk.positions) inner(p + shift),
      ], trunk.indices),
      GrowthMesh(under.uv, under.positions.map(inner).toList(), under.indices),
      GrowthMesh(b.uv, tips, b.indices),
    );
  }

  LateFrame at(double age) {
    if (!age.isFinite || age < .7 || age > 1) throw RangeError.value(age);
    final i = ages.indexWhere((a) => a >= age, 1) - 1;
    final a = frames[i], b = frames[i + 1];
    final t = (age - ages[i]) / (ages[i + 1] - ages[i]);
    GrowthMesh between(GrowthMesh from, GrowthMesh to) => GrowthMesh(from.uv, [
      for (var k = 0; k < from.positions.length; k++)
        Offset.lerp(from.positions[k], to.positions[k], t)!,
    ], from.indices);
    return LateFrame(
      between(a.outer, b.outer),
      between(a.wood, b.wood),
      between(a.inner, b.inner),
      between(a.twig, b.twig),
    );
  }

  void draw(
    Canvas canvas,
    double age,
    Image seed,
    Image middle,
    Image branch,
    Image mature, {
    LiveCrown? middleCrown,
    LiveCrown? matureCrown,
  }) {
    if (age <= .7) {
      early.draw(canvas, age, seed, middle, branch, crown: middleCrown);
      return;
    }
    final f = at(age);
    if (age == 1) {
      void paint(FragmentShader? local) {
        if (local != null) {
          canvas.drawRect(
            Offset.zero &
                Size(mature.width.toDouble(), mature.height.toDouble()),
            Paint()..shader = local,
          );
          return;
        }
        // 原位几何和纹素均恒等时走原图直绘，消除三角形边缘舍入差。
        canvas.drawImage(
          mature,
          Offset.zero,
          Paint()..filterQuality = FilterQuality.high,
        );
      }

      if (matureCrown == null) {
        paint(null);
      } else {
        matureCrown.draw(canvas, paint);
      }
      return;
    }
    f.twig.draw(canvas, branch);
    f.inner.draw(canvas, seed);
    f.wood.draw(canvas, middle, crown: middleCrown);
    f.outer.draw(canvas, mature, crown: matureCrown);
  }
}

class LateFrame {
  LateFrame(this.outer, this.wood, this.inner, this.twig);
  final GrowthMesh outer, wood, inner, twig;
  Offset get port {
    Offset vertex(int corner) =>
        wood.positions[wood.indices[MiddleTrunk.portTriangle * 3 + corner]];
    return vertex(0) * .4 + vertex(1) * .5 + vertex(2) * .1;
  }
}
