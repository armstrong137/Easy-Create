import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import '../../lib/presentation/outline/tree_scene/illustrated_art_asset.dart';

// 先从注册包运行 export-fidelity-bright-root-candidate.mjs，再单独运行本试件。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('双亮面候选的透明合层使用真实阅读相机', () async {
    const root = 'build/qa/fidelity-execution-baseline';
    final asset = await IllustratedArtAsset.load(
      '$root/static-art-candidate-dual-bright-root/tree_art.json',
      read: (path) async =>
          ByteData.sublistView(await File(path).readAsBytes()),
    );
    addTearDown(asset.dispose);
    final codec = await ui.instantiateImageCodec(
      await File(
        'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png',
      ).readAsBytes(),
    );
    addTearDown(codec.dispose);
    final master = (await codec.getNextFrame()).image;
    addTearDown(master.dispose);

    final out = await Directory('$root/透明实渲-双亮面候选').create();
    for (final (width, height) in [(360, 800), (430, 932), (900, 1280)]) {
      for (final view in [null, FidelityReadingView.lowerPair]) {
        final captures = <Uint8List>[];
        for (final isMaster in [true, false]) {
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder)..scale(3);
          asset.drawComparison(
            canvas,
            ui.Size(width.toDouble(), height.toDouble()),
            view: view,
            master: isMaster ? master : null,
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(3 * width, 3 * height);
          picture.dispose();
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          image.dispose();
          // 阅读镜头可能裁到上边缘，检查树体下方留白的透明度。
          expect(
            pixels.getUint8(pixels.lengthInBytes - 1),
            0,
            reason: '预览底部留白必须透明',
          );
          captures.add(
            png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
          );
          final name =
              '$width-${view == null ? "全景" : "阅读"}-${isMaster ? "母稿" : "分层"}';
          await File('${out.path}/$name.png').writeAsBytes(captures.last);
        }
      }
    }
  });
}
