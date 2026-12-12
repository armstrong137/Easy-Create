import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_canopy.dart';
import 'fidelity_deep_reading.dart';
import 'fidelity_twigs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const root = 'assets/source/magic_tree/fidelity_v1';
  const pack =
      'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project';
  const size = Size(360, 744);
  late IllustratedArtAsset asset;
  late FidelityTwigs twigs;
  late List gaps;
  setUpAll(() async {
    Future<ByteData> read(String name) async =>
        ByteData.sublistView(await File(name).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    final layout = jsonDecode(File('$root/art_layout.json').readAsStringSync());
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    final source = layout['matureReferenceVisibleLayers']['sourceId'];
    final codec = await ui.instantiateImageCodec(
      await File('$root/raw/$source.png').readAsBytes(),
    );
    twigs = FidelityTwigs(tree, (await codec.getNextFrame()).image);
    codec.dispose();
    asset = await IllustratedArtAsset.load(
      '$pack/tree_fidelity_candidate/tree_art.json',
      read: read,
    );
    final audit = jsonDecode(
      File('docs/Reports/Codex/二维保真执行/成熟四层挂点覆盖.json').readAsStringSync(),
    );
    gaps = (audit['ports'] as List).where((p) => p['alpha'] == 0).toList();
    expect(gaps, hasLength(82));
  });
  tearDownAll(() {
    twigs.page.dispose();
    asset.dispose();
  });
  FidelityDeepReading frame(
    int i, {
    double progress = 1,
    String? title,
    double extent = 1000,
  }) => FidelityDeepReading(
    asset,
    twigs,
    i,
    title ?? '第${i + 1}章',
    extent: extent,
    progress: progress,
  );
  test('原先完全透明的82个挂点在同一投影下核对木质和章框', () async {
    final atlas = ui.PictureRecorder();
    final grid = Canvas(atlas);
    final strip = ui.PictureRecorder();
    final preview = Canvas(strip)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final source = (await twigs.page.toByteData())!;
    for (var k = 0; k < gaps.length; k++) {
      final index = gaps[k]['index'] as int;
      final point = twigs.tree.port(index);
      expect([point.dx, point.dy], gaps[k]['xy']);
      expect(
        source.getUint8(
          (point.dy.floor() * twigs.page.width + point.dx.floor()) * 4 + 3,
        ),
        0,
      );
      final rec = ui.PictureRecorder();
      final painter = frame(index)..paint(Canvas(rec), size);
      final pic = rec.endRecording();
      expect(painter.hitTest(painter.paper.center), isTrue);
      expect(painter.hitTest(painter.paper.topLeft), isFalse);
      if (k < 3 || k == gaps.length - 1) {
        preview.save();
        preview.translate(k < 3 ? k * size.width : 3 * size.width, 0);
        preview.clipRect(Offset.zero & size);
        preview.drawPicture(pic);
        preview.restore();
      }
      final origin = Offset(k % 10 * 64.0, k ~/ 10 * 64.0);
      grid.save();
      grid.clipRect(origin & const Size.square(64));
      grid.translate(origin.dx + 32, origin.dy + 32);
      grid.scale(3);
      grid.translate(-painter.screenPort.dx, -painter.screenPort.dy);
      grid.drawPicture(pic);
      grid.restore();
      pic.dispose();
    }
    final out = Directory('build/qa/current-assets')
      ..createSync(recursive: true);
    Future<ByteData> save(
      ui.PictureRecorder rec,
      String name,
      int w,
      int h,
    ) async {
      final pic = rec.endRecording();
      final image = await pic.toImage(w, h);
      pic.dispose();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '${out.path}/$name.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      final data = (await image.toByteData())!;
      image.dispose();
      return data;
    }

    await save(strip, 'deep-reading', 1440, 744);
    final raw = await save(atlas, 'deep-ports', 640, 576);
    final alpha = [
      for (var k = 0; k < gaps.length; k++)
        raw.getUint8(((k ~/ 10 * 64 + 32) * 640 + k % 10 * 64 + 32) * 4 + 3),
    ];
    expect(alpha, everyElement(greaterThanOrEqualTo(240)));
  });
  testWidgets('横竖屏切换与历史回看仅已长成纸窗响应双击', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final opened = <int>[];
    Future<void> twice(Offset p) async {
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 350));
    }

    for (final viewport in [size, const Size(744, 360)]) {
      await tester.binding.setSurfaceSize(viewport);
      for (final index in [24, 33, 63, 966, 24]) {
        for (final ready in [false, true]) {
          final painter = frame(index, extent: ready ? 1000 : index + .5);
          await tester.pumpWidget(
            GestureDetector(
              onDoubleTap: () => opened.add(index),
              child: CustomPaint(
                painter: painter,
                child: const SizedBox.expand(),
              ),
            ),
          );
          await twice(painter.paper.topLeft);
          expect(opened, isEmpty);
          await twice(painter.paper.center);
          expect(opened, ready ? [index] : <int>[]);
          opened.clear();
        }
      }
    }
  });
}
