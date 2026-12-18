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
  test('批准承托与高清双章留白对照', () async {
    const root =
        'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    const fringe = bool.fromEnvironment('FRINGE_STUDY');
    const out = fringe ? 'build/qa/composition-fringe' : 'build/qa/composition';
    Directory(out).createSync(recursive: true);
    Future<ByteData> read(String key) async =>
        ByteData.sublistView(await File(key).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    final layout = jsonDecode(File('$root/art_layout.json').readAsStringSync());
    const scene = fringe
        ? 'build/qa/direct-grain/tree_fidelity_candidate/tree_fringe.json'
        : '$root/tree_soil.json';
    final art = await IllustratedArtAsset.load(
      scene,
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
    final board = PictureRecorder();
    final panels = Canvas(board)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final codec = await instantiateImageCodec(
      await File(
        'assets/source/magic_tree/references/章节目枝直接承托效果图.png',
      ).readAsBytes(),
    );
    final ref = (await codec.getNextFrame()).image;
    codec.dispose();
    addTearDown(ref.dispose);
    void panel(Image im, double x) {
      final width = 360.0;
      final h = width * im.height / im.width;
      panels.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromLTWH(x, (710 - h) / 2, width, h),
        Paint()..filterQuality = FilterQuality.medium,
      );
    }

    panel(ref, 0);
    final rows = <String, Object>{};
    final manifest = jsonDecode(await File(scene).readAsString());
    for (final size in const [
      Size(360, 800),
      Size(430, 839),
      Size(430, 932),
      Size(900, 1280),
    ]) {
      for (final study in [false, true]) {
        final rec = PictureRecorder();
        final paths = <String, Path>{};
        final boxes = art.drawReading(
          Canvas(rec)..scale(3),
          size,
          supportStudy: study,
          paperPaths: paths,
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
          final b = e.value;
          if (e.key.startsWith('chapter')) {
            final plaque = (manifest['plaques'] as List).singleWhere(
              (p) => p['id'] == e.key,
            );
            final width =
                b.frame.width *
                plaque['readingRingWidth'] /
                plaque['readingBounds'][2];
            expect(
              width,
              closeTo(
                study ? 108.0 : (size.width * .42).clamp(0.0, 180.0),
                .01,
              ),
            );
            expect(
              plaque['readingRingWidth'] * 5,
              greaterThanOrEqualTo(width * 3),
            );
          }
          rows['$size-$study-${e.key}'] = [
            b.frame.left,
            b.frame.top,
            b.frame.width,
            b.frame.height,
            b.paper.height,
            b.fontSize,
          ];
          expect(b.paper.height, greaterThanOrEqualTo(120));
          expect(b.fontSize, e.key.startsWith('chapter') ? 28 : 19);
          expect(paths[e.key]!.contains(b.paper.center), isTrue);
          expect(b.frame.top, greaterThanOrEqualTo(63.99));
          expect(b.frame.bottom, lessThanOrEqualTo(size.height - 63.99));
          expect(b.frame.left, greaterThanOrEqualTo(0));
          expect(b.frame.right, lessThanOrEqualTo(size.width));
          for (final other in boxes.entries) {
            if (other.key != e.key) {
              expect(other.value.frame.overlaps(b.frame), isFalse);
            }
          }
        }
        final pic = rec.endRecording();
        {
          final im = await pic.toImage(
            (size.width * 3).round(),
            (size.height * 3).round(),
          );
          if (size.height == 839) {
            panel(im, study ? 728 : 364);
            if (study) {
              final crop = PictureRecorder();
              Canvas(crop)
                ..drawColor(const Color(0xfff5ead0), BlendMode.src)
                ..drawImage(im, const Offset(-720, -1510), Paint());
              final view = crop.endRecording();
              final image = await view.toImage(570, 580);
              await File('$out/joint.png').writeAsBytes(
                (await image.toByteData(
                  format: ImageByteFormat.png,
                ))!.buffer.asUint8List(),
              );
              image.dispose();
              view.dispose();
              final paper = boxes['section-b']!.paper;
              final data = (await im.toByteData())!;
              int wood = 0;
              for (int y = -90; y <= 90; y++) {
                for (int x = -45; x < 0; x++) {
                  final i =
                      4 *
                      ((paper.center.dy * 3).round() * im.width +
                          y * im.width +
                          (paper.left * 3).round() +
                          x);
                  if (data.getUint8(i + 3) >= 240 &&
                      data.getUint8(i + 1) < 100) {
                    wood++;
                  }
                }
              }
              expect(wood, greaterThan(2000), reason: '下节框左缘被接枝遮罩擦除');
            }
          }
          im.dispose();
        }
        pic.dispose();
      }
    }
    await File('$out/rows.json').writeAsString(jsonEncode(rows));
    final pic = board.endRecording();
    final im = await pic.toImage(1088, 710);
    await File('$out/board.png').writeAsBytes(
      (await im.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List(),
    );
    pic.dispose();
    im.dispose();
  });
}
