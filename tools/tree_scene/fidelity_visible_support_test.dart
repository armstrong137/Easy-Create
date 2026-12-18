import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_canopy.dart';
import 'fidelity_twigs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('四牌遮挡后的接枝可见量', () async {
    const root =
        'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    const out = 'build/qa/wide-rest';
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
    final twigs = FidelityTwigs(
      canopy,
      tree,
      supportSheet: await load('plaque-support-sheet-v1'),
    );
    // 保留四席、镜头和框体，逐条撤去托枝，只计最终画面可见的贡献。
    final pan = <String, Object>{};
    var failed = 0;
    final visible = <String, Object>{};
    for (final size in const [
      Size(360, 800),
      Size(430, 932),
      Size(900, 1280),
    ]) {
      // 相邻章节双向移镜，每段含起止帧。使用真实席位重新计算屏幕命中。
      var clipped = 0, worst = 0.0;
      for (var from = 1; from <= 29; from++) {
        for (final to in [
          from - 1,
          from + 1,
          if (from == 28 || from == 29) from,
        ]) {
          if (to < 1 || to > 29) continue;
          final deep = to >= 10;
          final start = from == to
              ? Offset.lerp(canopy.port(28), canopy.port(29), .45)!
              : canopy.port(from);
          for (var tick = 0; tick <= 8; tick++) {
            final rec = PictureRecorder();
            final paths = <String, Path>{};
            final c = Canvas(rec);
            final capture =
                size.width == 430 &&
                ((from == 4 && to == 3) || (from == 9 && to == 10)) &&
                tick % 4 == 0;
            if (capture) art.drawParchment(c, size, 1);
            final seats = art.drawReading(
              c,
              size,
              chapterPort: canopy.port(to),
              onlyAssigned: true,
              titles: {
                if (!deep) 'chapter-a': '第$to章',
                'chapter-b': '第${to + 1}章',
                'section-a': '第一节',
                'section-b': '第二节',
              },
              cameraPort: Offset.lerp(start, canopy.port(to), tick / 8),
              drawBranches: (c, ports, matrix) {
                if (deep) {
                  expect(
                    (ports['chapter-b']! - canopy.port(to)).distance,
                    lessThan(.001),
                  );
                  twigs.draw(c, [to], extent: 30, pixel: 1 / matrix[0]);
                  twigs.drawSupports(c, ports);
                  return;
                }
                twigs.drawSupports(
                  c,
                  ports,
                  upperRoot: canopy.port(to - 1),
                  lowerRoot: canopy.port(to),
                );
              },
              paperPaths: paths,
            );
            final picture = rec.endRecording();
            if (capture) {
              final image = await picture.toImage(
                size.width.toInt(),
                size.height.toInt(),
              );
              final png = await image.toByteData(format: ImageByteFormat.png);
              File(
                deep ? '$out/pan-deep-$tick.png' : '$out/pan-$tick.png',
              ).writeAsBytesSync(png!.buffer.asUint8List());
              image.dispose();
            }
            picture.dispose();
            expect(seats, hasLength(deep ? 3 : 4));
            var overflow = 0.0;
            for (final e in seats.entries) {
              final r = e.value.frame;
              overflow = [
                overflow,
                -r.left,
                r.right - size.width,
                64 - r.top,
                r.bottom - size.height + 64,
              ].reduce(math.max);
              expect(paths[e.key]!.contains(e.value.paper.center), isTrue);
            }
            if (overflow > .01) clipped++;
            worst = math.max(worst, overflow);
          }
        }
      }
      pan[size.width.toString()] = {'clipped': clipped, 'maxOverflow': worst};
      failed += clipped;
      for (final index in [1, 4, 9]) {
        final key = '${size.width.toInt()}-${index + 1}';
        final row = <String, Object>{};
        Future<Uint32List> capture(String? omit) async {
          final rec = PictureRecorder();
          final c = Canvas(rec);
          art.drawParchment(c, size, 1);
          art.drawReading(
            c,
            size,
            chapterPort: canopy.port(index),
            titles: {
              'chapter-a': '第$index章',
              'chapter-b': '第${index + 1}章',
              'section-a': '第一节',
              'section-b': '第二节',
            },
            activePlaques: {'chapter-b', 'section-b'},
            drawBranches: (canvas, ports, m) {
              final root = canopy.port(index);
              final delta =
                  (ports['chapter-a']! - canopy.port(index - 1)) * m[5];
              row['upper'] = [delta.dx, delta.dy];
              row['drop'] = (ports['chapter-b']!.dy - root.dy) * m[5];
              twigs.drawSupports(
                canvas,
                ports,
                upperRoot: canopy.port(index - 1),
                lowerRoot: root,
                progress: {?omit: 0},
              );
            },
          );
          final picture = rec.endRecording();
          final image = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          picture.dispose();
          if (omit == null) {
            final png = await image.toByteData(format: ImageByteFormat.png);
            File(
              '$out/support-$key.png',
            ).writeAsBytesSync(png!.buffer.asUint8List());
          }
          final pixels = (await image.toByteData())!.buffer.asUint32List();
          image.dispose();
          return pixels;
        }

        final full = await capture(null);
        for (final slot in [
          'chapter-a',
          'chapter-b',
          'section-a',
          'section-b',
        ]) {
          final other = await capture(slot);
          var count = 0;
          for (var i = 0; i < full.length; i++) {
            if (full[i] == other[i]) continue;
            for (final shift in [0, 8, 16]) {
              if ((((full[i] >> shift) & 255) - ((other[i] >> shift) & 255))
                      .abs() >
                  8) {
                count++;
                break;
              }
            }
          }
          expect(count, greaterThan(0), reason: '$key $slot 托枝全部遮挡');
          row[slot] = count;
        }
        visible[key] = row;
      }
    }
    File('$out/pan.json').writeAsStringSync(jsonEncode(pan));
    expect(failed, 0, reason: pan.toString());
    File('$out/support.json').writeAsStringSync(jsonEncode(visible));
  });
}
