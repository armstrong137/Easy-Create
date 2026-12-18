import 'dart:io';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_bough.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  test('低右枝从中龄母体内出生，前景遮住基部，独立伸长及展叶', () async {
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
  test('中龄母干形变与低右枝共用当前三角，实际根部重叠', () async {
    final trunk = await load('middle-reference-bridge-v1');
    final twig = await load('young-low-right-bough-v1');
    expect([trunk.width, trunk.height], [1088, 1445]);
    final start = middleTrunk(.42), end = middleTrunk(.7);
    expect(start.positions, start.uv);
    expect(start.port, const Offset(480, 930));
    expect((end.port - start.port).distance, greaterThan(20));
    expect(start.minimumAreaTo(end), greaterThan(0));
    // 冠顶抽高，两侧枝梢沿不同方向外展，根盘保持原地。
    const apex = Offset(550, 180),
        left = Offset(230, 700),
        right = Offset(867, 525);
    var previous = start;
    for (final age in [.5, .6, .7]) {
      final pose = middleTrunk(age);
      expect(pose.project(apex).dy, lessThan(previous.project(apex).dy - 8));
      expect(pose.project(left).dx, lessThan(previous.project(left).dx - 6));
      expect(
        pose.project(right).dx,
        greaterThan(previous.project(right).dx + 6),
      );
      for (final root in [const Offset(477, 1279), const Offset(589, 1278)]) {
        expect((pose.project(root) - root).distance, lessThan(.001));
      }
      previous = pose;
    }
    final strip = PictureRecorder();
    final preview = Canvas(strip)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final rows = <Map<String, Object>>[];
    for (var i = 0; i <= 60; i++) {
      final age = .42 + .28 * i / 60;
      final mother = middleTrunk(age);
      final port = mother.port;
      final branch = mother.branch;
      if (i > 0) {
        expect((branch!.root - port).distance, lessThan(1e-6));
        expect(
          (mother.sourceAtPort(branch.root) - start.port).distance,
          lessThan(1e-6),
        );
      }
      Future<Image> render({bool parent = true, bool child = true}) async {
        final rec = PictureRecorder();
        final canvas = Canvas(rec)..translate(-380, -640);
        if (child) branch?.draw(canvas, twig);
        if (parent) mother.draw(canvas, trunk);
        final pic = rec.endRecording();
        final image = await pic.toImage(520, 400);
        pic.dispose();
        return image;
      }

      final parent = await render(child: false);
      final child = await render(parent: false);
      final p = (await parent.toByteData())!, c = (await child.toByteData())!;
      parent.dispose();
      child.dispose();
      final cx = port.dx.floor() - 380, cy = port.dy.floor() - 640;
      var shaft = 0;
      var shared = 0, visible = 0;
      for (var y = 0; y < 400; y++) {
        for (var x = 0; x < 520; x++) {
          final idx = (y * 520 + x) * 4 + 3;
          final a = p.getUint8(idx), b = c.getUint8(idx);
          if ((cx - x).abs() <= 12 && (cy - y).abs() <= 12) {
            expect(a, greaterThanOrEqualTo(240));
            if (b >= 128) shared++;
          }
          if (a < 128 && b >= 128) {
            visible++;
            if (x >= cx + 60 && x < cx + 100) shaft++;
          }
        }
      }
      if (visible > 0) expect(shared, greaterThan(0), reason: 'age=$age');
      rows.add({
        'age': age,
        'x': port.dx,
        'y': port.dy,
        'shared': shared,
        'visible': visible,
        'shaft': shaft / 40,
      });
      if (i % 12 == 0) {
        final frame = await render();
        final dx = i ~/ 12 * 520.0;
        preview.drawImage(frame, Offset(dx, 0), Paint());
        preview.drawImageRect(
          frame,
          Rect.fromCenter(
            center: Offset(cx.toDouble(), cy.toDouble()),
            width: 130,
            height: 80,
          ),
          Rect.fromLTWH(dx, 400, 520, 320),
          Paint(),
        );
        frame.dispose();
      }
    }
    // 360 宽全景中，母干外的承重段平均至少保留 8 个逻辑像素。
    expect(rows.last['shaft'] as double, greaterThanOrEqualTo(8 * 1088 / 360));
    expect(rows.first['visible'], 0);
    expect(rows.last['visible'], greaterThan(0));
    final out = Directory('build/qa')..createSync(recursive: true);
    final pic = strip.endRecording();
    final image = await pic.toImage(3120, 720);
    pic.dispose();
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    await File(
      '${out.path}/bough-moving-trunk.png',
    ).writeAsBytes(png!.buffer.asUint8List());
    await File(
      '${out.path}/bough-moving-trunk.json',
    ).writeAsString(jsonEncode(rows));
  });
}
