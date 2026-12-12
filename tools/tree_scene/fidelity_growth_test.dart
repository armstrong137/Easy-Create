import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_growth.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('幼苗五姿态之间无翻面，根趾不移，枝杈持续上移', () {
    final rest = seedlingPose(0);
    expect(rest.positions, rest.uv);
    for (var i = 1; i < seedlingAges.length; i++) {
      final a = seedlingPose(seedlingAges[i - 1]);
      final b = seedlingPose(seedlingAges[i]);
      expect(minArea(a, b), greaterThan(0));
    }
    var last = rest;
    for (var i = 1; i <= 100; i++) {
      final p = seedlingPose(.18 * i / 100);
      for (var n = 0; n < p.uv.length; n++) {
        if (p.uv[n].dy >= 1200) {
          expect(p.positions[n], rest.positions[n]);
        }
      }
      expect(p.fork.dy, lessThan(last.fork.dy));
      last = p;
    }
  });
  test('区间端点同向但中途反转时拒绝', () {
    expect(minQuadratic(2, -1, 1), lessThan(0));
  });
  test('实际幼苗固定纹素绘制，接点全程覆盖不低于250/255', () async {
    final layout = jsonDecode(
      await File(
        'assets/source/magic_tree/fidelity_v1/art_layout.json',
      ).readAsString(),
    );
    final seed = (layout['staticAgeLandmarks']['ages'] as List).singleWhere(
      (item) => item['id'] == 'seedling',
    );
    final points = [
      for (final xy in seed['points'])
        ui.Offset((xy[0] as num).toDouble(), (xy[1] as num).toDouble()),
    ];
    expect(points, hasLength(6));
    final minimum = List.filled(points.length, 255);
    final codec = await ui.instantiateImageCodec(
      await File(
        'assets/source/magic_tree/fidelity_v1/raw/seedling-short-root-candidate-v1.png',
      ).readAsBytes(),
    );
    final texture = (await codec.getNextFrame()).image;
    codec.dispose();
    addTearDown(texture.dispose);
    final dir = Directory(
      'build/qa/fidelity-execution-baseline/seedling-extension',
    )..createSync(recursive: true);
    for (var i = 0; i <= 150; i++) {
      final age = .18 * i / 150;
      final pose = seedlingPose(age);
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec);
      c.scale(.5);
      c.translate(0, 140);
      pose.draw(c, texture);
      final pic = rec.endRecording();
      final image = await pic.toImage(544, 744);
      pic.dispose();
      try {
        final pixels = (await image.toByteData())!;
        final x = (pose.fork.dx / 2).floor(),
            y = ((pose.fork.dy + 140) / 2).floor();
        expect(
          pixels.getUint8((y * 544 + x) * 4 + 3),
          greaterThanOrEqualTo(250),
          reason: 'age=$age',
        );
        for (var k = 0; k < points.length; k++) {
          final point = pose.project(points[k]);
          if (i == 0) expect((point - points[k]).distance, lessThan(1e-6));
          final index =
              ((point.dy + 140) / 2).floor() * 544 + (point.dx / 2).floor();
          final alpha = pixels.getUint8(index * 4 + 3);
          if (alpha < minimum[k]) minimum[k] = alpha;
          expect(alpha, greaterThanOrEqualTo(224), reason: '第 $i 帧观察点 $k');
        }
        if (i % 30 == 0 || const bool.fromEnvironment('EXPORT_FRAMES')) {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '${dir.path}/${i.toString().padLeft(3, "0")}.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        }
      } finally {
        image.dispose();
      }
    }
    debugPrint('幼苗六个观察点最低覆盖 $minimum');
  });
}
