import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('成熟左冠原位疏枝搭接', () async {
    const root =
        'build/qa/fidelity-execution-baseline/paired-review/project/tree_fidelity_candidate';
    Future<Image> load(String path) async {
      final codec = await instantiateImageCodec(await File(path).readAsBytes());
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(image.dispose);
      return image;
    }

    final master = await load('$root/master.png');
    final airy = await load(
      'assets/source/magic_tree/fidelity_v1/raw/mature-left-airy-v1.png',
    );
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final cut = Path()
      ..addPolygon(const [
        Offset(165, 560),
        Offset(188, 587),
        Offset(183, 603),
        Offset(190, 618),
        Offset(178, 639),
        Offset(191, 655),
        Offset(207, 672),
        Offset(226, 679),
        Offset(253, 683),
        Offset(278, 696),
        Offset(301, 691),
        Offset(322, 687),
        Offset(355, 692),
        Offset(416, 677),
        Offset(424, 653),
        Offset(415, 615),
        Offset(376, 579),
        Offset(345, 570),
        Offset(327, 585),
        Offset(313, 590),
        Offset(306, 596),
        Offset(310, 601),
        Offset(296, 608),
        Offset(286, 603),
        Offset(280, 613),
        Offset(269, 618),
        Offset(263, 612),
        Offset(255, 613),
        Offset(251, 604),
        Offset(245, 612),
        Offset(229, 608),
        Offset(225, 599),
        Offset(211, 599),
        Offset(219, 591),
        Offset(204, 577),
        Offset(191, 551),
      ], true);
    c.save();
    c.clipPath(
      cut
        ..fillType = PathFillType.evenOdd
        ..addRect(const Rect.fromLTWH(0, 0, 1088, 1445)),
    );
    c.drawImage(master, Offset.zero, Paint());
    c.restore();
    c.drawImageRect(
      airy,
      Rect.fromLTWH(0, 0, airy.width.toDouble(), airy.height.toDouble()),
      Rect.fromLTWH(53, 525, 370, 370 * airy.height / airy.width),
      Paint()..filterQuality = FilterQuality.high,
    );
    c.save();
    c.clipPath(
      Path()..addPolygon(const [
        Offset(215, 675),
        Offset(250, 687),
        Offset(265, 697),
        Offset(288, 701),
        Offset(310, 691),
        Offset(360, 692),
        Offset(360, 765),
        Offset(215, 765),
      ], true),
    );
    c.drawImage(master, Offset.zero, Paint());
    c.restore();
    final pic = rec.endRecording();
    final image = await pic.toImage(master.width, master.height);
    pic.dispose();
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    Future<ByteData> read(String path) async =>
        ByteData.sublistView(await File(path).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('$root/../LXGWWenKaiLite-Medium.ttf'))).load();
    final file = '$root/tree_branches.json';
    final scene = jsonDecode(await File(file).readAsString());
    final layers = scene.remove('sourceLayers');
    scene['pages'].removeWhere(
      (p) => (layers['layers'] as List).contains(p['id']),
    );
    for (final size in [const Size(360, 744), const Size(430, 839)]) {
      late Rect region;
      final windows = <String, Path>{};
      Future<ByteData> render(bool replace) async {
        final art = await IllustratedArtAsset.load(
          file,
          readingViewport: size,
          loadReadingDetail: true,
          read: (path) async {
            if (path == file) {
              return ByteData.sublistView(utf8.encode(jsonEncode(scene)));
            }
            if (replace && path.endsWith('/master.png')) return png!;
            return read(path);
          },
        );
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder)..scale(3);
        final seats = art.drawReading(
          canvas,
          size,
          paperPaths: windows,
          drawBehindTree: (c) {
            final patch = Path()
              ..addRect(const Rect.fromLTRB(53, 525, 424, 766));
            region = patch.transform(c.getTransform()).getBounds().inflate(6);
          },
          activePlaques: const {'chapter-b', 'section-b'},
        );
        expect(seats.length, 4);
        final picture = recorder.endRecording();
        final shot = await picture.toImage(
          (size.width * 3).round(),
          (size.height * 3).round(),
        );
        picture.dispose();
        art.dispose();
        final bytes = await shot.toByteData(format: ImageByteFormat.png);
        await File(
          'build/qa/airy-${size.width.toInt()}-$replace.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        final pixels = await shot.toByteData();
        shot.dispose();
        return pixels!;
      }

      final before = await render(false), after = await render(true);
      var clear = 0, added = 0;
      for (var i = 3; i < before.lengthInBytes; i += 4) {
        if (before.getUint32(i - 3) == after.getUint32(i - 3)) continue;
        final stride = (size.width * 3).round();
        final p = Offset((i ~/ 4) % stride + .5, (i ~/ 4) ~/ stride + .5);
        if (!region.contains(p) ||
            windows.values.any((w) => w.contains(p / 3))) {
          fail('疏枝越过局部区域或改动纸窗 $p $region');
        }
        if (before.getUint8(i) > 230 && after.getUint8(i) < 10) clear++;
        if (after.getUint8(i) > 230 && before.getUint8(i) < 10) added++;
      }
      stdout.writeln('$size 露出 $clear 新增 $added');
      expect(clear, greaterThan(added));
    }
  });
}
