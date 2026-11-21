import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('真实章节框环网格不在纸窗内提交纹理', () async {
    final frames =
        (jsonDecode(
                  await File(
                    'docs/Reports/Codex/二维保真执行/枝牌开孔环网格.json',
                  ).readAsString(),
                )
                as List)
            .cast<Map>();
    expect(frames.map((frame) => frame['id']), [
      'chapter-detail',
      'section-detail',
    ]);
    for (final frame in frames) {
      final source = await File(
        'assets/source/magic_tree/fidelity_v1/${frame['path']}',
      ).readAsBytes();
      final codec = await ui.instantiateImageCodec(source);
      final image = (await codec.getNextFrame()).image;
      addTearDown(() {
        image.dispose();
        codec.dispose();
      });
      final extent = frame['sourceSize'] as List;
      expect([image.width, image.height], extent);
      final uv = (frame['vertices'] as List)
          .map(
            (position) => ui.Offset(
              (position[0] as num).toDouble(),
              (position[1] as num).toDouble(),
            ),
          )
          .toList();
      final indices = (frame['indices'] as List).cast<int>();
      final hole = uv.skip(frame['holeStart'] as int).toList();
      final shader = ui.ImageShader(
        image,
        ui.TileMode.clamp,
        ui.TileMode.clamp,
        Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
        filterQuality: ui.FilterQuality.high,
      );
      addTearDown(shader.dispose);
      var rejectedSourcePixels = 0;
      for (final scale in [0.20, 0.61, 1.0]) {
        final width = (image.width * scale).ceil();
        final height = (image.height * scale).ceil();
        Future<Uint8List> render(void Function(ui.Canvas) draw) async {
          final recorder = ui.PictureRecorder();
          draw(ui.Canvas(recorder));
          final picture = recorder.endRecording();
          final output = await picture.toImage(width, height);
          final pixels = (await output.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!.buffer.asUint8List();
          output.dispose();
          picture.dispose();
          return pixels;
        }

        final mask = await render((canvas) {
          final path = ui.Path()
            ..addPolygon(hole.map((point) => point * scale).toList(), true);
          canvas.drawPath(path, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
        });
        final mesh = await render((canvas) {
          final geometry = ui.Vertices(
            ui.VertexMode.triangles,
            uv.map((point) => point * scale).toList(),
            textureCoordinates: uv,
            indices: indices,
          );
          canvas.drawVertices(
            geometry,
            ui.BlendMode.srcOver,
            ui.Paint()..shader = shader,
          );
          geometry.dispose();
        });
        final raw = await render((canvas) {
          canvas.drawImageRect(
            image,
            ui.Rect.fromLTWH(
              0,
              0,
              image.width.toDouble(),
              image.height.toDouble(),
            ),
            ui.Rect.fromLTWH(0, 0, image.width * scale, image.height * scale),
            ui.Paint()..filterQuality = ui.FilterQuality.high,
          );
        });
        var checked = 0;
        var leaked = 0;
        var sourceResidue = 0;
        var visibleWood = 0;
        for (var y = 2; y < height - 2; y++) {
          for (var x = 2; x < width - 2; x++) {
            final offset = (y * width + x) * 4 + 3;
            if (mesh[offset] >= 128) visibleWood++;
            if (mask[offset] != 255) continue;
            var inside = true;
            for (var dy = -2; dy <= 2 && inside; dy++) {
              for (var dx = -2; dx <= 2; dx++) {
                if (mask[offset + (dy * width + dx) * 4] != 255) {
                  inside = false;
                  break;
                }
              }
            }
            if (!inside) continue;
            checked++;
            if (mesh[offset] != 0) leaked++;
            if (raw[offset] != 0) sourceResidue++;
          }
        }
        rejectedSourcePixels += sourceResidue;
        debugPrint(
          '${frame['id']} 倍率 $scale：窗口样本 $checked，原图残留 $sourceResidue，网格残留 $leaked',
        );
        expect(checked, greaterThan(1000));
        expect(visibleWood, greaterThan(1000));
        expect(leaked, 0);
      }
      expect(rejectedSourcePixels, greaterThan(0));
    }
  });
}
