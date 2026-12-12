import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('幼苗原尺寸和三种屏幕直接采样完整源稿，保留低透明度叶缘', () async {
    const root = 'build/qa/seed-rest';
    final export = await Process.run('node', [
      'tools/tree_scene/scripts/export-fidelity-reference-candidate.mjs',
      root,
      '--layered',
    ]);
    expect(export.exitCode, 0, reason: export.stderr.toString());
    final asset = await IllustratedArtAsset.load(
      '$root/seedling/tree_art.json',
      read: (key) async => ByteData.sublistView(await File(key).readAsBytes()),
    );
    addTearDown(asset.dispose);
    final codec = await instantiateImageCodec(
      await File(
        'assets/source/magic_tree/fidelity_v1/raw/seedling-short-root-candidate-v1.png',
      ).readAsBytes(),
    );
    final source = (await codec.getNextFrame()).image;
    codec.dispose();
    addTearDown(source.dispose);
    const ratio = 810 / 1222;
    final frame = Rect.fromLTWH(
      627 - 523.5 * ratio,
      1178 - 1316 * ratio,
      1086 * ratio,
      1448 * ratio,
    );
    final results = <String, int>{};
    for (final size in [
      const Size(1086, 1448),
      const Size(360, 744),
      const Size(430, 932),
      const Size(900, 1280),
    ]) {
      final native = size.width == 1086;
      final dpr = native ? 1 : 3;
      final scale = math.min(size.width, size.height) / 1254;
      Future<ByteData> render(bool reference) async {
        final rec = PictureRecorder();
        final c = Canvas(rec);
        if (native) {
          if (!reference) {
            c.scale(1 / ratio);
            c.translate(-frame.left, -frame.top);
          }
        } else {
          c.scale(dpr.toDouble());
          c.translate(
            (size.width - 1254 * scale) / 2,
            asset.overviewTop(size, scale),
          );
          c.scale(scale);
        }
        if (reference) {
          if (!native) {
            c.translate(frame.left, frame.top);
            c.scale(ratio);
          }
          c.drawImage(
            source,
            Offset.zero,
            Paint()..filterQuality = FilterQuality.high,
          );
        } else {
          asset.draw(c);
        }
        final picture = rec.endRecording();
        final image = await picture.toImage(
          (size.width * dpr).round(),
          (size.height * dpr).round(),
        );
        picture.dispose();
        final raw = await image.toByteData();
        final png = await image.toByteData(format: ImageByteFormat.png);
        await File(
          '$root/${size.width.toInt()}-${reference ? "master" : "actual"}.png',
        ).writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
        return raw!;
      }

      final a = await render(true), b = await render(false);
      var count = 0;
      for (var i = 0; i < a.lengthInBytes; i += 4) {
        if (a.getUint32(i) != b.getUint32(i)) {
          count++;
        }
      }
      results['$size DPR$dpr'] = count;
    }
    expect(results.values, everyElement(0), reason: results.toString());
  });
}
