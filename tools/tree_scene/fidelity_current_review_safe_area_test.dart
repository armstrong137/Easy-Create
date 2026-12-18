import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('以两龄资产核对系统安全区内阅读镜头', () async {
    const q = 'build/qa/fidelity-execution-baseline';
    const project = '$q/paired-review/project';
    final rows = <Map<String, Object>>[];
    for (final bundle in ['tree_fidelity_middle', 'tree_fidelity_candidate']) {
      for (final manifest in ['tree_art.json', 'tree_branches.json']) {
        final asset = await IllustratedArtAsset.load(
          '$project/$bundle/$manifest',
          read: (path) async =>
              ByteData.sublistView(await File(path).readAsBytes()),
        );
        try {
          for (final (width, height, x, t, b) in [
            (360, 800, 0, 32, 24),
            (430, 932, 0, 59, 34),
            (844, 390, 44, 0, 21),
            (1024, 600, 34, 20, 24),
            (900, 1280, 24, 42, 34),
            (932, 430, 44, 0, 21),
          ]) {
            final viewport = ui.Size(
              (width - 2 * x).toDouble(),
              (height - t - b).toDouble(),
            );
            for (final view in FidelityReadingView.values) {
              final recorder = ui.PictureRecorder();
              final seats = asset.drawReading(
                ui.Canvas(recorder),
                viewport,
                view: view,
                showDetail: false,
              );
              recorder.endRecording().dispose();
              expect(seats, isNotEmpty);
              for (final entry in seats.entries) {
                final frame = entry.value.frame.shift(
                  ui.Offset(x.toDouble(), t.toDouble()),
                );
                final inside =
                    frame.left >= x - 1e-8 &&
                    frame.right <= width - x + 1e-8 &&
                    frame.top >= math.max(t, 64) - 1e-8 &&
                    frame.bottom <= height - math.max(b, 64) + 1e-8;

                expect(
                  inside,
                  isTrue,
                  reason: "$bundle $viewport $view ${entry.key} $frame",
                );
                expect(entry.value.paper.height, greaterThanOrEqualTo(120));
                expect(entry.value.fontSize, greaterThanOrEqualTo(18));
                rows.add({
                  'bundle': bundle,
                  'manifest': manifest,
                  'width': width,
                  'height': height,
                  'view': view.name,
                  'id': entry.key,
                  'insets': [x, t, x, b],
                  'frame': [frame.left, frame.top, frame.right, frame.bottom],
                  'paperHeight': entry.value.paper.height,
                  'fontSize': entry.value.fontSize,
                  'safe': inside,
                });
              }
            }
          }
        } finally {
          asset.dispose();
        }
      }
    }
    await File(
      '$q/paired-safe-area.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(rows));
  });
}
