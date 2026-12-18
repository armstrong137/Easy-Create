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
  );
  final IllustratedArtAsset asset;
  final Image donor, upper, left, right;
  static Future<FidelityOpenTrunk> load(
    IllustratedArtAsset asset,
    Future<Image> Function(String) image,
  ) async {
    final pages = await Future.wait(
      [
        'mature-open-trunk-v1',
        'mature-open-upper-v1',
        'mature-left-airy-v1',
        'mature-right-airy-v1',
      ].map(image),
      cleanUp: (page) => page.dispose(),
    );
    return FidelityOpenTrunk._(asset, pages[0], pages[1], pages[2], pages[3]);
  }

  void dispose() {
    donor.dispose();
    upper.dispose();
    left.dispose();
    right.dispose();
  }

  void draw(Canvas c) {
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
    c.drawRect(
      dst,
      Paint()
        ..shader = mask
        ..blendMode = BlendMode.dstIn,
    );
    c.restore();
    mask.dispose();
    paint.blendMode = BlendMode.dstOver;
    c.drawImageRect(
      left,
      Offset.zero & Size(left.width.toDouble(), left.height.toDouble()),
      const Rect.fromLTWH(195, 383, 405, 202.5),
      paint,
    );
    c.drawImageRect(
      right,
      Offset.zero & Size(right.width.toDouble(), right.height.toDouble()),
      const Rect.fromLTWH(535, 452, 310, 310),
      paint,
    );
  }
}
