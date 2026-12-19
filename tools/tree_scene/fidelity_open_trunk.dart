import 'dart:ui';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

/// 成熟低位章节的独立近景。原冠、地影与根颈由已加载的阅读资产提供。
class FidelityOpenTrunk {
  FidelityOpenTrunk._(
    this.asset,
    this.donor,
    this.upper,
    this.left,
    this.right,
    this.fringe,
  );
  final IllustratedArtAsset asset;
  final Image donor, upper, left, right, fringe;
  static const rightBounds = Rect.fromLTWH(470, 518, 248, 248);
  static Future<FidelityOpenTrunk> load(
    IllustratedArtAsset asset,
    Future<Image> Function(String) image,
  ) async {
    final pages = await Future.wait(
      [
        'mature-open-trunk-v1',
        'mature-open-upper-v1',
        'mature-left-airy-v1',
        'mature-right-sprays-v1',
        'mature-right-fringe-v1',
      ].map(image),
      cleanUp: (page) => page.dispose(),
    );
    return FidelityOpenTrunk._(
      asset,
      pages[0],
      pages[1],
      pages[2],
      pages[3],
      pages[4],
    );
  }

  final details = <(Image, Rect)>[];
  Future<void> loadDetails(
    Future<Image> Function(String) image, {
    bool coreOnly = false,
  }) async {
    final parts = [
      if (!coreOnly) ('high', 135, 0, 620),
      if (!coreOnly) ('low', 96, 980, 620),
      ('core', 208, 524, 560),
    ];
    final pages = await Future.wait(
      parts.map((part) => image('mature-open-${part.$1}-v1')),
      cleanUp: (page) => page.dispose(),
    );
    for (final (i, (_, x, y, size)) in parts.indexed) {
      details.add((
        pages[i],
        Rect.fromLTWH(
          325 + x * 384 / donor.width,
          365 + y * 640 / donor.height,
          size * 384 / donor.width,
          size * 640 / donor.height,
        ),
      ));
    }
  }

  final rootTiles = <(Image, Rect)>[];
  Future<void> loadRoots(Future<Image> Function(String) image) async {
    const parts = [
      ('west', 260.0, 928.0),
      ('east', 570.0, 945.0),
      ('neck', 411.0, 926.0),
      ('lefttoe', 200.0, 1085.0),
      ('righttoe', 636.0, 1085.0),
      ('front', 418.0, 1100.0),
    ];
    final pages = await Future.wait(
      parts.map((part) => image('mature-open-${part.$1}-v1')),
      cleanUp: (page) => page.dispose(),
    );
    for (final (i, (_, x, y)) in parts.indexed) {
      rootTiles.add((pages[i], Rect.fromLTWH(x, y, 248, 248)));
    }
  }

  void drawRoots(Canvas c, [Rect? space]) {
    drawDetails(c, space);
    drawTiles(c, rootTiles, roots: true);
  }

  void clearDetails() {
    for (final (image, _) in rootTiles) {
      image.dispose();
    }
    rootTiles.clear();
    for (final (image, _) in details) {
      image.dispose();
    }
    details.clear();
  }

  void drawDetails(Canvas c, [Rect? space]) {
    draw(c, space);
    drawTiles(c, details);
  }

  // 补绘不改变原有轮廓，根肩避开木干接片，前根在接地影前收束。
  static void drawTiles(
    Canvas c,
    List<(Image, Rect)> tiles, {
    bool roots = false,
  }) {
    for (final (image, rect) in tiles) {
      // 矩形抗锯齿可能在透明渐变以外残留半个像素，硬裁区只覆盖渐变已归零的边界。
      c.save();
      c.clipRect(
        roots ? rect.intersect(const Rect.fromLTRB(0, 974, 1088, 1318)) : rect,
        doAntiAlias: false,
      );
      c.saveLayer(rect, Paint()..blendMode = BlendMode.srcATop);
      c.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        rect,
        Paint()..filterQuality = FilterQuality.high,
      );
      void maskWith(Gradient mask) {
        c.drawRect(
          rect,
          Paint()
            ..shader = mask
            ..blendMode = BlendMode.dstIn,
        );
        mask.dispose();
      }

      if (tiles.length > 1) {
        const colors = [
          Color(0x00ffffff),
          Color(0xffffffff),
          Color(0xffffffff),
          Color(0x00ffffff),
        ];
        maskWith(
          Gradient.linear(rect.centerLeft, rect.centerRight, colors, const [
            0,
            .12,
            .88,
            1,
          ]),
        );
        maskWith(
          Gradient.linear(
            // 留出原始木干上下接片的交接带。
            Offset(
              rect.center.dx,
              roots
                  ? rect.top.clamp(974.0, 1318.0)
                  : rect.top.clamp(384.0, 962.0),
            ),
            Offset(
              rect.center.dx,
              roots
                  ? rect.bottom.clamp(974.0, 1318.0)
                  : rect.bottom.clamp(384.0, 962.0),
            ),
            colors,
            const [0, .1, .9, 1],
          ),
        );
      } else {
        maskWith(
          Gradient.radial(
            rect.center,
            rect.width / 2,
            const [Color(0xffffffff), Color(0x00ffffff)],
            const [.73, 1],
          ),
        );
      }
      c.restore();
      c.restore();
    }
  }

  void dispose() {
    clearDetails();
    donor.dispose();
    upper.dispose();
    left.dispose();
    right.dispose();
    fringe.dispose();
  }

  void draw(Canvas c, [Rect? space]) {
    final paint = Paint()..filterQuality = FilterQuality.high;
    asset.drawReadingTree(c);
    const band = Rect.fromLTRB(0, 0, 1088, 1005);
    final mask = Gradient.linear(
      band.topCenter,
      band.bottomCenter,
      const [Color(0xffffffff), Color(0x00ffffff)],
      const [962 / 1005, 980 / 1005],
    );
    c.drawRect(
      band,
      Paint()
        ..shader = mask
        ..blendMode = BlendMode.dstOut,
    );
    final upperRect = Rect.fromLTWH(
      329,
      391 - 384 * upper.height / upper.width,
      384,
      384 * upper.height / upper.width,
    );
    final seam = Gradient.linear(
      const Offset(0, 378),
      const Offset(0, 384),
      const [Color(0xffffffff), Color(0x00ffffff)],
    );
    c.saveLayer(upperRect, Paint()..blendMode = BlendMode.plus);
    c.drawImageRect(
      upper,
      Offset.zero & Size(upper.width.toDouble(), upper.height.toDouble()),
      upperRect,
      paint,
    );
    c.drawRect(
      upperRect,
      Paint()
        ..shader = seam
        ..blendMode = BlendMode.dstIn,
    );
    c.restore();
    const dst = Rect.fromLTWH(325, 365, 384, 640);
    c.saveLayer(dst, Paint()..blendMode = BlendMode.plus);
    c.drawImageRect(
      donor,
      Offset.zero & Size(donor.width.toDouble(), donor.height.toDouble()),
      dst,
      paint,
    );
    c.drawRect(
      dst,
      Paint()
        ..shader = seam
        ..blendMode = BlendMode.dstOut,
    );
    seam.dispose();
    // 覆盖整个独立层，避免矩形边缘抗锯齿留下半透明横线。
    c.drawPaint(
      Paint()
        ..shader = mask
        ..blendMode = BlendMode.dstIn,
    );
    c.restore();
    mask.dispose();
    paint.blendMode = BlendMode.dstOver;
    final span = space == null ? 0.0 : (space.height * 3.6).clamp(0.0, 405.0);
    c.drawImageRect(
      left,
      Offset.zero & Size(left.width.toDouble(), left.height.toDouble()),
      space == null
          ? const Rect.fromLTWH(195, 205, 405, 202.5)
          : Rect.fromLTWH(
              462 - .6 * span,
              space.top - .11 * span,
              span,
              span / 2,
            ),
      paint,
    );
    c.drawImageRect(
      right,
      Offset.zero & Size(right.width.toDouble(), right.height.toDouble()),
      rightBounds,
      paint,
    );
    c.drawImageRect(
      fringe,
      Offset.zero & Size(fringe.width.toDouble(), fringe.height.toDouble()),
      const Rect.fromLTWH(478, 748, 224, 224),
      paint,
    );
  }
}
