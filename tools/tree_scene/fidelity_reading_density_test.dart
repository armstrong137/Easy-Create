import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/widgets.dart' show RepaintBoundary, GlobalKey;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'fidelity_canopy.dart';
import 'fidelity_twigs.dart';

void main() {
  testWidgets('三倍密度实时托枝与物理画布投影一致', (tester) async {
    const root =
        'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1290, 2796);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final layout = jsonDecode(File('$root/art_layout.json').readAsStringSync());
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    final art = (await tester.runAsync(() async {
      final a = await IllustratedArtAsset.load(
        '$root/tree_soil.json',
        read: (p) async => ByteData.sublistView(await File(p).readAsBytes()),
        loadReadingDetail: true,
        matureLayers: layout['matureReferenceVisibleLayers'],
      );
      await a.prepareReadingFrames();
      return a;
    }))!;
    addTearDown(art.dispose);
    final twigs = (await tester.runAsync(() async {
      Future<Image> load(String name) async {
        final codec = await instantiateImageCodec(
          await File('$root/$name.png').readAsBytes(),
        );
        final img = (await codec.getNextFrame()).image;
        codec.dispose();
        return img;
      }

      final page = await load('master'),
          sheet = await load('plaque-support-sheet-v1');
      final matched = await FidelityTwigs.branchBark(page, sheet);
      sheet.dispose();
      final t = FidelityTwigs(tree, page, supportSheet: matched);
      await t.prepareSupports();
      return t;
    }))!;
    addTearDown(() {
      twigs.disposeSupports();
      twigs.page.dispose();
      twigs.supportSheet!.dispose();
    });
    for (final zoom in [0.0, .5, 1.0]) {
      final matrices = <Float64List>[];
      void branches(Canvas c, Map<String, Offset> ports, Float64List m) {
        matrices.add(m);
        twigs.drawSupports(
          c,
          ports,
          pixel: 1 / m[0],
          upperRoot: tree.port(8),
          lowerRoot: tree.port(9),
        );
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: IllustratedReadingSurface(
            asset: art,
            view: FidelityReadingView.lowerPair,
            onOpen: (_) {},
            overview: zoom,
            chapterPort: tree.port(9),
            drawBranches: branches,
          ),
        ),
      );
      final rec = PictureRecorder();
      art.drawReading(
        Canvas(rec)..scale(3),
        const Size(430, 932),
        overview: zoom,
        chapterPort: tree.port(9),
        drawBranches: branches,
      );
      final pic = rec.endRecording();
      await tester.runAsync(() async {
        final a =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 3);
        final b = await pic.toImage(1290, 2796);
        final x = (await a.toByteData())!.buffer.asUint8List(),
            y = (await b.toByteData())!.buffer.asUint8List();
        a.dispose();
        b.dispose();
        pic.dispose();
        expect(x.length, 1290 * 2796 * 4);
        expect(y.length, x.length);
        for (var i = 0; i < x.length; i++) {
          if (x[i] != y[i]) fail('缩放 $zoom 物理像素 ${i ~/ 4} 的通道 ${i % 4} 不一致');
        }
      });
      expect(matrices.length, greaterThanOrEqualTo(2));
      expect(matrices.first[0], closeTo(matrices.last[0], .001));
    }
  });
}
