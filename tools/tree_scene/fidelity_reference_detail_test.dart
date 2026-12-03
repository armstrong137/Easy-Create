import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('实际组件只在可见阅读镜头加载根颈纹理', () async {
    const root = 'build/qa/fidelity-reference-layered/mature';
    const manifest = '$root/tree_art.json';
    final rows = [];
    final papers = <ui.Rect>[];
    for (final (width, height, view) in [
      (430, 932, FidelityReadingView.lowerPair),
      (900, 1280, FidelityReadingView.lowerPair),
      (430, 932, FidelityReadingView.upperChapter),
      (900, 1280, FidelityReadingView.upperChapter),
    ]) {
      final wanted = <String>[];
      final size = ui.Size(width.toDouble(), height.toDouble());
      final art = await IllustratedArtAsset.load(
        manifest,
        read: (key) async {
          wanted.add(Uri.parse(key).pathSegments.last);
          return ByteData.sublistView(await File(key).readAsBytes());
        },
        loadReadingDetail: true,
        readingViewport: size,
        readingView: view,
      );
      try {
        Future<ByteData> draw(bool detail) async {
          final recorder = ui.PictureRecorder();
          final seats = art.drawReading(
            ui.Canvas(recorder)..scale(3),
            size,
            view: view,
            showDetail: detail,
          );
          papers.clear();
          papers.addAll(
            seats.values.map(
              (seat) => ui.Rect.fromCenter(
                center: seat.paper.center,
                width: seat.paper.width / 2,
                height: seat.paper.height / 2,
              ),
            ),
          );
          final picture = recorder.endRecording();
          final image = await picture.toImage(width * 3, height * 3);
          try {
            return (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
          } finally {
            image.dispose();
            picture.dispose();
          }
        }

        final a = await draw(false), b = await draw(true);
        int changed = 0, maxAlpha = 0, maxRgb = 0;
        for (int i = 0; i < a.lengthInBytes; i += 4) {
          maxAlpha = math.max(
            maxAlpha,
            (a.getUint8(i + 3) - b.getUint8(i + 3)).abs(),
          );
          int delta = 0;
          for (int c = 0; c < 3; c++)
            delta = math.max(
              delta,
              (a.getUint8(i + c) - b.getUint8(i + c)).abs(),
            );
          if (delta > 0) changed++;
          maxRgb = math.max(maxRgb, delta);
        }
        var paperChecks = 0;
        for (final paper in papers) {
          for (
            var y = (paper.top * 3).ceil();
            y < (paper.bottom * 3).floor();
            y++
          ) {
            for (
              var x = (paper.left * 3).ceil();
              x < (paper.right * 3).floor();
              x++
            ) {
              final i = (y * width * 3 + x) * 4;
              expect(b.getUint32(i), a.getUint32(i));
              expect(b.getUint8(i + 3), 255);
              paperChecks++;
            }
          }
        }
        expect(paperChecks, greaterThan(0));
        print('纸窗中央采样 $paperChecks');
        final loaded = wanted.contains('root-neck-detail.png');
        rows.add({
          'width': width,
          'view': view.name,
          'loaded': loaded,
          'changed': changed,
          'maxAlpha': maxAlpha,
          'maxRgb': maxRgb,
        });
        expect(maxAlpha, lessThanOrEqualTo(1));
        if (view == FidelityReadingView.lowerPair) {
          expect(loaded, isTrue);
          expect(changed, greaterThan(0));
        }
        if (!loaded) expect(changed, 0);
      } finally {
        art.dispose();
      }
    }
    await File(
      '$root/component-root-detail-audit.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(rows));
    print(rows);
  });
}
