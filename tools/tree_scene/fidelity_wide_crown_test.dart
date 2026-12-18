import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_canopy.dart';
import 'fidelity_twigs.dart';

void main() {
  test('高清阅读双冠疏枝与原冠同镜头实绘', () async {
    const root =
        'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    const out = 'build/qa/wide-crown';
    Directory(out).createSync(recursive: true);
    Future<ByteData> read(String key) async =>
        ByteData.sublistView(await File(key).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    final layout = jsonDecode(File('$root/art_layout.json').readAsStringSync());
    final art = await IllustratedArtAsset.load(
      '$root/tree_soil.json',
      read: read,
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    addTearDown(art.dispose);
    expect(art.usesWideChapters, isTrue);
    await art.prepareReadingFrames();
    Future<Image> load(String id) async {
      final path = id.endsWith('.png') ? id : '$id.png';
      final codec = await instantiateImageCodec(
        await File('$root/$path').readAsBytes(),
      );
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(img.dispose);
      return img;
    }

    final tree = await load('master');
    final canopy = FidelityCanopy(layout['matureChapterAddress']);
    final matched = await FidelityTwigs.branchBark(
      tree,
      await load('plaque-support-sheet-v1'),
    );
    addTearDown(matched.dispose);
    final twigs = FidelityTwigs(canopy, tree, supportSheet: matched);
    addTearDown(twigs.disposeSupports);
    await twigs.prepareSupports();
    const dir = 'build/qa/direct-grain/tree_fidelity_candidate';
    final airy = await IllustratedArtAsset.load(
      '$dir/tree_airy.json',
      read: read,
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    addTearDown(airy.dispose);
    await airy.prepareReadingFrames();
    final results = <String, Object>{};
    final board = PictureRecorder();
    final panels = Canvas(board)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    for (final (index, size) in const [
      Size(360, 800),
      Size(430, 839),
      Size(900, 1280),
    ].indexed) {
      for (final zoom in [0.0, .5, 1.0]) {
        final key = '${size.width.toInt()}-$zoom';
        final dpr = zoom == 0 ? 3 : 1;
        final w = size.width.toInt() * dpr, h = size.height.toInt() * dpr;
        final windows = <String, Rect>{};
        Future<Uint32List> render(IllustratedArtAsset asset) async {
          final rec = PictureRecorder();
          final c = Canvas(rec)..scale(dpr.toDouble());
          final boxes = asset.drawReading(
            c,
            size,
            overview: zoom,
            chapterPort: canopy.port(9),
            drawBranches: (c, ports, m) => twigs.drawSupports(
              c,
              ports,
              pixel: 1 / m[0],
              lowerRoot: canopy.port(9),
              upperRoot: canopy.port(8),
              active: const {'chapter-b', 'section-b'},
            ),
            titles: const {
              'chapter-a': '第九章',
              'chapter-b': '第十章',
              'section-a': '第一节',
              'section-b': '第二节',
            },
            activePlaques: const {'chapter-b', 'section-b'},
          );
          expect(boxes.length, 4);
          for (final e in boxes.entries) {
            expect(
              windows.putIfAbsent(e.key, () => e.value.paper),
              e.value.paper,
            );
          }
          final pic = rec.endRecording();
          final image = await pic.toImage(w, h);
          pic.dispose();
          if (zoom == 0 && index == 1 && asset == art) {
            await File('$out/phone.png').writeAsBytes(
              (await image.toByteData(
                format: ImageByteFormat.png,
              ))!.buffer.asUint8List(),
            );
          }
          if (zoom == 0) {
            final x = [0.0, 272.0, 582.0][index];
            panels.drawImageRect(
              image,
              Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
              Rect.fromLTWH(x, asset == art ? 0 : 602, 600 * w / h, 600),
              Paint()..filterQuality = FilterQuality.medium,
            );
          }
          final pixels = (await image.toByteData())!.buffer.asUint32List();
          image.dispose();
          return pixels;
        }

        final a = await render(art), b = await render(airy);
        int changed = 0, opened = 0, added = 0;
        for (int i = 0; i < a.length; i++) {
          if (a[i] == b[i]) continue;
          changed++;
          if (a[i] >> 24 >= 128 && b[i] >> 24 < 128) opened++;
          if (a[i] >> 24 < 128 && b[i] >> 24 >= 128) added++;
        }
        if (zoom == 1) {
          expect(changed, 0, reason: key);
        } else {
          expect(opened, greaterThan(0), reason: key);
          expect(added, greaterThan(0), reason: key);
        }
        results[key] = [changed, opened, added];
      }
    }
    final pic = board.endRecording();
    final image = await pic.toImage(1004, 1202);
    await File('$out/board.png').writeAsBytes(
      (await image.toByteData(
        format: ImageByteFormat.png,
      ))!.buffer.asUint8List(),
    );
    image.dispose();
    pic.dispose();
    await File('$out/report.json').writeAsString(jsonEncode(results));
  });
}
