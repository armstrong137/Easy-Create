import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_bough.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('低右枝从中龄母体内出生，前景遮住基部，独立伸长及展叶', () async {
    Future<Image> load(String name) async {
      final codec = await instantiateImageCodec(
        await File(
          'assets/source/magic_tree/fidelity_v1/raw/$name.png',
        ).readAsBytes(),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(image.dispose);
      return image;
    }

    final trunk = await load('middle-reference-bridge-v1');
    final twig = await load('young-low-right-bough-v1');
    expect([twig.width, twig.height], [1774, 887]);
    final raw = (await twig.toByteData())!;
    final parent = (await trunk.toByteData())!;
    final anchor = const Offset(480, 930);
    int alpha(int x, int y) => parent.getUint8((y * trunk.width + x) * 4 + 3);
    for (var y = 916; y <= 944; y++) {
      for (var x = 466; x <= 494; x++) {
        expect(alpha(x, y), greaterThanOrEqualTo(240));
      }
    }
    expect(raw.getUint8((787 * 1774 + 141) * 4 + 3), greaterThanOrEqualTo(240));
    final strip = PictureRecorder();
    final preview = Canvas(strip)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final counts = <int>[];
    for (var i = -1; i <= 60; i++) {
      final rec = PictureRecorder();
      final canvas = Canvas(rec)..translate(-400, -650);
      final pose = lowRightBough(.42 + .28 * i / 60, anchor);
      if (i <= 0) {
        expect(pose, isNull);
      }
      if (i > 0) {
        expect(pose, isNotNull);
        expect((pose!.root - anchor).distance, lessThan(1e-6));
        expect(pose.minimumArea, greaterThan(0));
        pose.draw(canvas, twig);
      }
      canvas.drawImage(trunk, Offset.zero, Paint());
      final pic = rec.endRecording();
      final frame = await pic.toImage(520, 400);
      pic.dispose();
      final pixels = (await frame.toByteData())!;
      var extra = 0;
      for (var y = 0; y < 400; y++) {
        for (var x = 0; x < 520; x++) {
          final a = pixels.getUint8((y * 520 + x) * 4 + 3);
          if (a >= 128 && alpha(x + 400, y + 650) < 128) extra++;
        }
      }
      counts.add(extra);
      if (i >= 0 && i % 12 == 0) {
        preview.drawImage(frame, Offset(i ~/ 12 * 520.0, 0), Paint());
      }
      frame.dispose();
    }
    expect(counts.take(3), everyElement(0));
    expect(counts[32], greaterThan(0));
    expect(counts.last, greaterThan(counts[32]));
    for (var i = 1; i < counts.length; i++) {
      expect(
        counts[i],
        greaterThanOrEqualTo(counts[i - 1]),
        reason: '第 $i 次露出面积不应倒退',
      );
    }
    final pic = strip.endRecording();
    final output = await pic.toImage(3120, 400);
    pic.dispose();
    final data = await output.toByteData(format: ImageByteFormat.png);
    output.dispose();
    await File(
      'build/qa/bough-growth.png',
    ).writeAsBytes(data!.buffer.asUint8List());
    await File('build/qa/bough-counts.json').writeAsString(counts.toString());
  });
}
