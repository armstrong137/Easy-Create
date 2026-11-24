import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

const root = 'build/qa/fidelity-execution-baseline/';
const width = 230;
const height = 235;
const bounds = ui.Rect.fromLTWH(0, 0, 230, 235);

Future<ui.Image> load(String path) async {
  final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<ui.Image> render(
  void Function(ui.Canvas) draw, {
  int density = 3,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(
      0,
      0,
      width * density.toDouble(),
      height * density.toDouble(),
    ),
  );
  canvas.scale(density.toDouble());
  draw(canvas);
  final picture = recorder.endRecording();
  final result = await picture.toImage(width * density, height * density);
  picture.dispose();
  return result;
}

void mesh(
  ui.Canvas canvas,
  ui.Image wood,
  double lift,
  ui.BlendMode blend, {
  bool refine = false,
}) {
  final uv = <ui.Offset>[];
  final points = <ui.Offset>[];
  final indices = <int>[];
  for (final y in [0.0, 117.0, 235.0]) {
    for (var x = 0; x <= width; x += 23) {
      final t = ((x - 20) / 210).clamp(0.0, 1.0);
      uv.add(ui.Offset(x.toDouble(), y));
      points.add(
        ui.Offset(x.toDouble(), y - lift * t * t + (y - 132) * lift * t / 200),
      );
    }
  }
  for (var row = 0; row < 2; row++) {
    for (var column = 0; column < 10; column++) {
      final a = row * 11 + column;
      indices.addAll([a, a + 1, a + 12, a, a + 12, a + 11]);
    }
  }
  if (refine) {
    final original = List<int>.of(indices);
    indices.clear();
    final midpoints = <int, int>{};
    int midpoint(int a, int b) {
      final key = (a < b ? a * 100 + b : b * 100 + a);
      return midpoints.putIfAbsent(key, () {
        final i = points.length;
        points.add((points[a] + points[b]) / 2);
        uv.add((uv[a] + uv[b]) / 2);
        return i;
      });
    }

    for (var i = 0; i < original.length; i += 3) {
      final a = original[i], b = original[i + 1], c = original[i + 2];
      final ab = midpoint(a, b), bc = midpoint(b, c), ca = midpoint(c, a);
      indices.addAll([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]);
    }
  }
  final identity = Float64List.fromList([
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
  ]);
  final shader = ui.ImageShader(
    wood,
    ui.TileMode.clamp,
    ui.TileMode.clamp,
    identity,
  );
  final vertices = ui.Vertices(
    ui.VertexMode.triangles,
    points,
    textureCoordinates: uv,
    indices: indices,
  );
  canvas.drawVertices(
    vertices,
    ui.BlendMode.srcOver,
    ui.Paint()
      ..shader = shader
      ..blendMode = blend
      ..filterQuality = ui.FilterQuality.low,
  );
  vertices.dispose();
  shader.dispose();
}

Future<Uint8List> raw(ui.Image image) async => (await image.toByteData(
  format: ui.ImageByteFormat.rawRgba,
))!.buffer.asUint8List();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('低枝网格在原位保留纹理并驱动同帧遮挡', () async {
    final shared = await load('${root}static-art-candidate/wood-shared.png');
    // 由导出的共享木页提取原位裁区。路径用于这组局部遮挡对照。
    final wood = await render((canvas) {
      canvas.translate(-675, -560);
      final crop = ui.Path()
        ..moveTo(675, 717)
        ..lineTo(693, 693)
        ..lineTo(725, 676)
        ..lineTo(746, 674)
        ..lineTo(777, 666)
        ..lineTo(807, 653)
        ..lineTo(839, 641)
        ..lineTo(875, 610)
        ..lineTo(905, 598)
        ..lineTo(905, 795)
        ..lineTo(675, 795)
        ..close();
      canvas.clipPath(crop);
      canvas.drawImage(shared, const ui.Offset(0, 17), ui.Paint());
    }, density: 1);
    shared.dispose();
    final leaf = await load('assets/tree_scene/illustrated/leaf_detail.png');
    final reference = await render(
      (c) => c.drawImage(
        wood,
        ui.Offset.zero,
        ui.Paint()..filterQuality = ui.FilterQuality.low,
      ),
    );
    final rest = await render((c) => mesh(c, wood, 0, ui.BlendMode.srcOver));
    final orig = await raw(reference);
    final raster = await raw(rest);
    var zeroChanged = 0;
    var maxDelta = 0;
    for (var i = 0; i < orig.length; i += 4) {
      var changed = false;
      for (var channel = 0; channel < 4; channel++) {
        final delta = (orig[i + channel] - raster[i + channel]).abs();
        if (delta > maxDelta) maxDelta = delta;
        changed |= delta != 0;
      }
      if (changed) zeroChanged++;
    }
    debugPrint('原位差异像素=$zeroChanged 最大通道差=$maxDelta');
    for (final lift in [0.0, 8.0, 16.0, 24.0]) {
      final originalMesh = await render(
        (c) => mesh(c, wood, lift, ui.BlendMode.srcOver),
      );
      final refinedMesh = await render(
        (c) => mesh(c, wood, lift, ui.BlendMode.srcOver, refine: true),
      );
      final coarse = await raw(originalMesh), refined = await raw(refinedMesh);
      var changedBytes = 0;
      var biggest = 0;
      for (var i = 0; i < coarse.length; i++) {
        final delta = (coarse[i] - refined[i]).abs();
        if (delta > 0) changedBytes++;
        if (delta > biggest) biggest = delta;
      }
      debugPrint('三角细分幅度=$lift 差异通道=$changedBytes 最大差=$biggest');
      expect(biggest, lessThanOrEqualTo(1));
      originalMesh.dispose();
      refinedMesh.dispose();
      final rendered = <ui.Image>[];
      for (final moving in [false, true]) {
        final image = await render((c) {
          c.drawColor(const ui.Color(0xfff5ead0), ui.BlendMode.src);
          mesh(c, wood, lift, ui.BlendMode.srcOver);
          c.saveLayer(bounds, ui.Paint());
          c.save();
          c.translate(105, 59);
          c.rotate(2.25);
          c.scale(.23);
          c.drawImage(leaf, const ui.Offset(-259, -427), ui.Paint());
          c.restore();
          mesh(c, wood, moving ? lift : 0, ui.BlendMode.dstOut);
          c.restore();
        });
        rendered.add(image);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '${root}Flutter高密度低枝-${lift.toInt()}-${moving ? "随形" : "固定"}.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      }
      final a = await raw(rendered[0]), b = await raw(rendered[1]);
      var changed = 0;
      for (var i = 0; i < a.length; i += 4) {
        if ([0, 1, 2, 3].any((k) => a[i + k] != b[i + k])) changed++;
      }
      debugPrint('弯曲幅度=$lift 遮挡差异像素=$changed');
      expect(changed, lift == 0 ? 0 : greaterThan(0));
      for (final image in rendered) {
        image.dispose();
      }
    }
    expect(zeroChanged, 0);
    reference.dispose();
    rest.dispose();
    wood.dispose();
    leaf.dispose();
  });
}
