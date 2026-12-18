import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_live_preview.dart';

void main() {
  testWidgets('实时六冠预览播放、暂停、拖动、静止与重播', (tester) async {
    const root =
        'build/qa/fidelity-execution-baseline/mobile-live-canopy/project';
    final files = Directory('$root/tree');
    final textures = <String, ByteData>{};
    for (final file in files.listSync().whereType<File>()) {
      textures['tree/${file.uri.pathSegments.last}'] = ByteData.sublistView(
        file.readAsBytesSync(),
      );
    }
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (message) async {
        final path = utf8.decode(
          message!.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          ),
        );
        return textures[path];
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'flutter/assets',
        null,
      ),
    );
    await tester.binding.setSurfaceSize(const Size(432, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: RepaintBoundary(key: key, child: const LiveTreePreview()),
        ),
      );
      for (var i = 0; i < 150 && find.byType(Slider).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(
      find.byType(Slider),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((w) => w.data)
          .join(' '),
    );
    await tester.pump();
    if (const bool.fromEnvironment('LIVE_VIDEO')) {
      final dir = Directory('build/qa/live-video')..createSync(recursive: true);
      for (var i = 0; i <= 420; i++) {
        if (i > 0) {
          await tester.pump(
            Duration(
              microseconds:
                  (i * 1000000 / 30).round() - ((i - 1) * 1000000 / 30).round(),
            ),
          );
        }
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          image.dispose();
          await File(
            '${dir.path}/${i.toString().padLeft(3, '0')}.png',
          ).writeAsBytes(bytes.buffer.asUint8List());
        });
      }
    } else {
      await tester.pump(const Duration(seconds: 14));
    }
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('树龄 1.00'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.replay));
    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('树龄 0.50'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('树龄 0.50'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(50, 0));
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider)).value, greaterThan(.5));
    await tester.tap(find.text('静止'));
    await tester.pump();
    expect(find.text('展枝'), findsOneWidget);
    await tester.tap(find.text('展枝'));
    await tester.pump();
    await tester.binding.setSurfaceSize(const Size(800, 432));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
