import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

// 先导出双亮面候选，再运行 export-fidelity-root-material-candidate.mjs。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('中龄原生四层合成与单图的透明全景和阅读一致', () async {
    const root = 'build/qa/fidelity-execution-baseline';
    final layout =
        jsonDecode(
              await File(
                '$root/middle-layered-fixture/tree_fidelity_middle/tree_art.json',
              ).readAsString(),
            )
            as Map<String, dynamic>;
    final pages = (layout['pages'] as List).cast<Map<String, dynamic>>();
    final source = layout['sourceLayers'] as Map<String, dynamic>;
    int pixels(Map<String, dynamic> page) =>
        (page['width'] as int) * (page['height'] as int);
    final layerIds = source['layers'] as List;
    final base = pages.singleWhere((page) => page['id'] == source['pageId']);
    final layerPixels = pages
        .where((page) => layerIds.contains(page['id']))
        .map(pixels)
        .reduce((a, b) => a + b);
    expect(layerPixels, lessThan(layerIds.length * pixels(base)));
    Future<ByteData> read(String path) async =>
        ByteData.sublistView(await File(path).readAsBytes());
    const viewport = ui.Size(430, 932);
    for (final reading in [false, true]) {
      Future<Uint8List> render(String folder, {required bool split}) async {
        final asset = await IllustratedArtAsset.load(
          '$root/$folder/tree_fidelity_middle/tree_art.json',
          read: (path) {
            expect(split && path.endsWith('/age-base.png'), isFalse);
            return read(path);
          },
          loadReadingDetail: reading,
          readingViewport: viewport,
        );
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)..scale(3);
        if (reading) {
          asset.drawReading(canvas, viewport);
        } else {
          canvas
            ..translate(0, (viewport.height - viewport.width) / 2)
            ..scale(viewport.width / asset.canvas.width);
          asset.draw(canvas);
        }
        final picture = recorder.endRecording();
        try {
          final image = await picture.toImage(1290, 2796);
          try {
            return (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
          } finally {
            image.dispose();
          }
        } finally {
          picture.dispose();
          asset.dispose();
        }
      }

      final plain = await render('middle-flat-fixture', split: false);
      final split = await render('middle-layered-fixture', split: true);
      expect(listEquals(split, plain), isTrue);
    }
  });

  test('阅读高清页保留树体透明度和不规则纸窗', () async {
    const root = 'build/qa/fidelity-execution-baseline';
    const manifest =
        '$root/static-art-candidate-master-material-hole-linear/tree_art.json';
    Future<ByteData> read(String path) async =>
        ByteData.sublistView(await File(path).readAsBytes());

    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    final data =
        jsonDecode(await File(manifest).readAsString()) as Map<String, dynamic>;
    final plaquePatchIds = (data['plaques'] as List)
        .expand((plaque) => [plaque['framePatchId'], plaque['paperPatchId']])
        .toSet();
    final plaquePatches = (data['patches'] as List)
        .where((patch) => plaquePatchIds.contains(patch['id']))
        .toList();
    final plaquePageIds = plaquePatches.map((patch) => patch['pageId']).toSet();
    final isolated = {
      ...data,
      'patches': plaquePatches,
      'pages': (data['pages'] as List)
          .where((page) => plaquePageIds.contains(page['id']))
          .toList(),
      'readingDetail': [],
      'readingDetailWide': [],
    };
    final plaqueAsset = await IllustratedArtAsset.load(
      manifest,
      read: (path) async => path == manifest
          ? ByteData.sublistView(
              Uint8List.fromList(utf8.encode(jsonEncode(isolated))),
            )
          : read(path),
    );
    addTearDown(plaqueAsset.dispose);

    const dpr = 3;
    final report = <Map<String, Object>>[];
    for (final (width, height) in [(360, 800), (430, 932), (900, 1280)]) {
      final viewport = ui.Size(width.toDouble(), height.toDouble());
      for (final view in FidelityReadingView.values) {
        final asset = await IllustratedArtAsset.load(
          manifest,
          read: read,
          loadReadingDetail: true,
          wideReadingDetail: width == 900,
          readingViewport: viewport,
          readingView: view,
        );
        try {
          Future<({ByteData pixels, List<ui.Rect> papers})> render(
            IllustratedArtAsset input, {
            required bool showDetail,
          }) async {
            final recorder = ui.PictureRecorder();
            final canvas = ui.Canvas(recorder)..scale(dpr.toDouble());
            final seats = input.drawReading(
              canvas,
              viewport,
              view: view,
              showDetail: showDetail,
            );
            final picture = recorder.endRecording();
            try {
              final image = await picture.toImage(width * dpr, height * dpr);
              try {
                final pixels = (await image.toByteData(
                  format: ui.ImageByteFormat.rawRgba,
                ))!;
                return (
                  pixels: pixels,
                  papers: seats.values.map((seat) => seat.paper).toList(),
                );
              } finally {
                image.dispose();
              }
            } finally {
              picture.dispose();
            }
          }

          final plain = await render(asset, showDetail: false);
          final detail = await render(asset, showDetail: true);
          final isolatedPlaques = await render(plaqueAsset, showDetail: false);
          final interiors = detail.papers.map((paper) => paper.deflate(3));
          var changed = 0;
          var alphaChanged = 0;
          var alphaPeak = 0;
          var paperSamples = 0;
          var paperChanged = 0;
          for (var y = 0; y < height * dpr; y++) {
            for (var x = 0; x < width * dpr; x++) {
              final index = (y * width * dpr + x) * 4;
              final before = plain.pixels;
              final after = detail.pixels;
              final same = before.getUint32(index) == after.getUint32(index);
              final point = ui.Offset((x + .5) / dpr, (y + .5) / dpr);
              // 外接矩形包括不规则纸窗的透明角，不计入纸面差分。
              if (isolatedPlaques.pixels.getUint8(index + 3) == 255 &&
                  interiors.any((paper) => paper.contains(point))) {
                paperSamples++;
                if (!same) paperChanged++;
              }
              if (same) continue;
              changed++;
              final alphaDelta =
                  (before.getUint8(index + 3) - after.getUint8(index + 3))
                      .abs();
              if (alphaDelta > 0) alphaChanged++;
              if (alphaDelta > alphaPeak) alphaPeak = alphaDelta;
            }
          }
          final label = '$width / ${view.name}';
          expect(changed, greaterThan(0), reason: label);
          expect(paperSamples, greaterThan(1000), reason: label);
          expect(paperChanged, 0, reason: label);
          expect(alphaPeak, lessThanOrEqualTo(1), reason: label);
          if (view == FidelityReadingView.lowerPair) {
            expect(alphaChanged, 0, reason: label);
          }
          report.add({
            'viewport': [width, height],
            'dpr': dpr,
            'view': view.name,
            'pages': asset.pageCount,
            'changed': changed,
            'alphaChanged': alphaChanged,
            'alphaPeak': alphaPeak,
            'paperSamples': paperSamples,
            'paperChanged': paperChanged,
          });
        } finally {
          asset.dispose();
        }
      }
    }
    expect(report, hasLength(9));
    await File(
      '$root/Windows阅读高清页-回归.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(report));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
