import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

import 'fidelity_canopy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('用当前复验包四张分层页核对成熟挂点与前冠遮挡', () async {
    const root = 'assets/source/magic_tree/fidelity_v1';
    const pack =
        'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project/tree_fidelity_candidate';
    final art = jsonDecode(File('$pack/tree_art.json').readAsStringSync());
    final layout = jsonDecode(File('$root/art_layout.json').readAsStringSync());
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    expect(art['masterSha256'], FidelityCanopy.masterSha256);
    final layers = art['sourceLayers'];
    final rec = PictureRecorder();
    final canvas = Canvas(rec)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final samples = <String, int Function(Offset)>{};
    for (final String name in layers['layers']) {
      final codec = await instantiateImageCodec(
        File('$pack/$name.png').readAsBytesSync(),
      );
      final page = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(page.dispose);
      final xy = layers['offsets'][name];
      final origin = Offset(xy[0].toDouble(), xy[1].toDouble());
      canvas.drawImage(page, origin, Paint());
      final pixels = (await page.toByteData())!;
      samples[name] = (point) {
        final p = point - origin;
        if (p.dx < 0 || p.dy < 0 || p.dx >= page.width || p.dy >= page.height) {
          return 0;
        }
        return pixels.getUint8(
          (p.dy.floor() * page.width + p.dx.floor()) * 4 + 3,
        );
      };
    }
    final ports = jsonDecode(
      File('$root/current_age_ports.json').readAsStringSync(),
    )['ages'].last;
    expect(ports['sha256'], art['masterSha256']);
    // 共享层混有叶片，仅以确认过的木轴窄带作为支持证据。
    final axes = [
      const [
        Offset(463, 1114),
        Offset(467, 1033),
        Offset(455, 966),
        Offset(430, 886),
        Offset(478, 839),
        Offset(506, 786),
        Offset(508, 732),
        Offset(488, 677),
        Offset(474, 618),
        Offset(455, 556),
      ],
      const [Offset(500, 740), Offset(500, 600)],
      for (final side in ['left', 'right'])
        [
          for (final p in ports['paths'][side])
            Offset(p[0].toDouble(), p[1].toDouble()),
        ],
      const [Offset(445, 399), Offset(426, 361), Offset(419, 338)],
      const [Offset(530, 464), Offset(559, 441), Offset(580, 424)],
    ];
    bool wood(Offset p) {
      for (final axis in axes) {
        for (var i = 1; i < axis.length; i++) {
          final d = axis[i] - axis[i - 1], v = p - axis[i - 1];
          final t = ((d.dx * v.dx + d.dy * v.dy) / d.distanceSquared).clamp(
            0.0,
            1.0,
          );
          if ((v - d * t).distance <= 5) return true;
        }
      }
      return false;
    }

    const colors = {
      'wood': 0xff00f6ac,
      'shared': 0xffffbd22,
      'rear': 0xff7fb6ff,
      'front': 0xffb480ff,
      'gap': 0xfffa4463,
    };
    final counts = <String, Map<String, int>>{};
    final rows = <Map<String, dynamic>>[];
    for (var i = 999; i >= 0; i--) {
      final p = tree.port(i);
      final alpha = samples.values
          .map((get) => get(p))
          .reduce((a, b) => a > b ? a : b);
      final layer = samples.entries
          .where((e) => e.value(p) >= 248)
          .lastOrNull
          ?.key;
      final state = switch (layer) {
        'left-middle-crown' || 'right-front-crown' => 'front',
        'rear-crown' => 'rear',
        'shared-wood-and-foliage' => wood(p) ? 'wood' : 'shared',
        null => 'gap',
        _ => throw StateError('未知图层 $layer'),
      };
      final scope = i < 10
          ? 'trunk'
          : i == 10
          ? 'root'
          : i <= 14
          ? 'first'
          : 'deep';
      (counts[scope] ??= {}).update(state, (n) => n + 1, ifAbsent: () => 1);
      rows.add({
        'index': i,
        'xy': [p.dx, p.dy],
        'layer': layer,
        'alpha': alpha,
        'support': state,
      });
      final radius = i <= 14 ? 7.0 : 2.0;
      canvas.drawCircle(
        p,
        radius + 1,
        Paint()..color = const Color(0xff181010),
      );
      canvas.drawCircle(p, radius, Paint()..color = Color(colors[state]!));
    }
    final pic = rec.endRecording();
    final image = await pic.toImage(1088, 1446);
    pic.dispose();
    final png = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    Directory('build/qa/current-assets').createSync(recursive: true);
    const out = 'build/qa/current-assets/canopy-visibility';
    File('$out.png').writeAsBytesSync(png!.buffer.asUint8List());
    File('$out.json').writeAsStringSync(
      jsonEncode({
        'layoutSha256': tree.layoutSha256,
        'counts': counts,
        'ports': rows.reversed.toList(),
      }),
    );
    expect(counts['trunk']!['wood'], 10);
    expect(counts['root']!['wood'], 1);
    expect(counts['first']!['wood'], 4);
  });
}
