import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('成熟母稿四层在Flutter原位合成后保持同源采样', () async {
    const root = 'assets/source/magic_tree/fidelity_v1/';
    final layout =
        jsonDecode(await File('${root}art_layout.json').readAsString())
            as Map<String, dynamic>;
    final bytes = await File(
      root + (layout['masterPath'] as String),
    ).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final master = (await codec.getNextFrame()).image;
    addTearDown(() {
      master.dispose();
      codec.dispose();
    });
    final width = master.width;
    final height = master.height;
    final size = ui.Size(width.toDouble(), height.toDouble());
    final regions = (layout['visibleSource']['regions'] as List).cast<Map>();
    final paths = regions.skip(1).map((region) {
      final vertices = (region['polygon'] as List).cast<List>();
      return ui.Path()..addPolygon(
        vertices
            .map(
              (point) => ui.Offset(
                (point[0] as num).toDouble(),
                (point[1] as num).toDouble(),
              ),
            )
            .toList(),
        true,
      );
    }).toList();
    final raw = (await master.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint32List();
    final buffers = List.generate(
      regions.length,
      (_) => Uint32List(raw.length),
    );
    final owned = List.filled(regions.length, 0);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final point = ui.Offset(x + 0.5, y + 0.5);
        var owner = 0;
        for (var i = 0; i < paths.length; i++) {
          if (!paths[i].contains(point)) continue;
          if (owner != 0) fail('冠层归属重叠于 $point');
          owner = i + 1;
        }
        final pixel = y * width + x;
        buffers[owner][pixel] = raw[pixel];
        owned[owner]++;
      }
    }
    final images = <String, ui.Image>{};
    for (var i = 0; i < regions.length; i++) {
      final completed = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        buffers[i].buffer.asUint8List(),
        width,
        height,
        ui.PixelFormat.rgba8888,
        completed.complete,
      );
      final image = await completed.future;
      addTearDown(image.dispose);
      images[regions[i]['layer'] as String] = image;
    }

    Future<ui.Image> renderLayers(
      List<ui.Image> layers,
      int edge, {
      ui.FilterQuality filter = ui.FilterQuality.high,
    }) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      final target = ui.Rect.fromLTWH(0, 0, edge.toDouble(), edge.toDouble());
      for (final layer in layers) {
        canvas.drawImageRect(
          layer,
          ui.Offset.zero & size,
          target,
          ui.Paint()..filterQuality = filter,
        );
      }
      final picture = recorder.endRecording();
      final result = await picture.toImage(edge, edge);
      picture.dispose();
      return result;
    }

    final orderedLayers = [
      'rear',
      'shared',
      'middle',
      'front',
    ].map((id) => images[id]!).toList();
    final restored = await renderLayers(
      orderedLayers,
      width,
      filter: ui.FilterQuality.none,
    );
    final reference = await renderLayers(
      [master],
      width,
      filter: ui.FilterQuality.none,
    );
    final filtered = await renderLayers(orderedLayers, width);
    addTearDown(restored.dispose);
    addTearDown(reference.dispose);
    addTearDown(filtered.dispose);
    expect(owned.reduce((a, b) => a + b), width * height);
    expect(owned.every((count) => count > 0), isTrue);

    // 将原位合成结果与同源参考用统一滤镜缩放，仅隔离分层差异。
    Future<int> compare(ui.Image candidate, int edge) async {
      final expected = await renderLayers([reference], edge);
      final actual = await renderLayers([candidate], edge);
      final a = (await expected.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint32List();
      final b = (await actual.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint32List();
      var different = 0;
      var maxDelta = 0;
      for (var i = 0; i < a.length; i++) {
        if (a[i] == b[i]) continue;
        different++;
        for (var shift = 0; shift < 32; shift += 8) {
          final delta = (((a[i] >> shift) & 255) - ((b[i] >> shift) & 255))
              .abs();
          if (delta > maxDelta) maxDelta = delta;
        }
      }
      expected.dispose();
      actual.dispose();
      debugPrint('$edge 物理像素：差分 $different，最大通道差 $maxDelta');
      return maxDelta;
    }

    for (final edge in [430, 1254, 1290]) {
      expect(await compare(restored, edge), 0);
    }
    // 反例故意在独立图层拼合时先用 high，检查分界能被实测捕获。
    expect(await compare(filtered, 430), greaterThan(2));
  });
}
