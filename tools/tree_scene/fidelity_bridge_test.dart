import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_growth.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('统一全景内幼苗六接点连续抵达中龄实体，接缝两侧同帧检查', () async {
    const dir = 'assets/source/magic_tree/fidelity_v1';
    final ages =
        (jsonDecode(
              await File('$dir/current_age_ports.json').readAsString(),
            )['ages']
            as List);
    List<Offset> points(String id) => [
      for (final xy in ages.singleWhere((a) => a['id'] == id)['points'])
        Offset((xy[0] as num).toDouble(), (xy[1] as num).toDouble()),
    ];
    final source = points('seedling');
    final target = points('middle').map((p) => p.translate(0, -11)).toList();
    final bridge = SeedlingBridge(source, target);
    final start = bridge.at(.18), end = bridge.at(.42);
    expect(minArea(start, end), greaterThan(0));
    for (var k = 0; k < 6; k++) {
      expect((end.project(source[k]) - target[k]).distance, lessThan(.001));
      final p = seedlingPose(.18).project(source[k]);
      final expected =
          Offset(544, 1325) +
          (p - const Offset(523.5, 1316)) * (810 / 1222 * 1088 / 1254);
      expect((start.project(source[k]) - expected).distance, lessThan(.001));
    }
    // 沿弧长同步检查两端，避免只凭六个接点判断整枝已经重合。
    final errors = <String, double>{};
    PathMetric axis(String age, String name) {
      final rows =
          ages.singleWhere((a) => a['id'] == age)['paths'][name] as List;
      return (Path()..addPolygon([
            for (final xy in rows)
              Offset((xy[0] as num).toDouble(), (xy[1] as num).toDouble()),
          ], false))
          .computeMetrics()
          .single;
    }

    for (final name in ['left', 'rootL', 'rootR', 'right']) {
      final a = axis('seedling', name), b = axis('middle', name);
      var peak = 0.0;
      for (var i = 0; i <= 100; i++) {
        final p = end.project(
          a.getTangentForOffset(a.length * i / 100)!.position,
        );
        final q = b
            .getTangentForOffset(b.length * i / 100)!
            .position
            .translate(0, -11);
        final gap = (p - q).distance;
        if (gap > peak) peak = gap;
      }
      errors[name] = peak;
    }
    for (final error in errors.entries) {
      expect(error.value, lessThan(32), reason: error.key);
    }
    final codec = await instantiateImageCodec(
      await File('$dir/${ages.first['source']}').readAsBytes(),
    );
    final texture = (await codec.getNextFrame()).image;
    codec.dispose();
    addTearDown(texture.dispose);
    final middleCodec = await instantiateImageCodec(
      await File(
        '$dir/${ages.singleWhere((a) => a['id'] == 'middle')['source']}',
      ).readAsBytes(),
    );
    final middle = (await middleCodec.getNextFrame()).image;
    middleCodec.dispose();
    addTearDown(middle.dispose);
    final strip = PictureRecorder();
    final preview = Canvas(strip)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final out = Directory('build/qa/bridge')..createSync(recursive: true);
    for (var i = 0; i <= 60; i++) {
      final pose = bridge.at(.18 + .24 * i / 60);
      final rec = PictureRecorder();
      final c = Canvas(rec)..scale(.5);
      pose.draw(c, texture);
      final pic = rec.endRecording();
      final image = await pic.toImage(544, 723);
      pic.dispose();
      final bytes = (await image.toByteData())!;
      for (var k = 0; k < 6; k++) {
        final p = pose.project(source[k]);
        final expected = Offset.lerp(
          start.project(source[k]),
          target[k],
          i / 60,
        )!;
        expect((p - expected).distance, lessThan(.001));
        final alpha = bytes.getUint8(
          ((p.dy / 2).floor() * 544 + (p.dx / 2).floor()) * 4 + 3,
        );
        expect(alpha, greaterThanOrEqualTo(224), reason: '帧 $i 接点 $k');
      }
      if (i % 15 == 0) {
        preview.drawImage(image, Offset(544.0 * (i ~/ 15), 0), Paint());
      }
      if (i == 60) {
        final refRecorder = PictureRecorder();
        final refCanvas = Canvas(refRecorder)..scale(.5);
        refCanvas.drawImage(
          middle,
          const Offset(0, -11),
          Paint()..filterQuality = FilterQuality.high,
        );
        final picture = refRecorder.endRecording();
        final ref = await picture.toImage(544, 723);
        picture.dispose();
        preview.drawImage(ref, const Offset(2720, 0), Paint());
        final rgba = (await ref.toByteData())!;
        var union = 0, overlap = 0;
        for (var n = 3; n < bytes.lengthInBytes; n += 4) {
          final a = bytes.getUint8(n) >= 128, b = rgba.getUint8(n) >= 128;
          if (a || b) union++;
          if (a && b) overlap++;
        }
        ref.dispose();
        await File('${out.path}/audit.json').writeAsString(
          const JsonEncoder.withIndent('  ').convert({
            'maxAxisGapPx': errors,
            'maskIoU': overlap / union,
            'minTriangleArea': minArea(start, end),
          }),
        );
      }
      image.dispose();
    }
    final pic = strip.endRecording();
    final image = await pic.toImage(3264, 723);
    pic.dispose();
    final data = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    await File(
      '${out.path}/bridge.png',
    ).writeAsBytes(data!.buffer.asUint8List());
  });
}
