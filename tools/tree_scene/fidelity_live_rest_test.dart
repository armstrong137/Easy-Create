import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('独立包实际阅读镜头缩到全景后与同矩阵母稿一致', () async {
    const root =
        'build/qa/fidelity-execution-baseline/live-review/project/tree_fidelity_candidate';
    final asset = await IllustratedArtAsset.load(
      '$root/tree_soil.json',
      read: (key) async => ByteData.sublistView(await File(key).readAsBytes()),
      loadReadingDetail: true,
    );
    addTearDown(asset.dispose);
    await asset.prepareReadingFrames();
    final codec = await instantiateImageCodec(
      await File('$root/master.png').readAsBytes(),
    );
    final tree = (await codec.getNextFrame()).image;
    final contact = await instantiateImageCodec(
      await File('$root/ground-contact.png').readAsBytes(),
    );
    final shadow = (await contact.getNextFrame()).image;
    contact.dispose();
    final base = PictureRecorder();
    Canvas(base)
      ..drawImage(shadow, const Offset(0, 1278), Paint())
      ..drawImage(tree, Offset.zero, Paint());
    final composite = base.endRecording();
    final master = await composite.toImage(tree.width, tree.height);
    composite.dispose();
    shadow.dispose();
    tree.dispose();
    codec.dispose();
    addTearDown(master.dispose);
    final report = <String, int>{};
    for (final size in [
      const Size(430, 932),
      const Size(360, 800),
      const Size(900, 1280),
    ]) {
      for (final dpr in [3, 1]) {
        final key = '${size.width.toInt()}-dpr$dpr';
        Future<Uint8List> capture(String mode, [double overview = 1]) async {
          final rec = PictureRecorder();
          final canvas = Canvas(rec)..scale(dpr.toDouble());
          asset.drawReading(
            canvas,
            size,
            onlyAssigned: true,
            overview: overview,
            devicePixelRatio: dpr.toDouble(),
            showDetail: mode != 'layers',
            drawCurrentTree: mode == 'master'
                ? (
                    age: 1.0,
                    ports: const <String, Offset>{},
                    draw: (Canvas target) => target.drawImage(
                      master,
                      Offset.zero,
                      Paint()..filterQuality = FilterQuality.high,
                    ),
                  )
                : null,
          );
          final picture = rec.endRecording();
          final image = await picture.toImage(
            (size.width * dpr).round(),
            (size.height * dpr).round(),
          );
          picture.dispose();
          if (key == '430-dpr3' && overview == 1) {
            final png = await image.toByteData(format: ImageByteFormat.png);
            await File(
              'build/qa/rest-$mode.png',
            ).writeAsBytes(png!.buffer.asUint8List());
          }
          final rgba = await image.toByteData();
          image.dispose();
          return rgba!.buffer.asUint8List();
        }

        if (key == '430-dpr3') {
          // 预乘混合后每个通道应含有母稿的加权份额，剩余份额最多来自全白补绘。
          for (final t in [.25, .5, .75]) {
            final source = await capture('master', t);
            final mixed = await capture('live', t);
            final weight = (255 * t).round();
            var outside = 0, changed = 0;
            for (var i = 0; i < source.length; i++) {
              final minimum = (source[i] * weight / 255).round();
              if (mixed[i] < minimum - 2 ||
                  mixed[i] > minimum + 255 - weight + 2) {
                outside++;
              }
              if ((mixed[i] - source[i]).abs() > 2) changed++;
            }
            expect(outside, 0, reason: '镜头 $t 的通道超出预乘混合范围');
            expect(changed, greaterThan(0), reason: '镜头 $t 丢失近景补绘');
          }
        }
        final a = await capture('master');
        for (final mode in ['layers', 'live']) {
          final b = await capture(mode);
          var changed = 0;
          for (var i = 0; i < a.length; i += 4) {
            if (a[i] != b[i] ||
                a[i + 1] != b[i + 1] ||
                a[i + 2] != b[i + 2] ||
                a[i + 3] != b[i + 3]) {
              changed++;
            }
          }
          report['$key-$mode'] = changed;
        }
      }
    }
    await File('build/qa/live-rest.json').writeAsString(jsonEncode(report));
    expect(report.values, everyElement(0), reason: report.toString());
  });
}
