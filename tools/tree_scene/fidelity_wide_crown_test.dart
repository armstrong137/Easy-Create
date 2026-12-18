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

    const crops = [
      ('east-canopy', 632, 224, 20),
      ('west-canopy', 212, 224, 15),
      ('mid-canopy', 421, 224, 11),
      ('top-canopy', 422, 28, 16),
    ];
    for (final (id, _, _, _) in crops) {
      final leaf = await load(id);
      expect(leaf.width / 246, greaterThanOrEqualTo(4.97));
      expect(leaf.height, leaf.width);
      final rgba = (await leaf.toByteData())!.buffer.asUint8List();
      int opacity(int x, int y) => rgba[(y * leaf.width + x) * 4 + 3];
      for (var i = 0; i < leaf.width; i++) {
        final last = leaf.width - 1;
        if (opacity(i, 0) +
                opacity(i, last) +
                opacity(0, i) +
                opacity(last, i) !=
            0) {
          fail('冠缘补绘在裁区外边界仍有颜色 $i');
        }
      }
      expect(
        opacity(leaf.width ~/ 2, leaf.height ~/ 2),
        greaterThanOrEqualTo(240),
      );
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
    // 同一镜头只撤去待测冠区，不把羊皮纸背景计入透明度。
    for (final (id, x, y, index) in crops) {
      final baseline = await IllustratedArtAsset.load(
        '$root/tree_soil.json',
        read: (path) async {
          if (!path.endsWith('tree_soil.json')) return read(path);
          final data = jsonDecode(File(path).readAsStringSync());
          for (final key in ['pages', 'readingDetail']) {
            (data[key] as List).removeWhere((p) => p['id'] == id);
          }
          return ByteData.sublistView(utf8.encode(jsonEncode(data)));
        },
        loadReadingDetail: true,
        matureLayers: layout['matureReferenceVisibleLayers'],
      );
      await baseline.prepareReadingFrames();
      try {
        for (final zoom in [0.0, 1.0]) {
          late Rect area;
          Future<Uint32List> crownPixels(IllustratedArtAsset source) async {
            final rec = PictureRecorder();
            source.drawReading(
              Canvas(rec)..scale(3),
              const Size(430, 839),
              overview: zoom,
              chapterPort: canopy.port(index),
              onlyAssigned: true,
              titles: {
                'chapter-b': '第${index + 1}章',
                'section-a': '第2节',
                'section-b': '第3节',
              },
              drawBranches: (c, ports, m) {
                area = Rect.fromLTWH(
                  m[12] + x * m[0],
                  m[13] + y * m[5],
                  246 * m[0],
                  246 * m[5],
                );
                twigs.draw(c, [index], extent: 30, pixel: 1 / m[0]);
                twigs.drawSupports(c, ports, pixel: 1 / m[0]);
              },
            );
            final pic = rec.endRecording();
            final image = await pic.toImage(1290, 2517);
            pic.dispose();
            final pixels = (await image.toByteData())!.buffer.asUint32List();
            image.dispose();
            return pixels;
          }

          final before = await crownPixels(baseline),
              after = await crownPixels(art);
          var changed = 0;
          for (var i = 0; i < before.length; i++) {
            if (before[i] == after[i]) continue;
            if (before[i] >> 24 != after[i] >> 24 ||
                !area.contains(Offset(i % 1290 + .5, i ~/ 1290 + .5))) {
              fail('$id 改变轮廓或越界 $i $area');
            }
            changed++;
          }
          expect(
            changed,
            zoom == 0 ? greaterThan(50000) : equals(0),
            reason: id,
          );
        }
      } finally {
        baseline.dispose();
      }
    }
    const dir = 'build/qa/direct-grain/tree_fidelity_candidate';
    final airy = await IllustratedArtAsset.load(
      '$dir/tree_airy.json',
      read: read,
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    addTearDown(airy.dispose);
    await airy.prepareReadingFrames();
    final fringe = await IllustratedArtAsset.load(
      '$dir/tree_fringe.json',
      read: read,
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    addTearDown(fringe.dispose);
    await fringe.prepareReadingFrames();
    final manifest = jsonDecode(
      File('$dir/tree_fringe.json').readAsStringSync(),
    );
    final tiles = manifest['readingDetail'] as List;
    final edge = tiles.last;
    final cut = tiles[tiles.length - 2]['crownCut'] as List;
    final rect = edge['rect'] as List;
    final codec = await instantiateImageCodec(
      await File('$dir/${edge['id']}.png').readAsBytes(),
    );
    final leaf = (await codec.getNextFrame()).image;
    codec.dispose();
    addTearDown(leaf.dispose);
    expect(leaf.width / rect[2], greaterThanOrEqualTo(4.97));
    final bytes = (await leaf.toByteData())!;
    int solid = 0;
    for (int i = 0; i < 7; i++) {
      for (int j = 0; j < 100; j++) {
        int sample(int axis, int extent) {
          final pos =
              cut[i][axis] + (cut[i + 1][axis] - cut[i][axis]) * j / 100;
          return ((pos - rect[axis]) * extent / rect[axis + 2]).floor();
        }

        final x = sample(0, leaf.width), y = sample(1, leaf.height);
        expect(x, inInclusiveRange(0, leaf.width - 1));
        expect(y, inInclusiveRange(0, leaf.height - 1));
        final alpha = bytes.getUint8(4 * (y * leaf.width + x) + 3);
        expect(alpha, greaterThanOrEqualTo(128));
        if (alpha >= 240) solid++;
      }
    }
    expect(solid, greaterThanOrEqualTo(690));
    final results = <String, Object>{'solid': solid};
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
          if (zoom == 0 && asset != art) {
            final x = [0.0, 272.0, 582.0][index];
            panels.drawImageRect(
              image,
              Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
              Rect.fromLTWH(x, asset == airy ? 0 : 602, 600 * w / h, 600),
              Paint()..filterQuality = FilterQuality.medium,
            );
          }
          final pixels = (await image.toByteData())!.buffer.asUint32List();
          image.dispose();
          return pixels;
        }

        final a = await render(art), b = await render(airy);
        final next = await render(fringe);
        int delta = 0, filled = 0;
        int changed = 0, opened = 0, added = 0;
        for (int i = 0; i < a.length; i++) {
          if (next[i] != b[i]) {
            delta++;
            if (b[i] >> 24 < 128 && next[i] >> 24 >= 128) filled++;
            if (zoom == 0 && next[i] >> 24 < b[i] >> 24) {
              fail('叶缘降低原有覆盖 $key $i');
            }
          }
          if (a[i] == b[i]) continue;
          changed++;
          if (a[i] >> 24 >= 128 && b[i] >> 24 < 128) opened++;
          if (a[i] >> 24 < 128 && b[i] >> 24 >= 128) added++;
        }
        if (zoom == 1) {
          expect(delta, 0, reason: key);
          expect(changed, 0, reason: key);
        } else {
          expect(opened, greaterThan(0), reason: key);
          expect(added, greaterThan(0), reason: key);
        }
        if (zoom == 0 && index < 2) expect(filled, greaterThan(0));
        results[key] = [changed, opened, added, delta, filled];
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
