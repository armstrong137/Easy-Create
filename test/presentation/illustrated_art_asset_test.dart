import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import '../../tools/tree_scene/fidelity_static_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const run = bool.fromEnvironment('TREE_FIDELITY_EXPORTED_CANDIDATE');
  const directory = 'build/qa/fidelity-execution-baseline/static-art-candidate';
  test('导出的G1候选资产可直接解码、绘制和释放', () async {
    const directory =
        'build/qa/fidelity-execution-baseline/static-art-candidate';
    final asset = await FidelityStaticAsset.load(
      '$directory/tree_art.json',
      read: (path) async =>
          ByteData.sublistView(await File(path).readAsBytes()),
    );
    addTearDown(asset.dispose);
    expect((asset.pageCount, asset.patchCount, asset.plaqueCount), (6, 8, 4));

    Future<ui.Image> render(bool plaques) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      if (plaques) {
        canvas.drawColor(const ui.Color(0xFFF5EAD0), ui.BlendMode.src);
      }
      asset.draw(canvas, includePlaques: plaques);
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        asset.canvas.width.toInt(),
        asset.canvas.height.toInt(),
      );
      picture.dispose();
      addTearDown(image.dispose);
      return image;
    }

    final masterBytes = await File(
      'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png',
    ).readAsBytes();
    final codec = await ui.instantiateImageCodec(masterBytes);
    final master = (await codec.getNextFrame()).image;
    addTearDown(() {
      master.dispose();
      codec.dispose();
    });
    final assembled = await render(false);
    Future<Uint32List> pixels(ui.Image image) async => (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint32List();
    final reference = await pixels(master);
    final actual = await pixels(assembled);
    var differences = 0;
    for (var i = 0; i < reference.length; i++) {
      if (reference[i] != actual[i]) differences++;
    }
    expect(differences, 0);
    final whole = await render(true);
    final png = (await whole.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
    await File('$directory/Flutter候选静态全景.png').writeAsBytes(png);
    asset.dispose();
    expect(() => asset.draw(ui.Canvas(ui.PictureRecorder())), throwsStateError);
  }, skip: !run);
  test('真实纹理页的尺寸声明错误会停止加载', () async {
    final manifest = '$directory/tree_art.json';
    final data = jsonDecode(await File(manifest).readAsString()) as Map;
    final pages = (data['pages'] as List).cast<Map>();
    pages[1]['width'] = (pages[1]['width'] as int) + 1;
    await expectLater(
      FidelityStaticAsset.load(
        manifest,
        read: (path) async {
          if (path == manifest) {
            return ByteData.sublistView(
              Uint8List.fromList(utf8.encode(jsonEncode(data))),
            );
          }
          return ByteData.sublistView(await File(path).readAsBytes());
        },
      ),
      throwsFormatException,
    );
  }, skip: !run);
}
