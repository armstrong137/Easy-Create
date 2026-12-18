import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_canopy.dart';
import 'fidelity_book_growth.dart';
import 'fidelity_growth.dart';
import 'fidelity_late.dart';
import 'fidelity_sapling.dart';
import 'fidelity_twigs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('高清章框在目标视口保持纸窗、框宽、源像素预算和真实挂点', () async {
    final export = await Process.run('node', [
      'tools/tree_scene/scripts/export-fidelity-reference-candidate.mjs',
      'build/qa/wide-chapters',
      '--branch-view',
      '--wide-chapters',
      '--layered',
      '--ground-contact',
    ]);
    expect(export.exitCode, 0, reason: export.stderr.toString());
    const dir = 'build/qa/wide-chapters/mature';
    const raw = 'assets/source/magic_tree/fidelity_v1';
    final art = jsonDecode(File('$dir/tree_art.json').readAsStringSync());
    final layout = jsonDecode(File('$raw/art_layout.json').readAsStringSync());
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    Future<ByteData> read(String p) async =>
        ByteData.sublistView(await File(p).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    final asset = await IllustratedArtAsset.load(
      '$dir/tree_art.json',
      read: read,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    addTearDown(asset.dispose);
    Future<Image> image(String p) async {
      final codec = await instantiateImageCodec(File(p).readAsBytesSync());
      final page = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(page.dispose);
      return page;
    }

    final twigs = FidelityTwigs(
      tree,
      await image('$dir/master.png'),
      supportSheet: await image('$raw/raw/plaque-support-sheet-v1.png'),
    );
    addTearDown(twigs.disposeSupports);
    await twigs.prepareSupports();
    Future<Uint8List> longTitle(String title) async {
      final recorder = PictureRecorder();
      asset.drawReading(
        Canvas(recorder),
        const Size(430, 932),
        chapterPort: tree.port(4),
        titles: {'chapter-b': title},
        onlyAssigned: true,
      );
      final pic = recorder.endRecording();
      final page = await pic.toImage(430, 932);
      pic.dispose();
      final data = (await page.toByteData())!;
      page.dispose();
      return data.buffer.asUint8List();
    }

    final original = await longTitle('春江花月夜山水长卷甲');
    expect(listEquals(original, await longTitle('春江花月夜山水长卷乙')), isTrue);
    expect(listEquals(original, await longTitle('秋江花月夜山水长卷甲')), isFalse);
    dynamic data(String name) =>
        jsonDecode(File('$raw/$name.json').readAsStringSync());
    final ages = data('current_age_ports')['ages'];
    List<Offset> points(int i) => [
      for (final p in ages[i]['points'])
        Offset(p[0].toDouble(), p[1].toDouble() - (i == 1 ? 11 : 0)),
    ];
    final growth = BookGrowth(
      LateGrowth(
        SaplingGrowth(
          SeedlingBridge(points(0), points(1)),
          data('sapling_sections'),
        ),
        data('late_sections'),
      ),
      await image('$raw/${ages[0]['source']}'),
      await image('$raw/${ages[1]['source']}'),
      await image('$raw/raw/young-low-right-bough-v1.png'),
      await image('$dir/master.png'),
      await image('$dir/ground-contact.png'),
    );
    final rows = <List<Object>>[];
    for (final size in [
      const Size(360, 800),
      const Size(430, 932),
      const Size(900, 1280),
    ]) {
      final rec = PictureRecorder();
      final paths = <String, Path>{};
      final boxes = asset.drawReading(
        Canvas(rec)
          ..scale(3)
          ..drawColor(const Color(0xfff5ead0), BlendMode.src),
        size,
        chapterPort: tree.port(4),
        paperPaths: paths,
        titles: {
          'chapter-a': '第四章',
          'chapter-b': '第五章',
          'section-a': '第一节',
          'section-b': '第二节',
        },
        activePlaques: {'chapter-b', 'section-b'},
        drawBranches: (c, ports, _) {
          final delta = ports['chapter-b']! - tree.port(4);
          expect(delta.dy.abs(), lessThan(.001));
          if (size.width == 900) {
            expect(delta.dx, lessThan(-50));
          } else {
            expect(delta.dx.abs(), lessThan(.001));
          }
          twigs.drawSupports(
            c,
            ports,
            active: const {'chapter-b', 'section-b'},
            upperRoot: tree.port(3),
            lowerRoot: tree.port(4),
          );
        },
      );
      final pic = rec.endRecording();
      final img = await pic.toImage(
        (size.width * 3).round(),
        (size.height * 3).round(),
      );
      pic.dispose();
      await File('build/qa/wide-${size.width.toInt()}.png').writeAsBytes(
        (await img.toByteData(
          format: ImageByteFormat.png,
        ))!.buffer.asUint8List(),
      );
      img.dispose();
      expect(boxes, hasLength(4));
      for (final age in [.18, .3, .55, .7, .9, .95, .999, 1.0]) {
        final young = growth.reading(age);
        final blend = ((age - .9) * 10).clamp(0.0, 1.0);
        final pose = asset.matureSeats(young, blend);
        final recorder = PictureRecorder();
        final current = asset.drawReading(
          Canvas(recorder)..drawColor(const Color(0xfff5ead0), BlendMode.src),
          size,
          drawCurrentTree: pose,
          drawBranches: (c, ports, _) => twigs.drawSupports(
            c,
            ports,
            upperRoot: tree.port(3),
            lowerRoot: tree.port(4),
            attachment: blend,
            growingRoots: young.ports,
          ),
          chapterPort: Offset.lerp(
            pose.ports['chapter-b'],
            tree.port(4),
            blend,
          ),
        );
        final picture = recorder.endRecording();
        if (size.width == 430) {
          final page = await picture.toImage(430, 932);
          await File('build/qa/wide-age-$age.png').writeAsBytes(
            (await page.toByteData(
              format: ImageByteFormat.png,
            ))!.buffer.asUint8List(),
          );
          page.dispose();
        }
        picture.dispose();
        expect(current.keys, unorderedEquals(boxes.keys), reason: '$size $age');
        for (final e in boxes.entries) {
          expect(
            (current[e.key]!.paper.center - e.value.paper.center).distance,
            lessThan(.001),
            reason: '$size $age ${e.key}',
          );
        }
      }
      for (final p in art['plaques']) {
        final id = p['id'] as String;
        final box = boxes[id]!;
        expect(box.frame.left, greaterThanOrEqualTo(0));
        expect(box.frame.right, lessThanOrEqualTo(size.width));
        expect(box.frame.top, greaterThanOrEqualTo(63.99));
        expect(box.frame.bottom, lessThanOrEqualTo(size.height - 63.99));
        expect(box.paper.height, greaterThanOrEqualTo(120));
        expect(box.fontSize, greaterThanOrEqualTo(18));
        expect(paths[id]!.contains(box.paper.center), isTrue);
        for (final other in boxes.entries) {
          if (other.key != id) {
            expect(other.value.frame.overlaps(box.paper), isFalse);
          }
        }
        if (id.startsWith('chapter')) {
          expect(box.fontSize, 28);
          final width =
              box.frame.width * p['readingRingWidth'] / p['readingBounds'][2];
          expect(
            width,
            closeTo(math.min(size.width * .42, 180), .01),
            reason: id,
          );
          expect(p['readingRingWidth'] * 5, greaterThanOrEqualTo(width * 3));
          rows.add([
            size.width,
            id,
            width,
            box.paper.height,
            p['readingRingWidth'] * 5,
          ]);
        }
      }
    }
    File('build/qa/wide-widths.json').writeAsStringSync(jsonEncode(rows));
  });
}
