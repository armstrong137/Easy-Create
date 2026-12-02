import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tools/tree_scene/fidelity_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'G0 采集参数可在同一入口切换',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: FidelityPreview()));
      await tester.tap(find.text('源图'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('透明母稿'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('倍率'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('阅读近景'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('采样'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('high'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('transparent ·'), findsOneWidget);
      expect(find.textContaining('high · near'), findsOneWidget);
      await tester.tap(find.text('底色'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('黑底'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        Colors.black,
      );
      await tester.tap(find.text('隐藏控件'));
      await tester.pump();
      expect(find.byKey(const ValueKey('fidelity-build')), findsNothing);
      await tester.longPress(find.byType(FidelityPreview));
      await tester.pump();
      expect(find.byKey(const ValueKey('fidelity-build')), findsOneWidget);
    },
    skip: !const bool.fromEnvironment('TREE_FIDELITY_CAPTURE_CONTROLS'),
  );

  Future<ui.Image> fixture() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, 8, 8),
      ui.Paint()..color = Colors.red,
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(8, 0, 8, 8),
      ui.Paint()..color = Colors.green,
    );
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 8, 8, 8),
      ui.Paint()..color = const Color(0x800000FF),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(16, 16);
    picture.dispose();
    return image;
  }

  Future<List<int>> render(
    ui.Image source,
    FidelityMode mode, {
    Size size = const Size(16, 16),
    Color background = Colors.transparent,
    Offset uvOffset = Offset.zero,
    FilterQuality filter = FilterQuality.medium,
  }) async {
    final recorder = ui.PictureRecorder();
    FidelityPainter(
      source,
      mode: mode,
      background: background,
      uvOffset: uvOffset,
      filter: filter,
    ).paint(ui.Canvas(recorder), size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    final bytes = (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint8List().toList();
    image.dispose();
    picture.dispose();
    return bytes;
  }

  test('恒等UV保留真实半透明边缘及空区', () async {
    final image = await fixture();
    addTearDown(image.dispose);
    expect(
      await render(image, FidelityMode.mesh),
      await render(image, FidelityMode.canvas),
    );
  });

  test('一像素UV偏移能被真实像素对照发现', () async {
    final image = await fixture();
    addTearDown(image.dispose);
    final expected = await render(image, FidelityMode.canvas);
    expect(
      await render(image, FidelityMode.mesh, uvOffset: const Offset(1, 0)),
      isNot(equals(expected)),
    );
  });

  test('三种背景和缩放后的网格与直绘一致', () async {
    final image = await fixture();
    addTearDown(image.dispose);
    for (final background in [
      Colors.black,
      Colors.white,
      const Color(0xFFFAF5EB),
    ]) {
      for (final size in [const Size(8, 8), const Size(32, 32)]) {
        expect(
          await render(
            image,
            FidelityMode.mesh,
            size: size,
            background: background,
          ),
          await render(
            image,
            FidelityMode.canvas,
            size: size,
            background: background,
          ),
        );
      }
    }
  });

  test('当前生产树皮滤镜会改变同一源图，不能冒充恒等路径', () async {
    final image = await fixture();
    addTearDown(image.dispose);
    expect(
      await render(image, FidelityMode.currentFilter),
      isNot(equals(await render(image, FidelityMode.canvas))),
    );
  });

  test('右外根趾候选在实际近景尺寸保留同源采样', () async {
    final bytes = await File(
      'assets/source/magic_tree/fidelity_v1/raw/'
      'mature-right-outer-toe-detail-v1.png',
    ).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    addTearDown(() {
      image.dispose();
      codec.dispose();
    });
    expect((image.width, image.height), (1254, 1254));

    for (final edge in [363.0, 758.0, 1254.0]) {
      final size = Size.square(edge);
      for (final background in [Colors.transparent, const Color(0xFFF5EAD0)]) {
        final direct = await render(
          image,
          FidelityMode.canvas,
          size: size,
          background: background,
          filter: FilterQuality.high,
        );
        final mesh = await render(
          image,
          FidelityMode.mesh,
          size: size,
          background: background,
          filter: FilterQuality.high,
        );
        var maxDelta = 0;
        var pixelsOverOne = 0;
        var changedPixels = 0;
        for (var i = 0; i < direct.length; i += 4) {
          var delta = 0;
          for (var channel = 0; channel < 4; channel++) {
            final difference = (mesh[i + channel] - direct[i + channel]).abs();
            if (difference > delta) delta = difference;
          }
          if (delta > maxDelta) maxDelta = delta;
          if (delta > 1) pixelsOverOne++;
          if (delta > 0) changedPixels++;
        }
        final label =
            '${edge.toInt()} 物理像素 / ${background == Colors.transparent ? '透明' : '羊皮'}';
        debugPrint(
          '$label：最大 $maxDelta，变化像素 $changedPixels，超过 1 的像素 $pixelsOverOne',
        );
        expect(maxDelta, lessThanOrEqualTo(2), reason: label);
        expect(
          pixelsOverOne,
          lessThanOrEqualTo(direct.length ~/ 400),
          reason: label,
        );
      }
    }
  });
  test('根趾固定UV网格维持共享根基与源图开孔', () async {
    const directory = 'assets/source/magic_tree/fidelity_v1/';
    final layout =
        jsonDecode(await File('${directory}art_layout.json').readAsString())
            as Map<String, dynamic>;
    final detail = (layout['motionDetailSourceDraft'] as List).single as Map;
    final motion =
        (layout['visibleSource']['reviewCandidates'] as List).firstWhere(
              (entry) => entry['id'] == detail['id'],
            )
            as Map;
    final rect = (detail['rect'] as List).cast<int>();
    final anchor = (motion['anchor'] as List).cast<int>();
    final pose = motion['fixedJointMotionDraft'] as Map;
    final fixed = (pose['fixedRadius'] as num).toDouble();
    final full = (pose['fullAngleRadius'] as num).toDouble();
    final source = await File(
      directory + (layout['masterPath'] as String),
    ).readAsBytes();
    final codec = await ui.instantiateImageCodec(source);
    final image = (await codec.getNextFrame()).image;
    addTearDown(() {
      image.dispose();
      codec.dispose();
    });
    const size = 758;
    const cells = 44;
    final scale = size / rect[2];
    final center = Offset(anchor[0] + 0.5, anchor[1] + 0.5);
    final uv = <Offset>[];
    final indices = <int>[];
    for (var y = 0; y <= cells; y++) {
      for (var x = 0; x <= cells; x++) {
        uv.add(
          Offset(rect[0] + x * rect[2] / cells, rect[1] + y * rect[3] / cells),
        );
        if (x == cells || y == cells) continue;
        final i = y * (cells + 1) + x;
        indices.addAll([
          i,
          i + 1,
          i + cells + 2,
          i,
          i + cells + 2,
          i + cells + 1,
        ]);
      }
    }

    Future<Uint8List> renderPose(int degrees, {ui.Image? localTexture}) async {
      final vertices = uv.map((point) {
        final delta = point - center;
        final progress = ((delta.distance - fixed) / (full - fixed)).clamp(
          0.0,
          1.0,
        );
        // 圆外复位，根颈与周围母稿继续共用原位轮廓。
        final outer = ((80 - delta.distance) / 28).clamp(0.0, 1.0);
        final weight =
            progress *
            progress *
            (3 - 2 * progress) *
            outer *
            outer *
            (3 - 2 * outer);
        final angle = degrees * math.pi / 180 * weight;
        final moved =
            center +
            Offset(
              delta.dx * math.cos(angle) - delta.dy * math.sin(angle),
              delta.dx * math.sin(angle) + delta.dy * math.cos(angle),
            );
        return (moved - Offset(rect[0].toDouble(), rect[1].toDouble())) * scale;
      }).toList();
      for (var i = 0; i < indices.length; i += 3) {
        final a = vertices[indices[i]];
        final ab = vertices[indices[i + 1]] - a;
        final ac = vertices[indices[i + 2]] - a;
        expect(ab.dx * ac.dy - ab.dy * ac.dx, greaterThan(0));
      }
      final mesh = ui.Vertices(
        ui.VertexMode.triangles,
        vertices,
        textureCoordinates: localTexture == null
            ? uv
            : uv
                  .map(
                    (point) =>
                        (point -
                            Offset(rect[0].toDouble(), rect[1].toDouble())) *
                        scale,
                  )
                  .toList(),
        indices: indices,
      );
      final shader = ui.ImageShader(
        localTexture ?? image,
        TileMode.clamp,
        TileMode.clamp,
        Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
        filterQuality: FilterQuality.high,
      );
      final recorder = ui.PictureRecorder();
      ui.Canvas(
        recorder,
      ).drawVertices(mesh, BlendMode.srcOver, Paint()..shader = shader);
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(size, size);
      final data = (await rendered.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint8List();
      rendered.dispose();
      picture.dispose();
      mesh.dispose();
      shader.dispose();
      return data;
    }

    final rest = await renderPose(0);
    for (final angle in [-6, 6]) {
      final moved = await renderPose(angle);
      var movedPixels = 0;
      var fixedPixelsOverTwo = 0;
      var gapSamples = 0;
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final point = Offset(
            rect[0] + (x + 0.5) / scale,
            rect[1] + (y + 0.5) / scale,
          );
          final index = (y * size + x) * 4;
          var delta = 0;
          for (var c = 0; c < 4; c++) {
            delta = math.max(delta, (rest[index + c] - moved[index + c]).abs());
          }
          if (delta > 2) movedPixels++;
          if ((point - center).distance <= fixed - 6) {
            if (delta > 2) fixedPixelsOverTwo++;
            if (rest[index + 3] == 0) {
              gapSamples++;
              expect(moved[index + 3], 0);
            }
          }
        }
      }
      expect(movedPixels, greaterThan(100));
      expect(fixedPixelsOverTwo, 0);
      expect(gapSamples, greaterThan(100));
      debugPrint('$angle 度：移动像素 $movedPixels，固定区透明样点 $gapSamples');
    }
    final textures = <ui.Image>[];
    for (final i in [0, 1]) {
      final png = await File(
        'docs/Reports/Codex/二维保真执行/右外根趾UV试验纹理-$i.png',
      ).readAsBytes();
      final codec = await ui.instantiateImageCodec(png);
      final texture = (await codec.getNextFrame()).image;
      addTearDown(() {
        texture.dispose();
        codec.dispose();
      });
      expect((texture.width, texture.height), (size, size));
      textures.add(texture);
    }
    final centroids = <double>[];
    for (final angle in [-6, 0, 6]) {
      final plain = await renderPose(angle, localTexture: textures[0]);
      final detailed = await renderPose(angle, localTexture: textures[1]);
      var changed = 0;
      var totalY = 0;
      var alphaChanged = 0;
      for (var i = 0; i < plain.length; i += 4) {
        if (plain[i + 3] != detailed[i + 3]) alphaChanged++;
        if ([0, 1, 2].any(
          (channel) => (plain[i + channel] - detailed[i + channel]).abs() > 2,
        )) {
          changed++;
          totalY += (i ~/ 4) ~/ size;
        }
      }
      expect(alphaChanged, 0);
      expect(changed, greaterThan(100));
      centroids.add(totalY / changed);
      debugPrint('$angle 度：细纹差分 $changed 像素，透明度差分 $alphaChanged');
    }
    debugPrint('三个姿态的细纹纵向中心：$centroids');
    expect(centroids[1] - centroids[0], greaterThan(1));
    expect(centroids[2] - centroids[1], greaterThan(1));
  });
  test('批准原图实际PNG在原尺寸恒等网格中保真', () async {
    final bytes = await File(
      'assets/source/magic_tree/references/树形正视图.png',
    ).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    addTearDown(() {
      image.dispose();
      codec.dispose();
    });
    final size = Size(image.width.toDouble(), image.height.toDouble());
    expect(
      await render(image, FidelityMode.mesh, size: size),
      await render(image, FidelityMode.canvas, size: size),
    );
  });

  testWidgets('真实RawImage与网格Widget保留同一半透明像素', (tester) async {
    final image = (await tester.runAsync(fixture))!;
    addTearDown(image.dispose);
    final key = GlobalKey();
    Future<List<int>> screenshot(bool raw) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 16,
                height: 16,
                child: raw
                    ? RawImage(
                        image: image,
                        filterQuality: FilterQuality.medium,
                      )
                    : CustomPaint(
                        painter: FidelityPainter(
                          image,
                          mode: FidelityMode.mesh,
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return (await tester.runAsync(() async {
        final output =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await output.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!.buffer.asUint8List().toList();
        output.dispose();
        return bytes;
      }))!;
    }

    expect(await screenshot(true), await screenshot(false));
    await tester.pumpWidget(const SizedBox());
  });

  test('新透明源稿保真并导出可审计的alpha图', () async {
    final source = await File(fidelitySources['transparent']!).readAsBytes();
    final codec = await ui.instantiateImageCodec(source);
    final image = (await codec.getNextFrame()).image;
    addTearDown(() {
      image.dispose();
      codec.dispose();
    });
    final directory = Directory('build/qa/fidelity-native');
    await directory.create(recursive: true);
    for (final filter in [FilterQuality.medium, FilterQuality.high]) {
      for (final scale in [1.0, .5, 2.0]) {
        final label = '${filter.name}-$scale';
        final size = Size(image.width * scale, image.height * scale);
        final expected = await render(
          image,
          FidelityMode.canvas,
          size: size,
          filter: filter,
        );
        final actual = await render(
          image,
          FidelityMode.mesh,
          size: size,
          filter: filter,
        );
        var alphaMax = 0;
        var premultipliedMax = 0;
        for (var i = 0; i < expected.length; i += 4) {
          final difference = (expected[i + 3] - actual[i + 3]).abs();
          if (difference > alphaMax) alphaMax = difference;
          for (var c = 0; c < 3; c++) {
            // rawRgba 已预乘，避免在透明像素上重复乘 alpha。
            final difference = (expected[i + c] - actual[i + c]).abs();
            if (difference > premultipliedMax) premultipliedMax = difference;
          }
        }
        await File('${directory.path}/metrics-$label.json').writeAsString(
          jsonEncode({
            'scale': scale,
            'filter': filter.name,
            'alphaMax': alphaMax,
            'premultipliedMax': premultipliedMax,
          }),
        );
        for (final mode in [FidelityMode.canvas, FidelityMode.mesh]) {
          final recorder = ui.PictureRecorder();
          FidelityPainter(
            image,
            mode: mode,
            filter: filter,
          ).paint(Canvas(recorder), size);
          final picture = recorder.endRecording();
          final output = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          final data = (await output.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          await File(
            '${directory.path}/${mode.name}-$label.png',
          ).writeAsBytes(data.buffer.asUint8List());
          output.dispose();
          picture.dispose();
        }
        expect(alphaMax, lessThanOrEqualTo(1));
        expect(premultipliedMax, lessThanOrEqualTo(2));
      }
    }
  });
}
