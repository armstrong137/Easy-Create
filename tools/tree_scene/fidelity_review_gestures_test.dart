import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';

import 'fidelity_candidate_preview.dart';

void main() {
  if (const bool.fromEnvironment('PAIRED_SUPPORT')) {
    testWidgets('复验包实载纸窗双击与长按菜单共存', (tester) async {
      const root = 'build/qa/fidelity-execution-baseline/paired-review/project';
      const size = Size(430, 839);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        (data) async {
          final path = utf8.decode(
            data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
          if (!path.startsWith('tree_fidelity_candidate/')) return null;
          return ByteData.sublistView(File('$root/$path').readAsBytesSync());
        },
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: FidelityCandidatePreview(
            controls: true,
            branchStudy: true,
            view: FidelityReadingView.lowerPair,
          ),
        ),
      );
      final surface = find.byType(IllustratedReadingSurface);
      for (var n = 0; n < 200 && surface.evaluate().isEmpty; n++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      final art = tester.widget<IllustratedReadingSurface>(surface).asset;
      final rec = ui.PictureRecorder();
      final seats = art.drawReading(Canvas(rec), size);
      rec.endRecording().dispose();
      expect(seats.length, 4);
      for (final entry in seats.entries) {
        final p = entry.value.paper.center;
        await tester.tapAt(p);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(p);
        await tester.pumpAndSettle();
        expect(find.textContaining(entry.key), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }
      await tester.longPressAt(seats.values.first.paper.center);
      await tester.pumpAndSettle();
      expect(find.text('承托构图对照'), findsOneWidget);
    });
  }
}
