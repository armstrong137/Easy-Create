import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('三龄复验包实际全景与同镜头对照，三种阅读镜头分别统计补绘', () async {
    const paired = bool.fromEnvironment('PAIRED_SUPPORT');
    const branches = bool.fromEnvironment('TREE_FIDELITY_BRANCH_STUDY');
    const root = paired
        ? 'build/qa/fidelity-execution-baseline/paired-review/project'
        : 'build/qa/fidelity-execution-baseline/mobile-component-review-full-uv/project';
    final out = Directory(
      branches
          ? 'build/qa/branch-full-uv'
          : paired
          ? 'build/qa/paired-full-uv'
          : 'build/qa/full-uv-views',
    )..createSync(recursive: true);
    Future<ByteData> read(String path) async =>
        ByteData.sublistView(await File(path).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('$root/LXGWWenKaiLite-Medium.ttf'))).load();
    final rows = <Map<String, dynamic>>[];
    for (final age in ['seedling', 'middle', 'candidate']) {
      final dir = '$root/tree_fidelity_$age';
      final seed = age == 'seedling';
      final codec = await instantiateImageCodec(
        await File('$dir/${seed ? 'age-base' : 'master'}.png').readAsBytes(),
      );
      final master = (await codec.getNextFrame()).image;
      codec.dispose();
      Image? grounded;
      if (age == 'candidate') {
        final shadowCodec = await instantiateImageCodec(
          await File('$dir/ground-contact.png').readAsBytes(),
        );
        final shadow = (await shadowCodec.getNextFrame()).image;
        shadowCodec.dispose();
        final rec = PictureRecorder();
        Canvas(rec)
          ..drawImage(shadow, const Offset(0, 1278), Paint())
          ..drawImage(master, Offset.zero, Paint());
        final picture = rec.endRecording();
        grounded = await picture.toImage(master.width, master.height);
        picture.dispose();
        shadow.dispose();
      }
      try {
        for (final size in [
          const Size(360, 744),
          const Size(756, 369),
          const Size(430, 839),
          if (paired && !seed) const Size(900, 1280),
        ]) {
          for (final view in [null, if (!seed) ...FidelityReadingView.values]) {
            if (size.width == 900 && view != FidelityReadingView.lowerPair) {
              continue;
            }
            final art = await IllustratedArtAsset.load(
              '$dir/${branches && !seed && view == FidelityReadingView.lowerPair ? "tree_branches" : "tree_art"}.json',
              read: read,
              loadReadingDetail: view != null,
              readingViewport: size,
              readingView: view ?? FidelityReadingView.lowerPair,
            );
            try {
              final id =
                  '$age-${size.width.toInt()}-${view?.name ?? "overview"}';
              const titles = {
                'chapter-a': '第一章',
                'chapter-b': '第二章',
                'section-a': '第一节',
                'section-b': '第二节',
              };
              Future<ByteData> draw(String mode) async {
                final rec = PictureRecorder();
                final c = Canvas(rec)..scale(3);
                if (mode == 'master' || mode == 'rest' || mode == 'ground') {
                  art.drawComparison(
                    c,
                    size,
                    view: view,
                    master: mode == 'master'
                        ? master
                        : mode == 'ground'
                        ? grounded
                        : null,
                  );
                } else if (view == null) {
                  final scale = math.min(
                    size.width / art.canvas.width,
                    size.height / art.canvas.height,
                  );
                  c.translate(
                    (size.width - art.canvas.width * scale) / 2,
                    art.overviewTop(size, scale),
                  );
                  c.scale(scale);
                  art.draw(
                    c,
                    includePlaques: mode == 'scene',
                    activePlaques: const {'chapter-b', 'section-b'},
                    titles: titles,
                  );
                } else {
                  art.drawReading(
                    c,
                    size,
                    view: view,
                    showDetail: mode == 'detail',
                    activePlaques: const {'chapter-b', 'section-b'},
                    titles: titles,
                  );
                }
                final pic = rec.endRecording();
                final img = await pic.toImage(
                  (size.width * 3).round(),
                  (size.height * 3).round(),
                );
                pic.dispose();
                final data = (await img.toByteData())!;
                if (size.width == 430 || mode == 'detail' || mode == 'scene') {
                  final png = await img.toByteData(format: ImageByteFormat.png);
                  await File(
                    '${out.path}/$id-$mode.png',
                  ).writeAsBytes(png!.buffer.asUint8List());
                }
                img.dispose();
                return data;
              }

              final a = await draw('master'),
                  b = await draw('rest'),
                  c = await draw('plain'),
                  d = view == null ? c : await draw('detail');
              final expected = grounded == null ? a : await draw('ground');
              final scene = view == null ? await draw('scene') : null;
              var plaquePixels = 0;
              final diff = ByteData(a.lengthInBytes);
              var rest = 0, changed = 0, alpha = 0, overview = 0, shadow = 0;
              for (var i = 0; i < a.lengthInBytes; i += 4) {
                if (scene != null && scene.getUint32(i) != c.getUint32(i)) {
                  plaquePixels++;
                }
                final mismatch = expected.getUint32(i) != b.getUint32(i);
                final contact = a.getUint32(i) != expected.getUint32(i);
                final drift = view == null && b.getUint32(i) != c.getUint32(i);
                final detail = c.getUint32(i) != d.getUint32(i);
                if (mismatch) rest++;
                if (contact) shadow++;
                if (drift) overview++;
                if (detail) changed++;
                // 红色误差优先于青色补绘和金色接地影，黑色为无差异。
                diff.setUint32(
                  i,
                  mismatch || drift
                      ? 0xff0000ff
                      : detail
                      ? 0x00ffffff
                      : contact
                      ? 0xffc040ff
                      : 0x000000ff,
                );
                alpha = math.max(
                  alpha,
                  (c.getUint8(i + 3) - d.getUint8(i + 3)).abs(),
                );
              }
              final ready = Completer<Image>();
              decodeImageFromPixels(
                diff.buffer.asUint8List(),
                (size.width * 3).round(),
                (size.height * 3).round(),
                PixelFormat.rgba8888,
                ready.complete,
              );
              final map = await ready.future;
              final bytes = await map.toByteData(format: ImageByteFormat.png);
              map.dispose();
              await File(
                '${out.path}/$id-diff.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              rows.add({
                'id': id,
                'rest': rest,
                'shadow': shadow,
                'overview': overview,
                if (scene != null) 'plaques': plaquePixels,
                'detail': changed,
                'alpha': alpha,
              });
            } finally {
              art.dispose();
            }
          }
        }
      } finally {
        grounded?.dispose();
        master.dispose();
      }
    }
    await File(
      '${out.path}/results.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(rows));
    for (final row in rows) {
      expect(row['overview'], 0, reason: row.toString());
      expect(row['rest'], 0, reason: row.toString());
      if (row.containsKey('plaques')) {
        expect(
          row['plaques'],
          row['id'].startsWith('seedling') ? equals(0) : greaterThan(0),
          reason: row.toString(),
        );
      }
      if (!row['id'].endsWith('overview')) {
        expect(row['detail'], greaterThan(0), reason: row.toString());
      }
      expect(row['alpha'], lessThanOrEqualTo(1), reason: row.toString());
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
