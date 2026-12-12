import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_growth.dart';
import 'fidelity_sapling.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('中间龄冠幅与外露幼叶逐帧实绘检查', () async {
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
    const name = String.fromEnvironment('CROWN_RUN', defaultValue: 'after');
    final out = Directory('build/qa/sapling-crown-$name')
      ..createSync(recursive: true);
    final samples = <Map<String, num>>[];
    for (var k = 84; k <= 126; k += 3) {
      final frame = scene.at(k / 300);
      Future<Image> render(bool inner) async {
        final rec = PictureRecorder();
        final c = Canvas(rec)..scale(.5);
        if (inner) frame.young.draw(c, seed);
        frame.surface.draw(c, middle);
        final pic = rec.endRecording();
        final image = await pic.toImage(544, 723);
        pic.dispose();
        return image;
      }

      final tree = await render(true);
      final canopy = await render(false);
      final all = (await tree.toByteData())!,
          outer = (await canopy.toByteData())!;
      var left = 544, right = 0, old = 0, width = 0;
      for (var y = 0; y < 405; y++) {
        for (var x = 0; x < 544; x++) {
          final i = (y * 544 + x) * 4;
          if (outer.getUint8(i + 3) >= 128) {
            if (y < 245) {
              if (x < left) left = x;
              if (x > right) right = x;
            }
          } else if (all.getUint8(i + 3) >= 128 &&
              all.getUint8(i + 1) > all.getUint8(i + 2) + 35) {
            old++;
          }
        }
      }
      width = right - left + 1;
      samples.add({'age': k / 300, 'upperWidth': width, 'exposedWarm': old});
      final data = (await tree.toByteData(format: ImageByteFormat.png))!;
      await File('${out.path}/$k.png').writeAsBytes(data.buffer.asUint8List());
      tree.dispose();
      canopy.dispose();
    }
    await File('${out.path}/metrics.json').writeAsString(jsonEncode(samples));
    expect(
      samples
          .where((r) => r['age']! >= .30 && r['age']! <= .37)
          .map((r) => r['upperWidth']),
      everyElement(greaterThanOrEqualTo(125)),
    );
  });
}
