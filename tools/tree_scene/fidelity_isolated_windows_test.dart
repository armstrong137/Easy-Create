import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import '../../lib/presentation/outline/tree_scene/illustrated_art_asset.dart';

// 先导出双亮面候选，再单独运行本试件。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('四块框独立绘制时窗内完全透明', () async {
    const root = 'build/qa/fidelity-execution-baseline';
    const manifest =
        '$root/static-art-candidate-dual-bright-root/tree_art.json';
    final data = jsonDecode(await File(manifest).readAsString()) as Map;
    final original = (data['patches'] as List).cast<Map>();
    final rows = <Object>[];
    for (final plaque in (data['plaques'] as List).cast<Map>()) {
      final patch = original.singleWhere(
        (p) => p['id'] == plaque['framePatchId'],
      );
      final xy = (patch['restXY'] as List).cast<num>();
      final indices = (patch['indices'] as List).cast<int>();
      final window = [
        for (final binding in (plaque['paperBindings'] as List).cast<Map>())
          List.generate(3, (i) {
            final index = indices[(binding['triangle'] as int) * 3 + i] * 2;
            return ui.Offset(xy[index].toDouble(), xy[index + 1].toDouble()) *
                (binding['barycentric'][i] as num).toDouble();
          }).reduce((a, b) => a + b),
      ];
      for (final fillWindow in [false, true]) {
        final stage = {
          ...data,
          'patches': [patch],
          // 缺少独立纸面时，绘制器会用纸窗绑定绘制纯色纸面。
          'plaques': [
            if (fillWindow) {...plaque, 'paperPatchId': null} else plaque,
          ],
          'pages': (data['pages'] as List)
              .where((p) => p['id'] == patch['pageId'])
              .toList(),
        };
        final asset = await IllustratedArtAsset.load(
          manifest,
          read: (path) async => ByteData.sublistView(
            path == manifest
                ? Uint8List.fromList(utf8.encode(jsonEncode(stage)))
                : await File(path).readAsBytes(),
          ),
        );
        addTearDown(asset.dispose);
        final recorder = ui.PictureRecorder();
        asset.draw(ui.Canvas(recorder));
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          asset.canvas.width.toInt(),
          asset.canvas.height.toInt(),
        );
        picture.dispose();
        final rgba = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        addTearDown(image.dispose);
        final shape = ui.Path()..addPolygon(window, true);
        final rect = shape.getBounds();
        var count = 0, opaque = 0, maxAlpha = 0;
        for (var y = rect.top.floor(); y < rect.bottom.ceil(); y++) {
          for (var x = rect.left.floor(); x < rect.right.ceil(); x++) {
            final p = ui.Offset(x + .5, y + .5);
            if (!shape.contains(p)) continue;
            if (List.generate(4, (i) {
              final d = window[(i + 1) % 4] - window[i], v = p - window[i];
              return (d.dx * v.dy - d.dy * v.dx).abs() / d.distance;
            }).any((d) => d < 2))
              continue;
            count++;
            maxAlpha = math.max(
              maxAlpha,
              rgba.getUint8((y * image.width + x) * 4 + 3),
            );
          }
        }
        for (var i = 3; i < rgba.lengthInBytes; i += 4) {
          if (rgba.getUint8(i) >= 128) opaque++;
        }
        expect(count, greaterThan(100));
        expect(opaque, greaterThan(100));
        expect(maxAlpha, fillWindow ? 255 : 0, reason: '窗内采样 ${plaque['id']}');
        rows.add({
          'id': plaque['id'],
          'fillWindow': fillWindow,
          'sampleCount': count,
          'maxAlpha': maxAlpha,
          'frameOpaque': opaque,
        });
      }
    }
    expect(rows, hasLength(8));
    await File(
      '$root/双亮面四框独立开孔实渲.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(rows));
  });
}
