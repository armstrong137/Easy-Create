import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../illustrated_art_asset.dart';
import 'fidelity_book_growth.dart';
import 'fidelity_canopy.dart';
import 'fidelity_twigs.dart';

/// 单次大纲会话持有图页，生长和托枝共用同一张成熟母稿。
class FidelityResources {
  FidelityResources._(this.asset, this.twigs, this.growth);

  final IllustratedArtAsset asset;
  final FidelityTwigs twigs;
  final BookGrowth growth;
  static const _root = 'assets/tree_scene/fidelity';

  static Future<ui.Image> _image(
    String name,
    void Function() checkCurrent,
  ) async {
    checkCurrent();
    final bytes = await rootBundle.load('$_root/$name.png');
    checkCurrent();
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    try {
      checkCurrent();
      final image = (await codec.getNextFrame()).image;
      try {
        checkCurrent();
        return image;
      } catch (_) {
        image.dispose();
        rethrow;
      }
    } finally {
      codec.dispose();
    }
  }

  static Future<FidelityResources> load({bool Function()? keepLoading}) async {
    void checkCurrent() {
      if (keepLoading?.call() == false) {
        throw StateError('大纲页面已退出');
      }
    }

    checkCurrent();
    final layout = jsonDecode(
      await rootBundle.loadString('$_root/art_layout.json'),
    );
    checkCurrent();
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    final asset = await IllustratedArtAsset.load(
      '$_root/tree_soil.json',
      keepLoading: keepLoading,
      readingBottomInset: 68,
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    ui.Image? master, support;
    FidelityTwigs? twigs;
    BookGrowth? growth;
    try {
      checkCurrent();
      await asset.prepareReadingFrames();
      checkCurrent();
      master = await _image('master', checkCurrent);
      checkCurrent();
      final sheet = await _image('plaque-support-sheet-v1', checkCurrent);
      try {
        checkCurrent();
        support = await FidelityTwigs.branchBark(master, sheet);
      } finally {
        sheet.dispose();
      }
      checkCurrent();
      twigs = FidelityTwigs(tree, master, supportSheet: support);
      await twigs.prepareSupports(lighting: asset.usesWideChapters);
      checkCurrent();
      growth = await BookGrowth.load(
        _root,
        (name) => _image(name, checkCurrent),
        master,
      );
      checkCurrent();
      return FidelityResources._(asset, twigs, growth);
    } catch (_) {
      growth?.dispose();
      twigs?.disposeSupports();
      support?.dispose();
      master?.dispose();
      asset.dispose();
      rethrow;
    }
  }

  void dispose() {
    growth.dispose();
    twigs.disposeSupports();
    twigs.supportSheet?.dispose();
    twigs.page.dispose();
    asset.dispose();
  }
}

class FidelityParchment extends CustomPainter {
  FidelityParchment(this.asset, this.dpr);
  final IllustratedArtAsset asset;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) =>
      asset.drawParchment(canvas, size, dpr);

  @override
  bool shouldRepaint(FidelityParchment old) =>
      old.asset != asset || old.dpr != dpr;

  @override
  bool hitTest(Offset position) => false;
}
