import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/foundation.dart' show kIsWasm, kIsWeb;
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart'
    show ReadingJoints;
import 'fidelity_canopy.dart';
import 'fidelity_growth.dart';

/// 仅提交可见席位的延展细枝，第一层使用成熟原稿内已有木轴。
class FidelityTwigs {
  FidelityTwigs(this.tree, this.page, {this.supportSheet});

  // 托枝上半幅木心与母稿右下枝肩的成对截面，避开金纹、苔边和梢端。
  static Future<Image> branchBark(Image master, Image sheet) async {
    const cuts = <(double, double, double, double, double, double)>[
      (1450, 158, 208, 550, 826, 871),
      (1490, 157, 198, 564, 815, 856),
      (1530, 149, 192, 579, 805, 845),
      (1570, 147, 189, 595, 799, 836),
      (1594, 169, 183, 604, 803, 828),
      (1610, 166, 180, 610, 797, 825),
      (1650, 154, 178, 627, 792, 818),
      (1690, 151, 177, 644, 784, 811),
      (1730, 151, 178, 658, 778, 803),
      (1770, 151, 178, 673, 768, 794),
      (1810, 154, 175, 685, 764, 786),
      (1837, 164, 171, 692, 765, 778),
      (1850, 157, 162, 695, 768, 775),
      (1890, 134, 149, 707, 753, 772),
      (1930, 116, 135, 718, 752, 770),
      (1970, 103, 126, 727, 753, 768),
      (2010, 102, 113, 736, 754, 766),
      (2070, 95, 103, 750, 751, 760),
    ];
    final xy = <Offset>[],
        uv = <Offset>[],
        colors = <Color>[],
        indices = <int>[];
    for (final (x, top, bottom, u, v, w) in cuts) {
      final j = xy.length;
      for (final f in [0.0, .22, .78, 1.0]) {
        xy.add(Offset(x, top + (bottom - top) * f));
        uv.add(Offset(u, v + (w - v) * f));
        colors.add(
          f == 0 || f == 1 || x == 1450 || x == 2070
              ? const Color(0x00ffffff)
              : const Color(0xd0ffffff),
        );
      }
      if (j > 0) {
        for (var i = j; i < j + 3; i++) {
          indices.addAll([i - 4, i, i + 1, i - 4, i + 1, i - 3]);
        }
      }
    }
    final mesh = Vertices(
      VertexMode.triangles,
      xy,
      textureCoordinates: uv,
      colors: colors,
      indices: indices,
    );
    final shader = ImageShader(
      // 后续冠层与生长仍需读取同一张母稿。
      kIsWeb && !kIsWasm ? master.clone() : master,
      TileMode.clamp,
      TileMode.clamp,
      Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
      filterQuality: FilterQuality.high,
    );
    final recorder = PictureRecorder();
    Canvas(recorder)
      ..drawImage(sheet, Offset.zero, Paint())
      ..drawVertices(
        mesh,
        BlendMode.modulate,
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.srcATop,
      );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(sheet.width, sheet.height);
    } finally {
      picture.dispose();
      mesh.dispose();
      shader.dispose();
    }
  }

  final Image? supportSheet;
  Image? _filtered;
  final _levels = <Image>[];
  final _lit = <Image, Image>{};

  // 与托枝共用 UV，沿原稿木心绘制。各采样层只在准备阶段合成一次。
  Future<void> _prepareLight(Image image, double scale) async {
    const spine = <double>[
      282,
      284,
      281,
      290,
      295,
      310,
      310,
      306,
      313,
      306,
      294,
      292,
      268,
      249,
      236,
      222,
      226,
      228,
      235,
      230,
      216,
      197,
      178,
      169,
      167,
      156,
      151,
      163,
      154,
      137,
      118,
      104,
      91,
    ];
    final line = Path()
      ..addPolygon([
        for (var i = 0; i < spine.length; i++)
          Offset(85 + 1995 * i / 32, spine[i]),
      ], false);
    final rec = PictureRecorder();
    final c = Canvas(rec)
      ..drawImage(image, Offset.zero, Paint())
      ..scale(scale);
    final light = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.srcATop;
    c.drawPath(
      line,
      light
        ..strokeWidth = 36
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16)
        ..color = const Color(0x32ff9800),
    );
    c.drawPath(
      line,
      light
        ..strokeWidth = 3
        ..maskFilter = null
        ..color = const Color(0x27ffed79),
    );
    final pic = rec.endRecording();
    try {
      _lit[image] = await pic.toImage(image.width, (388 * scale).ceil());
    } finally {
      pic.dispose();
    }
  }

  // 每次减半取相邻四点均值，避免直接把长枝跳采到很小的尺寸。
  Future<void> prepareSupports({bool lighting = true}) async {
    var image = supportSheet!;
    // 右下托枝末段沿木轴压缩更强，保留原尺寸，分别预滤轴向和横截面。
    final rec = PictureRecorder();
    Canvas(rec).drawImage(
      image,
      Offset.zero,
      Paint()..imageFilter = ImageFilter.blur(sigmaX: .65, sigmaY: .35),
    );
    final pic = rec.endRecording();
    try {
      _filtered = await pic.toImage(image.width, 388);
    } finally {
      pic.dispose();
    }
    for (var i = 0; i < 3; i++) {
      final w = (image.width / 2).ceil(), h = (image.height / 2).ceil();
      final rec = PictureRecorder();
      (Canvas(rec)..scale(.5)).drawImage(
        image,
        Offset.zero,
        Paint()..filterQuality = FilterQuality.low,
      );
      final pic = rec.endRecording();
      try {
        image = await pic.toImage(w, h);
        _levels.add(image);
      } finally {
        pic.dispose();
      }
    }
    if (!lighting) return;
    await _prepareLight(supportSheet!, 1);
    await _prepareLight(_filtered!, 1);
    for (var i = 0; i < _levels.length; i++) {
      await _prepareLight(_levels[i], 1 / (2 << i));
    }
  }

  void disposeSupports() {
    for (final image in _lit.values) {
      image.dispose();
    }
    _lit.clear();
    for (final level in _levels) {
      level.dispose();
    }
    _levels.clear();
    _filtered?.dispose();
    _filtered = null;
  }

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
    return _mesh(tree.branch(index), progress);
  }

  // 原图两处实体截面锁定根颈和梢端，沿法向弯曲，保持每个截面的木纹与透明边。
  GrowthMesh supportMesh(
    Offset root,
    Offset end,
    double growth, {
    required bool left,
    double chapterBend = 0,
    double growingChapter = 0,
    bool lowerChapter = false,
    bool upperSection = false,
    bool lowerSection = false,
    bool crownLower = false,
  }) {
    const neck = Offset(85, 287), tip = Offset(2080, 88);
    final delta = end - root;
    final normal = Offset(-delta.dy, delta.dx);
    final bend = (left ? -1 : 1) * (-delta.dy / delta.distance).clamp(0.0, 1.0);
    final uv = <Offset>[], xy = <Offset>[], indices = <int>[];
    final girth = (210 / delta.distance).clamp(1.0, 2.8);
    // 接入右下横托时梢端收平，近竖直时限制弯曲量，避免末段截面翻折。
    final settle = !left && delta.dx > 0 && delta.dy > 0
        ? Offset(
            -delta.dy.clamp(0.0, delta.dx * .5),
            (delta.dy * .88).clamp(0.0, delta.dx * 2),
          )
        : Offset.zero;
    // 下节框底的木纹向右上扬，接入前将枝轴收平再抬起。翻页经过水平和竖直时连续退回原截面。
    final turn = lowerSection && delta.dx > 0 && delta.dy > 0
        ? (delta.dx * 5 / delta.distance).clamp(0.0, 1.0) *
              (delta.dy * 3 / delta.distance).clamp(0.0, 1.0)
        : 0.0;
    final across = Offset.lerp(
      normal,
      const Offset(-.5, 1) * delta.distance,
      turn,
    )!;
    final drop = Offset(settle.dx, delta.dy + .25 * (delta.dx - settle.dx));

    final bow = Offset.lerp(settle, drop, turn)!;
    final limit = 2172 * growth;
    final section = upperSection || lowerSection || crownLower;
    final cuts = <double>[
      0,
      for (var i = 0; i <= 32; i++) neck.dx + (tip.dx - neck.dx) * i / 32,
      // 接点后保留 12 像素原画作为渐隐区，余梢仍沿原木轴投影。
      if ((lowerChapter && chapterBend > 0) || section) tip.dx + 12,
      2172,
    ];
    // 上节末端短距离收窄。横向分段避免跨整张纹理的三角对角线拉歪木纹。
    final strips = section ? 20 : 1;
    for (final cut in cuts) {
      final x = cut.clamp(0.0, limit);
      final t = (x - neck.dx) / (tip.dx - neck.dx);
      final axis = neck.dy + (tip.dy - neck.dy) * t;
      final curve = bend * t * (1 - t) * (left ? .54 - .79 * t : .28 - .72 * t);
      // 章牌从框底右方接入，避免近竖直的末段完全落入框内。
      final remaining = delta.dy.abs() * (1 - t);
      final arch = Offset(1.5 * t * remaining / (1 + remaining.abs() / 40), 0);
      final axisShift = Offset.lerp(normal * curve, arch, chapterBend)!;
      // 越过接点的余梢沿终点切线延伸，避免弧线回卷。
      final arc = t <= 1 || turn == 0
          ? bow * (t * (1 - t))
          : Offset.lerp(settle * t, drop, turn)! * (1 - t);
      // 上节的细梢在接框前单独展宽，母枝和末端收回到原画截面。
      final taper = ((1 - t) / .18).clamp(0.0, 1.0);
      final shoulder = upperSection
          ? ((t - .48) / .3).clamp(0.0, 1.0) * taper * taper * (3 - 2 * taper)
          : 0.0;
      // 节牌沿木心增粗，接点及余梢保持原截面，出生只揭开已伸展的部分。
      final reach = lowerSection ? t / .72 : t;
      // 上章托枝沿木心展宽，根端与框底接点维持原截面。
      final support = left && !lowerChapter
          ? chapterBend * (8 * t * (1 - t)).clamp(0.0, 1.0)
          : section
          ? 3.6 * (reach * (1 - reach)).clamp(0.0, .25)
          : 0.0;
      // 下节木心从下方进入框底，收住接点上方的余梢，保留木心和下缘。
      final trim = lowerSection ? ((t - .96875) / .03125).clamp(0.0, 1.0) : 0.0;
      // 下章框尾接入的是粗木，在最后四分之一段沿木轴逐渐增粗，端点和原稿坐标不动。
      final collar = lowerChapter
          ? chapterBend * ((t - .75) * 4).clamp(0.0, 1.0)
          : 0.0;
      // 中龄双章从母枝的原截面接出，向粗框尾渐宽，木轴与挂点不动。
      final along = t.clamp(0.0, 1.0);
      final growingCollar = growingChapter * along * along * (3 - 2 * along);
      for (var row = 0; row <= strips; row++) {
        // 第五行贴到梢端木心，透明外边界保持固定，避免收窄时拉偏挂点。
        final sourceY = 386.0 * row / strips;
        final y = row == 5 ? sourceY + (axis - sourceY) * trim : sourceY;
        final inset = y < axis ? .65 * trim * (y / 38.6).clamp(0.0, 1.0) : 0.0;
        final j = xy.length;
        if (j > strips && row > 0) {
          final prev = j - strips - 1;
          indices.addAll([prev - 1, j - 1, j, prev - 1, j, prev]);
        }
        uv.add(Offset(x, y));
        xy.add(
          root +
              delta * t +
              arc +
              axisShift +
              across *
                  (girth *
                      ((y - axis) *
                              (1 + collar + support + growingCollar - inset) +
                          shoulder * (y - axis - 18)) /
                      (tip.dx - neck.dx)),
        );
      }
      if (cut >= limit) break;
    }
    return GrowthMesh(uv, xy, indices);
  }

  // 节牌由本章实体挂点伸出，沿成熟木轴取样。
  void drawSupports(
    Canvas canvas,
    Map<String, Offset> ports, {
    Map<String, double> progress = const {},
    Set<String> active = const {},
    double attachment = 1,
    double pixel = 1,
    Map<String, Offset>? growingRoots,
    Offset? lowerRoot,
    Offset? upperRoot,
    Offset? sectionRoot,
  }) {
    final lower = ports['chapter-b'];
    if (lower == null) return;

    final frame = ports is ReadingJoints ? ports.lowerFrame : null;
    if (frame != null) lowerRoot = lower;
    for (final slot in [
      if (lowerRoot != null) 'chapter-b',
      if (upperRoot != null) 'chapter-a',
      'section-a',
      'section-b',
    ]) {
      final anchor = switch (slot) {
        'chapter-a' => upperRoot!,
        'chapter-b' => lowerRoot!,
        _ => sectionRoot ?? lowerRoot ?? lower,
      };
      final end = slot == 'chapter-b' && frame != null ? frame : ports[slot];
      if (end == null) continue;
      final growth = progress[slot] ?? 1;
      if (growth <= 0) continue;
      var growingRoot = growingRoots?[slot];
      if (slot == 'chapter-b' && growingRoot != null && upperRoot != null) {
        // 地线抬高后框底降至母稿 1190 行，顺框尾下斜的木纹接到根颈。
        const collar = Offset(530, 1220);
        final reach = (end.dy - growingRoot.dy) / (1190 - growingRoot.dy);
        growingRoot = Offset.lerp(growingRoot, collar, reach.clamp(0.0, 1.0));
      }
      final root = Offset.lerp(growingRoot ?? end, anchor, attachment)!;
      final delta = end - root;
      if (delta.distance < .001) continue;
      if (supportSheet case final sheet?) {
        final crown = ports is ReadingJoints && !ports.containsKey('chapter-a');
        final lower = slot == 'section-b' && upperRoot != null;
        // 冠层下节横向接入，增粗延伸到末段，不使用上节的肩部偏移。
        final crownLower = crown && slot == 'section-b';
        final upper = slot == 'section-a';
        final growingChapter =
            slot.startsWith('chapter-') &&
                growingRoot != null &&
                upperRoot != null
            ? 1 - attachment
            : 0.0;
        final mesh = supportMesh(
          root,
          end,
          growth,
          left: slot.startsWith('chapter-'),
          lowerChapter: slot == 'chapter-b',
          growingChapter: growingChapter,
          lowerSection: lower,
          upperSection: upper,
          crownLower: crownLower,
          chapterBend: slot.startsWith('chapter-') && lowerRoot != null
              ? attachment
              : 0,
        );
        // 按完整枝轴的设备投影选层，出生时不随揭开长度跳档。
        final length = delta.distance.clamp(75.0, double.infinity);
        // 上节截面包含原宽、木心增量和肩部增量，三者合计最多 2.9 倍。
        final span = upper || crownLower
            ? length.clamp(210.0, double.infinity) * 2.9 / pixel
            : slot == 'chapter-a'
            ? length.clamp(210.0, double.infinity) *
                  (1 + attachment + growingChapter) /
                  pixel
            : (length +
                      (2 * length.clamp(210.0, double.infinity) - length) *
                          growingChapter) /
                  pixel;
        // 根颈到梢端占原稿 1995 像素。只在下弯且整体缩小时使用，避免改动其他枝向。
        final descending =
            !slot.startsWith('chapter-') && delta.dx > 0 && delta.dy > 0;
        var texture = descending && span < 1995 ? _filtered ?? sheet : sheet;
        var scale = 1.0;
        for (final level in _levels) {
          if (level.width < span * 1.2) break;
          texture = level;
          scale *= .5;
        }
        void drawSupport(Canvas target) {
          final fade =
              (slot == 'chapter-b' ||
                  lower ||
                  crownLower ||
                  (crown && upper)) &&
              attachment > 0 &&
              delta.distance > 75;
          final strength =
              attachment * ((delta.distance - 75) / 75).clamp(0.0, 1.0);
          drawGrowthMesh(
            target,
            texture,
            mesh.positions,
            scale == 1
                ? mesh.uv
                : [for (final p in mesh.uv) p.scale(scale, scale)],
            mesh.indices,
            colors: fade
                ? [
                    for (final p in mesh.uv)
                      const Color(0xffffffff).withValues(
                        alpha:
                            1 - strength * ((p.dx - 2080) / 12).clamp(0.0, 1.0),
                      ),
                  ]
                : null,
          );
        }

        if (active.contains(slot)) texture = _lit[texture] ?? texture;

        if (ports is ReadingJoints) {
          ports.drawSupport(canvas, slot, drawSupport);
        } else {
          drawSupport(canvas);
        }
        continue;
      }
      final side = Offset(-delta.dy, delta.dx);
      final lead = root + delta * .32 + side * .22;
      final shoulder = root + delta * .68 - side * .16;
      final path = Path()
        ..moveTo(root.dx, root.dy)
        ..cubicTo(lead.dx, lead.dy, shoulder.dx, shoulder.dy, end.dx, end.dy);
      drawBranch(
        canvas,
        _mesh(
          FidelityCanopyBranch(null, 'crownNE', tree.ellipse, 9, path),
          growth,
        ),
      );
    }
  }

  GrowthMesh _mesh(FidelityCanopyBranch b, double progress) {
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

  void drawBranch(Canvas canvas, GrowthMesh surface, {double? pixel}) {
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
    if (pixel == null) {
      final matrix = canvas.getTransform();
      pixel = 1 / Offset(matrix[0], matrix[1]).distance;
    }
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
    double? pixel,
  }) {
    final active = {
      for (final i in visible)
        if (i <= extent) ...chain(i).where((branch) => branch < extent),
    };
    final ports = <int, Offset>{};
    for (final i in active) {
      final progress = (extent - i).clamp(0.0, 1.0);
      drawBranch(canvas, mesh(i, progress)!, pixel: pixel);
      ports[i] = tree.branch(i).portAt(progress);
    }
    return ports;
  }
}
