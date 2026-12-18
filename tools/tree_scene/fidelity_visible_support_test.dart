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
    final visible = <String, Object>{};
    for (final size in const [
      Size(360, 800),
      Size(430, 932),
      Size(900, 1280),
    ]) {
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
          if (slot != 'chapter-b') {
            expect(count, greaterThan(0), reason: '$key $slot 托枝全部遮挡');
          }
          row[slot] = count;
        }
        visible[key] = row;
      }
    }
    File('$out/support.json').writeAsStringSync(jsonEncode(visible));
  });
}
