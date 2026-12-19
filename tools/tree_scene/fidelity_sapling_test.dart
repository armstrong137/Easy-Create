import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_growth.dart';
import 'fidelity_sapling.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('幼苗木体与各冠局部发育，原位核对中龄前一帧', () async {
    const dir = 'assets/source/magic_tree/fidelity_v1';
    final ages =
        jsonDecode(
              await File('$dir/current_age_ports.json').readAsString(),
            )['ages']
            as List;
    Future<Image> load(int k) async {
      final codec = await instantiateImageCodec(
        await File('$dir/${ages[k]['source']}').readAsBytes(),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(image.dispose);
      return image;
    }

    final seed = await load(0), middle = await load(1);
    List<Offset> points(int k) => [
      for (final xy in ages[k]['points'])
        Offset(xy[0].toDouble(), xy[1].toDouble()),
    ];
    final bridge = SeedlingBridge(points(0), [
      for (final p in points(1)) p.translate(0, -11),
    ]);
    final scene = SaplingGrowth(
      bridge,
      jsonDecode(await File('$dir/sapling_sections.json').readAsString()),
    );
    final out = Directory('build/qa/sapling')..createSync(recursive: true);
    // 一章一节时中龄冠层还挤在幼苗木轴上，不能把整冠压成一条碎线。
    final first = scene.at(.2);
    Future<Uint8List> firstPixels(bool both) async {
      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      if (both) {
        first.draw(canvas, seed, middle);
      } else {
        first.young.draw(canvas, seed);
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(1088, 1446);
      picture.dispose();
      final pixels = (await image.toByteData())!.buffer.asUint8List();
      image.dispose();
      return pixels;
    }
    final seedOnly = await firstPixels(false);
    final combined = await firstPixels(true);
    var contaminated = 0;
    for (int i = 0; i < combined.length; i += 4) {
      if ((seedOnly[i + 1] - combined[i + 1]).abs() > 32) contaminated++;
    }
    expect(contaminated, 0, reason: '未展枝时不应出现压缩冠层的碎纹');
    // 上枝交接时分别实绘两层，检查幼苗是否从新树皮外露出。
    final leakage = <int>[];
    for (var k = 390; k <= 420; k++) {
      final age = k / 1000;
      final frame = scene.at(age);
      Future<ByteData> render(GrowthMesh mesh, Image source) async {
        final recorder = PictureRecorder();
        mesh.draw(Canvas(recorder)..translate(-360, -300), source);
        final picture = recorder.endRecording();
        final image = await picture.toImage(320, 500);
        picture.dispose();
        final bytes = (await image.toByteData())!;
        image.dispose();
        return bytes;
      }

      final inner = await render(frame.young, seed);
      final outer = await render(frame.surface, middle);
      var exposed = 0;
      for (var j = 3; j < inner.lengthInBytes; j += 4) {
        if (inner.getUint8(j) >= 128 && outer.getUint8(j) < 128) exposed++;
      }
      if (leakage.isNotEmpty) {
        expect(
          exposed,
          lessThanOrEqualTo(leakage.last + 10),
          reason: '树龄 $age 旧层重新穿出',
        );
      }
      if (age >= .40) {
        expect(exposed, lessThanOrEqualTo(32), reason: '树龄 $age 枝间残留');
      }
      leakage.add(exposed);
    }
    await File(
      'build/qa/sapling/leakage.json',
    ).writeAsString(jsonEncode(leakage));
    final areas = <Map<String, num>>[];
    for (var k = 1; k < scene.keys.length; k++) {
      final a = scene.keys[k - 1], b = scene.keys[k];
      expect(a.young.uv, b.young.uv);
      expect(a.uv, b.uv);
      final inner = minArea(a.young, b.young);
      expect(inner, greaterThan(0));
      final outer = minArea(a.surface, b.surface);
      if (k == 1) {
        // 出生首帧宽为零；线性插值下正行距和正增宽保证所有 t>0 面积为正。
        for (var j = 0; j < a.xy.length; j += 5) {
          for (var c = 1; c < 5; c++) {
            expect(a.xy[j + c], a.xy[j]);
            expect(b.xy[j + c].dx, greaterThan(b.xy[j + c - 1].dx));
            expect(b.xy[j + c].dy, b.xy[j].dy);
          }
          if (j > 0) {
            expect(a.xy[j].dy, greaterThan(a.xy[j - 5].dy));
            expect(b.xy[j].dy, greaterThan(b.xy[j - 5].dy));
          }
        }
      } else {
        expect(outer, greaterThan(0));
      }
      areas.add({'to': scene.ages[k], 'inner': inner, 'outer': outer});
    }
    expect(scene.innerMinimumArea, greaterThan(0));
    await File('${out.path}/areas.json').writeAsString(
      jsonEncode({'intervals': areas, 'laterInner': scene.innerMinimumArea}),
    );
    final strip = PictureRecorder();
    final preview = Canvas(strip)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final refRecorder = PictureRecorder();
    (Canvas(refRecorder)..scale(.5)).drawImage(
      middle,
      const Offset(0, -11),
      Paint()..filterQuality = FilterQuality.high,
    );
    final refPic = refRecorder.endRecording();
    final ref = await refPic.toImage(544, 723);
    refPic.dispose();
    final rgba = (await ref.toByteData())!;
    final rows = <Map<String, num>>[];
    ByteData? last;
    for (var i = 0; i <= 60; i++) {
      final age = .18 + .24 * i / 60;
      final rec = PictureRecorder();
      final canvas = Canvas(rec)..scale(.5);
      final frame = scene.at(age);
      if (i > 0) expect(minArea(frame.surface, frame.surface), greaterThan(0));
      expect(
        minArea(frame.young, frame.young),
        greaterThan(0),
        reason: "第$i 帧",
      );
      frame.draw(canvas, seed, middle);
      final pic = rec.endRecording();
      final image = await pic.toImage(544, 723);
      pic.dispose();
      if (i % 12 == 0) {
        preview.drawImage(image, Offset(i ~/ 12 * 544.0, 0), Paint());
      }
      final bytes = (await image.toByteData())!;

      var left = 544, right = 0, bottom = 0;
      var union = 0, common = 0, extra = 0, delta = 0;
      for (var j = 3; j < bytes.lengthInBytes; j += 4) {
        final a = bytes.getUint8(j) >= 128, b = rgba.getUint8(j) >= 128;
        if (a) {
          final x = (j ~/ 4) % 544;
          bottom = j ~/ (544 * 4);
          if (x < left) left = x;
          if (x > right) right = x;
        }
        if (a || b) union++;
        if (a && b) common++;
        if (a && !b) {
          extra++;
        }
        if (last != null && a != (last.getUint8(j) >= 128)) delta++;
      }
      rows.add({
        'age': age,
        'bottom': bottom,
        'width': right - left + 1,
        'iou': common / union,
        'extra': extra,
        'changed': delta,
      });
      last = bytes;
      image.dispose();
    }
    preview.drawImage(ref, const Offset(3264, 0), Paint());
    ref.dispose();
    final p = strip.endRecording();
    final contact = await p.toImage(3808, 723);
    p.dispose();
    final data = await contact.toByteData(format: ImageByteFormat.png);
    contact.dispose();
    await File(
      '${out.path}/strip.png',
    ).writeAsBytes(data!.buffer.asUint8List());
    await File('${out.path}/rows.json').writeAsString(jsonEncode(rows));
    for (final row in rows) {
      expect(row['bottom'], inInclusiveRange(660, 662), reason: row.toString());
    }
    // 半尺寸轮廓允许两像素采样波动，禁止多帧连续缩冠。
    var widest = 0;
    for (var i = 1; i < rows.length; i++) {
      // 同采样密度下不超过旧版最大轮廓变化量。
      expect(
        rows[i]["changed"],
        lessThanOrEqualTo(11513),
        reason: rows[i].toString(),
      );
      final previous = rows[i - 1]["width"]!.toInt();
      if (previous > widest) widest = previous;
      expect(
        widest - rows[i]["width"]!,
        lessThanOrEqualTo(2),
        reason: rows[i].toString(),
      );
      expect(
        (rows[i]['width']! - rows[i - 1]['width']!).abs(),
        lessThanOrEqualTo(12),
        reason: rows[i].toString(),
      );
    }
    expect(rows[59]['iou'], greaterThan(.97));
    expect(rows.last['iou'], greaterThan(.999));
    final twig = await instantiateImageCodec(
      await File('$dir/raw/young-low-right-bough-v1.png').readAsBytes(),
    );
    final branch = (await twig.getNextFrame()).image;
    twig.dispose();
    addTearDown(branch.dispose);
    Future<Image> render(double age) async {
      final recording = PictureRecorder();
      final canvas = Canvas(recording)..scale(.5);
      scene.draw(canvas, age, seed, middle, branch);
      final pic = recording.endRecording();
      final image = await pic.toImage(544, 723);
      pic.dispose();
      return image;
    }

    final seams = <Map<String, num>>[];
    for (final age in [.18, .42]) {
      final left = await render(age - 1e-8);
      final right = await render(age + 1e-8);
      final a = (await left.toByteData())!, b = (await right.toByteData())!;
      left.dispose();
      right.dispose();
      var changed = 0, maxDelta = 0, total = 0, mask = 0;
      for (var k = 0; k < a.lengthInBytes; k++) {
        final diff = (a.getUint8(k) - b.getUint8(k)).abs();
        if (diff > 0) changed++;
        if (diff > maxDelta) maxDelta = diff;
        total += diff;
        if (k % 4 == 3 && (a.getUint8(k) >= 128) != (b.getUint8(k) >= 128)) {
          mask++;
        }
      }
      seams.add({
        'age': age,
        'changedChannels': changed,
        'maxDelta': maxDelta,
        'meanAbs': total / a.lengthInBytes,
        'maskDelta': mask,
      });
    }
    await File('${out.path}/seams.json').writeAsString(jsonEncode(seams));
    for (final row in seams) {
      expect(row['maxDelta'], lessThanOrEqualTo(3));
      expect(row['maskDelta'], lessThan(10));
      expect(row['meanAbs'], lessThan(.05));
    }
    if (const bool.fromEnvironment('EXPORT_FRAMES')) {
      for (var i = 0; i <= 210; i++) {
        final image = await render(i / 300);
        final png = await image.toByteData(format: ImageByteFormat.png);
        image.dispose();
        await File(
          '${out.path}/${i.toString().padLeft(3, '0')}.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      }
    }
  });
}
