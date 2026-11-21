import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('成熟树同场绘制四块纸窗与实际枝框网格', () async {
    const fontFamily = '四席验收文楷';
    final font = FontLoader(fontFamily);
    font.addFont(
      File(
        'assets/fonts/LXGWWenKaiLite-Medium.ttf',
      ).readAsBytes().then(ByteData.sublistView),
    );
    await font.load();
    const variant = String.fromEnvironment('TREE_FIDELITY_STATIC_LAYER');
    final useDetail = variant == 'detail' || variant == 'plain';
    final paged = variant == 'pages';
    const reading = bool.fromEnvironment('TREE_FIDELITY_STATIC_READING');
    const root = 'assets/source/magic_tree/fidelity_v1';
    const reports = 'docs/Reports/Codex/二维保真执行/';
    final layout =
        jsonDecode(await File('$root/art_layout.json').readAsString())
            as Map<String, dynamic>;
    final meshes =
        (jsonDecode(await File('$reports枝牌开孔环网格.json').readAsString()) as List)
            .cast<Map>();
    final readingFrames = reading
        ? (jsonDecode(await File('$reports冠根阅读高清共场对照.json').readAsString())
                  as List)
              .cast<Map>()
        : <Map>[];
    final placements =
        (layout['plaqueRootClearanceDraft']['placements'] as List).cast<Map>();
    final sources = (layout['plaques'] as List).cast<Map>();

    ui.Offset point(List data) =>
        ui.Offset((data[0] as num).toDouble(), (data[1] as num).toDouble());
    Future<ui.Image> load(String path, {bool external = false}) async {
      final codec = await ui.instantiateImageCodec(
        await File(external ? path : '$root/$path').readAsBytes(),
      );
      final result = (await codec.getNextFrame()).image;
      addTearDown(() {
        result.dispose();
        codec.dispose();
      });
      return result;
    }

    final tree = await load(layout['masterPath'] as String);
    final paper = await load('raw/parchment-source-v1.png');
    final frames = {
      for (final mesh in meshes) mesh['id']: await load(mesh['path'] as String),
    };
    final supportDraft = layout['plaqueSupportDraft'] as Map;
    final supportTexture = await load(supportDraft['source'] as String);
    final supports = {
      for (final entry in (supportDraft['placements'] as List).cast<Map>())
        entry['id']: entry,
    };
    final sharedAnchors = {
      for (final entry
          in (layout['plaqueSharedAnchorDraft']['anchors'] as List).cast<Map>())
        entry['id']: point(entry['motherAnchor'] as List),
    };
    final nativeJoin = layout['plaqueNativeJoinDraft'] as Map;
    final blend = layout['plaqueSupportBlendDraft'] as Map;
    final output = Directory(
      'build/qa/fidelity-execution-baseline/flutter-scene',
    );
    output.createSync(recursive: true);
    final report = <Map<String, dynamic>>[];
    for (final (width, height) in [(360, 800), (430, 932), (900, 1280)]) {
      const dpr = 3;
      final projection = (reading ? 2 : 1) * width / tree.width;
      final cameraOrigin = reading
          ? ui.Offset(
              width / 2 - 587 * projection,
              height * 0.58 - 912 * projection,
            )
          : ui.Offset(0, (height - width) / 2);
      final positioned = <String, Map<String, Object>>{};
      if (reading) {
        final priorRows = readingFrames.where(
          (row) => row['pose'] == 1 && (row['viewport'] as List).first == width,
        );
        final targetWidth = math.min(width * 0.42, 180.0);
        final margin =
            10 +
            math.max(0, (width - 430) / 2) -
            70 * ((width - 430) / 470).clamp(0, 1);
        for (final placement in placements.where(
          (entry) => (entry['id'] as String).endsWith('-b'),
        )) {
          final id = placement['id'] as String;
          final chapter = id.startsWith('chapter');
          final frame = sources.singleWhere(
            (entry) => entry['id'] == placement['source'],
          );
          final size = point(frame['sourceSize'] as List);
          final join = point(frame['sourceJoinPoint'] as List);
          final scale = targetWidth / (chapter ? 885 : 925);
          final scaled = size * scale;
          final x = chapter ? margin.toDouble() : width - margin - scaled.dx;
          final anchor = point(placement['anchor'] as List);
          final y =
              cameraOrigin.dy +
              anchor.dy * projection +
              (chapter ? -48 : 45) -
              join.dy * scale;
          final safe = (frame['textSafeRectInclusive'] as List).cast<int>();
          final paperHeight = (safe[3] - safe[1] + 1) * scale;
          final font = math.max(19.0, 98 * scale);
          expect(paperHeight, greaterThanOrEqualTo(120));
          expect(font, greaterThanOrEqualTo(18));
          expect(y, greaterThanOrEqualTo(64));
          expect(y + scaled.dy, lessThanOrEqualTo(height - 64));
          final fullRect = [x, y, scaled.dx, scaled.dy];
          if (priorRows.isNotEmpty) {
            final reference = (priorRows.single['frames'] as List)
                .cast<Map>()
                .singleWhere((entry) => entry['id'] == id);
            final expected = (reference['fullImageRect'] as List).cast<num>();
            for (var i = 0; i < 4; i++) {
              expect(fullRect[i], closeTo(expected[i], 0.000001));
            }
          }
          positioned[id] = {
            'fullImageRect': fullRect,
            'font': font,
            'frameWidth': targetWidth,
            'paperSafeHeight': paperHeight,
          };
        }
      }
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawColor(const ui.Color(0xFFF5EAD0), ui.BlendMode.src);
      canvas.scale(dpr.toDouble());
      final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
      final scene = ui.Rect.fromLTWH(
        0,
        0,
        tree.width.toDouble(),
        tree.height.toDouble(),
      );
      final detail = useDetail
          ? await load(
              '${output.path}/${variant == 'detail' ? '十四区原位母稿' : '未补绘原位母稿'}-${width * dpr}${reading ? '-阅读' : ''}.png',
              external: true,
            )
          : tree;
      final textureBounds = ui.Rect.fromLTWH(
        0,
        0,
        detail.width.toDouble(),
        detail.height.toDouble(),
      );
      if (useDetail) {
        expect(
          (detail.width, detail.height),
          (width * dpr, (reading ? height : width) * dpr),
        );
      }
      if (reading && paged) {
        final directory = '${output.path}/阅读分页-${width * dpr}';
        final manifest =
            jsonDecode(await File('$directory/pages.json').readAsString())
                as Map;
        expect(manifest['size'], [width * dpr, height * dpr]);
        final pages = (manifest['pages'] as List).cast<Map>();
        canvas.save();
        canvas.scale(1 / dpr);
        var decodedBytes = 0;
        for (final page in pages) {
          final tile = await load('$directory/${page['file']}', external: true);
          final [x, y, w, h] = (page['rect'] as List).cast<int>();
          expect((tile.width, tile.height), (w, h));
          expect(
            x >= 0 && y >= 0 && x + w <= width * dpr && y + h <= height * dpr,
            isTrue,
          );
          decodedBytes += w * h * 4;
          canvas.drawImage(
            tile,
            ui.Offset(x.toDouble(), y.toDouble()),
            ui.Paint(),
          );
        }
        expect(decodedBytes, manifest['decodedBytes']);
        expect(decodedBytes, lessThanOrEqualTo(32 * 1024 * 1024));
        canvas.restore();
      } else if (reading && useDetail) {
        canvas.drawImageRect(
          detail,
          textureBounds,
          ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
          ui.Paint(),
        );
      }
      canvas.translate(cameraOrigin.dx, cameraOrigin.dy);
      canvas.scale(projection);
      if (!reading || !(useDetail || paged)) {
        canvas.drawImageRect(detail, textureBounds, scene, paint);
      }
      final seats = <Map<String, dynamic>>[];
      for (final placement in placements) {
        final readingFrame = positioned[placement['id']];
        if (reading && readingFrame == null) continue;
        final mesh = meshes.singleWhere(
          (entry) => entry['id'] == placement['source'],
        );
        final metadata = sources.singleWhere(
          (entry) => entry['id'] == mesh['id'],
        );
        final texture = frames[mesh['id']]!;
        final anchor = point(placement['anchor'] as List);
        final join = point(metadata['sourceJoinPoint'] as List);
        final bounds = (readingFrame?['fullImageRect'] as List?)?.cast<num>();
        final scale = bounds == null
            ? (placement['scale'] as num).toDouble()
            : bounds[2] / projection / texture.width;
        final size = ui.Size(
          texture.width.toDouble(),
          texture.height.toDouble(),
        );
        final origin = bounds == null
            ? anchor - join * scale
            : (ui.Offset(bounds[0].toDouble(), bounds[1].toDouble()) -
                      cameraOrigin) /
                  projection;
        final target = origin & (size * scale);
        final visibleViewport =
            ui.Offset.zero & ui.Size(width.toDouble(), height.toDouble());
        final boundary = reading ? visibleViewport : scene;
        final projected = reading
            ? (target.topLeft * projection + cameraOrigin) &
                  (target.size * projection)
            : target;
        expect(boundary.contains(projected.topLeft), isTrue);
        expect(boundary.contains(projected.bottomRight), isTrue);
        final uv = (mesh['vertices'] as List).cast<List>().map(point).toList();
        final hole = ui.Path()
          ..addPolygon(uv.skip(mesh['holeStart'] as int).toList(), true);
        canvas.save();
        canvas.translate(origin.dx, origin.dy);
        canvas.scale(scale);
        final id = placement['id'];
        final support = supports[id];
        if (support != null) {
          // 遮罩用框的同帧坐标，裁掉承托在纸窗内的全部像素。
          final outside = ui.Path()
            ..fillType = ui.PathFillType.evenOdd
            ..addRect(ui.Rect.fromLTRB(-3000, -3000, 4000, 4000))
            ..addPath(hole, ui.Offset.zero);
          canvas.save();
          canvas.clipPath(outside);
          final root = point(support['sourceRootPort'] as List);
          final tip = point(support['sourceFramePort'] as List);
          final destination = point(support['frameJoin'] as List);
          final mother = (sharedAnchors[id]! - origin) / scale;
          final direction = destination - mother;
          final sourceDirection = tip - root;
          canvas.translate(mother.dx, mother.dy);
          canvas.rotate(direction.direction - sourceDirection.direction);
          canvas.scale(direction.distance / sourceDirection.distance);
          canvas.translate(-root.dx, -root.dy);
          final bounds = (support['sourceCrop'] as List).cast<int>();
          final crop = ui.Rect.fromLTWH(
            bounds[0].toDouble(),
            bounds[1].toDouble(),
            bounds[2].toDouble(),
            bounds[3].toDouble(),
          );
          if (id == blend['id']) {
            final offsets = (blend['sourceRightRootFadeOffsets'] as List)
                .cast<int>();
            canvas.saveLayer(crop, ui.Paint());
            canvas.drawImageRect(supportTexture, crop, crop, paint);
            final fade = ui.Gradient.linear(
              ui.Offset(root.dx + offsets[0], 0),
              ui.Offset(root.dx + offsets[1], 0),
              [const ui.Color(0xFFFFFFFF), const ui.Color(0x00FFFFFF)],
            );
            canvas.drawRect(
              crop,
              ui.Paint()
                ..shader = fade
                ..blendMode = ui.BlendMode.dstIn,
            );
            canvas.restore();
          } else {
            canvas.drawImageRect(supportTexture, crop, crop, paint);
          }
          canvas.restore();
        }
        canvas.save();
        canvas.clipPath(hole);
        canvas.drawImageRect(
          paper,
          ui.Rect.fromLTWH(
            0,
            0,
            paper.width.toDouble(),
            paper.height.toDouble(),
          ),
          ui.Offset.zero & size,
          paint,
        );
        canvas.restore();
        final vertices = ui.Vertices(
          ui.VertexMode.triangles,
          uv,
          textureCoordinates: uv,
          indices: (mesh['indices'] as List).cast<int>(),
        );
        final shader = ui.ImageShader(
          texture,
          ui.TileMode.clamp,
          ui.TileMode.clamp,
          Float64List.fromList([
            1,
            0,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            0,
            1,
          ]),
          filterQuality: ui.FilterQuality.high,
        );
        final outline = id == nativeJoin['id']
            ? nativeJoin['frameOutline']
            : id == blend['id']
            ? blend['frameOutline']
            : support?['frameOutline'];
        canvas.save();
        if (outline is String) canvas.clipPath(frameOutline(outline));
        canvas.drawVertices(
          vertices,
          ui.BlendMode.srcOver,
          ui.Paint()..shader = shader,
        );
        canvas.restore();
        vertices.dispose();
        shader.dispose();
        final window = (metadata['textSafeRectInclusive'] as List).cast<int>();
        final middle = (window[0] + window[2]) / 2;
        var y = window[1] + 38.0;
        for (final code in (placement['title'] as String).runes) {
          final paragraph =
              (ui.ParagraphBuilder(
                      ui.ParagraphStyle(
                        textAlign: ui.TextAlign.center,
                        fontFamily: fontFamily,
                      ),
                    )
                    ..pushStyle(
                      ui.TextStyle(
                        color: const ui.Color(0xFF503522),
                        fontSize: reading
                            ? (readingFrame!['font'] as num).toDouble() /
                                  (projection * scale)
                            : 98,
                      ),
                    )
                    ..addText(String.fromCharCode(code)))
                  .build();
          paragraph.layout(const ui.ParagraphConstraints(width: 150));
          canvas.drawParagraph(paragraph, ui.Offset(middle - 75, y));
          paragraph.dispose();
          y += 112;
        }
        canvas.restore();
        seats.add({
          'id': placement['id'],
          ...?readingFrame,
          'sourceFrame': [target.left, target.top, target.width, target.height],
          'triangles': (mesh['indices'] as List).length ~/ 3,
        });
      }
      expect(seats.length, reading ? 2 : 4);
      final picture = recorder.endRecording();
      final result = await picture.toImage(width * dpr, height * dpr);
      final png = (await result.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      await File(
        '${output.path}/${reading ? '两席阅读' : '四席全景'}-$width${useDetail || paged ? '-$variant' : ''}.png',
      ).writeAsBytes(png);
      picture.dispose();
      result.dispose();
      report.add({
        'viewport': [width, height],
        'dpr': dpr,
        'seats': seats,
      });
    }
    await File('${output.path}/report.json').writeAsString(jsonEncode(report));
    debugPrint(jsonEncode(report));
  });
}

ui.Path frameOutline(String source) {
  final tokens = RegExp(
    r'[A-Z]|-?\d+(?:\.\d+)?',
  ).allMatches(source).map((match) => match.group(0)!).iterator;
  double read() {
    if (!tokens.moveNext()) throw const FormatException('框角路径缺少坐标');
    return double.parse(tokens.current);
  }

  final path = ui.Path();
  var position = ui.Offset.zero;
  while (tokens.moveNext()) {
    switch (tokens.current) {
      case 'M':
        position = ui.Offset(read(), read());
        path.moveTo(position.dx, position.dy);
      case 'L':
        position = ui.Offset(read(), read());
        path.lineTo(position.dx, position.dy);
      case 'H':
        position = ui.Offset(read(), position.dy);
        path.lineTo(position.dx, position.dy);
      case 'V':
        position = ui.Offset(position.dx, read());
        path.lineTo(position.dx, position.dy);
      case 'C':
        final first = ui.Offset(read(), read());
        final second = ui.Offset(read(), read());
        position = ui.Offset(read(), read());
        path.cubicTo(
          first.dx,
          first.dy,
          second.dx,
          second.dy,
          position.dx,
          position.dy,
        );
      case 'Z':
        path.close();
      default:
        throw FormatException('未知框角路径指令 ${tokens.current}');
    }
  }
  return path;
}
