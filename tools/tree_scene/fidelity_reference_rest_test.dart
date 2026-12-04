import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('三龄清单在竖屏和横屏共用投影地线', () async {
    for (final (age, ground) in [
      ('seedling', 1178),
      ('middle', 1336),
      ('mature', 1325),
    ]) {
      final asset = await IllustratedArtAsset.load(
        'build/qa/fidelity-reference-layered/$age/tree_art.json',
        read: (key) async =>
            ByteData.sublistView(await File(key).readAsBytes()),
      );
      try {
        for (final viewport in [
          const ui.Size(430, 932),
          const ui.Size(932, 430),
        ]) {
          final scale = math.min(
            viewport.width / asset.canvas.width,
            viewport.height / asset.canvas.height,
          );
          final referenceScale = math.min(
            viewport.width / 1088,
            viewport.height / 1446,
          );
          expect(
            asset.overviewTop(viewport, scale) + ground * scale,
            closeTo(viewport.height / 2 + (1325 - 723) * referenceScale, 1e-8),
          );
        }
      } finally {
        asset.dispose();
      }
    }
  });
  for (final age in ['mature', 'middle']) {
    test('$age 四层在原尺寸与三种取景下和母稿对照', () async {
      final dir = 'build/qa/fidelity-reference-layered/$age';
      final loaded = <String>[];
      final art = await IllustratedArtAsset.load(
        '$dir/tree_art.json',
        read: (key) async {
          loaded.add(Uri.parse(key).pathSegments.last);
          return ByteData.sublistView(await File(key).readAsBytes());
        },
      );
      final codec = await ui.instantiateImageCodec(
        await File('$dir/master.png').readAsBytes(),
      );
      final master = (await codec.getNextFrame()).image;
      codec.dispose();
      final results = <String>[];
      try {
        expect(
          loaded,
          containsAll([
            'rear-crown.png',
            'left-middle-crown.png',
            'right-front-crown.png',
            'shared-wood-and-foliage.png',
          ]),
        );
        expect(loaded, isNot(contains('master.png')));
        for (final (name, size, dpr, view) in [
          ('原生', art.canvas, 1, null),
          ('全景', const ui.Size(360, 800), 3, null),
          ('近景', const ui.Size(430, 932), 3, FidelityReadingView.lowerPair),
          ('宽屏近景', const ui.Size(900, 1280), 3, FidelityReadingView.lowerPair),
        ]) {
          for (final bg in [0xff000000, 0xffffffff, 0xfff5ead0]) {
            Future<Uint8List> capture(ui.Image? source) async {
              final recorder = ui.PictureRecorder();
              final canvas = ui.Canvas(recorder)..scale(dpr.toDouble());
              canvas.drawColor(ui.Color(bg), ui.BlendMode.src);
              art.drawComparison(canvas, size, view: view, master: source);
              final picture = recorder.endRecording();
              final image = await picture.toImage(
                (size.width * dpr).round(),
                (size.height * dpr).round(),
              );
              final bytes = await image.toByteData();
              image.dispose();
              picture.dispose();
              return bytes!.buffer.asUint8List();
            }

            final a = await capture(master);
            final b = await capture(null);
            var count = 0;
            for (var i = 0; i < a.length; i += 4) {
              if (a[i] != b[i] ||
                  a[i + 1] != b[i + 1] ||
                  a[i + 2] != b[i + 2] ||
                  a[i + 3] != b[i + 3])
                count++;
            }
            results.add('$name ${bg.toRadixString(16)} 差异像素 $count');
            expect(count, 0, reason: results.last);
          }
        }
        await File('$dir/原位三底实渲对照.txt').writeAsString(results.join('\n'));
      } finally {
        master.dispose();
        art.dispose();
      }
    });
  }
}
