import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';

import 'fidelity_candidate_preview.dart';

void main() {
  test('清单提供内收端口时，窄屏阅读保持两席和纸窗尺寸', () async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(Colors.brown, BlendMode.src);
    final picture = recorder.endRecording();
    final pixel = await picture.toImage(1, 1);
    final texture = (await pixel.toByteData(format: ui.ImageByteFormat.png))!;
    pixel.dispose();
    picture.dispose();

    Map<String, Object> patch(String id, int x, int y, int w, int h) => {
      'id': id,
      'pageId': 'pixel',
      'order': 0,
      'restXY': [x, y, x + w, y, x + w, y + h, x, y + h],
      'uvXY': [0, 0, 1, 0, 1, 1, 0, 1],
      'indices': [0, 1, 2, 0, 2, 3],
    };
    Map<String, Object> plaque(String id, String side, int x, int inward) => {
      'id': id,
      'side': side,
      'framePatchId': id,
      'paperPatchId': '$id-paper',
      'framePort': [x, 600],
      'readingPort': [inward, 600],
      'readingBounds': [side == 'left' ? x - 90 : x, 490, 90, 140],
      'readingRingWidth': 90,
      'textBindings': [
        for (final weights in [
          [1, 0, 0],
          [0, 1, 0],
          [0, 0, 1],
        ])
          {'triangle': 0, 'barycentric': weights},
      ],
    };
    final candidate = {
      'schemaVersion': 1,
      'canvas': [1088, 1445],
      'pages': [
        {'id': 'pixel', 'path': 'pixel.png', 'width': 1, 'height': 1},
      ],
      'patches': [
        patch('chapter-b-paper', 216, 500, 72, 100),
        patch('chapter-b', 210, 490, 90, 140),
        patch('section-b-paper', 806, 500, 72, 100),
        patch('section-b', 800, 490, 90, 140),
      ],
      'plaques': [
        plaque('chapter-b', 'left', 300, 500),
        plaque('section-b', 'right', 800, 560),
      ],
      'ports': [],
    };
    final data = ByteData.sublistView(utf8.encode(jsonEncode(candidate)));
    final asset = await IllustratedArtAsset.load(
      'tree_art.json',
      read: (key) async => key.endsWith('.json') ? data : texture,
    );
    addTearDown(asset.dispose);
    final frame = ui.PictureRecorder();
    final seats = asset.drawReading(ui.Canvas(frame), const Size(360, 800));
    frame.endRecording().dispose();
    expect(seats.keys, unorderedEquals(['chapter-b', 'section-b']));
    for (final seat in seats.values) {
      expect(seat.frame.left, greaterThanOrEqualTo(6));
      expect(seat.frame.right, lessThanOrEqualTo(354));
      expect(seat.paper.height, greaterThanOrEqualTo(120));
    }
  });

  testWidgets('独立复验画布避开系统安全区', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.fromLTRB(24, 59, 24, 34)),
          child: FidelityCandidatePreview(),
        ),
      ),
    );
    expect(
      tester.getRect(find.byType(IllustratedArtTree)),
      const Rect.fromLTRB(24, 59, 776, 566),
    );
  });

  testWidgets('承托构图可切回标准阅读，不修改原清单', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FidelityCandidatePreview(controls: true, branchStudy: true),
      ),
    );
    final scene = find.byType(IllustratedArtTree);
    for (final (label, file) in [
      ('承托构图对照', 'tree_branches.json'),
      ('双冠疏枝对照', 'tree_airy.json'),
      ('根盘碎土对照', 'tree_soil.json'),
      ('恢复双冠', 'tree_airy.json'),
      ('恢复原冠', 'tree_branches.json'),
      ('恢复标准阅读', 'tree_art.json'),
    ]) {
      await tester.longPress(scene);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(
        tester.widget<IllustratedArtTree>(scene).manifest,
        'tree_fidelity_candidate/$file',
      );
    }
  });

  testWidgets('独立复验可切换树龄和镜头并收起菜单', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: FidelityCandidatePreview(controls: true)),
    );
    final scene = find.byType(IllustratedArtTree);
    await tester.longPress(scene);
    await tester.pumpAndSettle();
    await tester.tap(find.text('中龄 · 自适应阅读'));
    await tester.pumpAndSettle();
    final middle = tester.widget<IllustratedArtTree>(scene);
    expect(middle.manifest, 'tree_fidelity_middle/tree_art.json');
    expect(middle.readingView, FidelityReadingView.lowerPair);
    expect(find.text('中龄 · 自适应阅读'), findsNothing);

    await tester.longPress(scene);
    await tester.pumpAndSettle();
    await tester.tap(find.text('幼苗 · 全景'));
    await tester.pumpAndSettle();
    final seedling = tester.widget<IllustratedArtTree>(scene);
    expect(seedling.manifest, 'tree_fidelity_seedling/tree_art.json');
    expect(seedling.readingView, isNull);
  });

  testWidgets('同一个阅读镜头可切换原稿、分层和完整场景', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: FidelityCandidatePreview(
          age: 'middle',
          view: FidelityReadingView.upperSection,
          controls: true,
          bundledMasters: true,
        ),
      ),
    );
    final scene = find.byType(IllustratedArtTree);
    for (final label in ['母稿直绘', '分层树体', '完整场景']) {
      await tester.longPress(scene);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      final tree = tester.widget<IllustratedArtTree>(scene);
      expect(tree.readingView, FidelityReadingView.upperSection);
      expect(tree.compareTree, label != '完整场景');
      expect(
        tree.referenceAsset,
        label == '母稿直绘' ? 'tree_fidelity_middle/master.png' : null,
      );
    }
  });

  testWidgets('转屏等待解码时保留上一份树体画笔', (tester) async {
    final texture = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(Colors.brown, ui.BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(1, 1);
      picture.dispose();
      try {
        return (await image.toByteData(format: ui.ImageByteFormat.png))!;
      } finally {
        image.dispose();
      }
    });
    final manifest = ByteData.sublistView(
      Uint8List.fromList(
        utf8.encode('''
{
  "schemaVersion": 1,
  "canvas": [1254, 1254],
  "pages": [
    {"id": "wood", "path": "wood.png", "width": 1, "height": 1},
    {"id": "detail", "path": "detail.png", "width": 1, "height": 1}
  ],
  "readingDetailWide": [{"id": "detail", "rect": [587,912,1,1]}],
  "patches": [{
    "id": "wood", "pageId": "wood", "order": 0,
    "restXY": [620,900,621,900,621,901,620,901],
    "uvXY": [0,0,1,0,1,1,0,1], "indices": [0,1,2,0,2,3]
  }],
  "ports": [], "plaques": []
}
'''),
      ),
    );
    final resizedTexture = Completer<ByteData?>();
    var textureRequests = 0;
    var detailRequests = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final path = const StringCodec().decodeMessage(message);
      if (path == 'resize-fixture/tree_art.json') return manifest;
      if (path == 'resize-fixture/wood.png') {
        textureRequests++;
        return texture;
      }
      if (path == 'resize-fixture/detail.png') {
        detailRequests++;
        return resizedTexture.future;
      }
      return null;
    });
    addTearDown(() {
      if (!resizedTexture.isCompleted) resizedTexture.complete(texture);
      messenger.setMockMessageHandler('flutter/assets', null);
    });
    final scene = find.byType(IllustratedArtTree);
    final paint = find.descendant(
      of: scene,
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.child is SizedBox,
      ),
    );
    await tester.binding.setSurfaceSize(const Size(430, 932));
    tester.view.devicePixelRatio = 3;
    addTearDown(() => tester.binding.setSurfaceSize(null));
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(
          home: IllustratedArtTree(
            manifest: 'resize-fixture/tree_art.json',
            readingView: FidelityReadingView.lowerPair,
          ),
        ),
      );
      for (
        var attempt = 0;
        attempt < 30 && paint.evaluate().isEmpty;
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    final original = tester.widget<CustomPaint>(paint).painter!;

    await tester.binding.setSurfaceSize(const Size(932, 430));
    await tester.pump();
    expect(textureRequests, 1);
    expect(detailRequests, 1);
    expect(paint, findsOneWidget);
    expect(
      tester.widget<CustomPaint>(paint).painter!.shouldRepaint(original),
      isFalse,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    resizedTexture.complete(texture);

    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 30; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
        if (tester
            .widget<CustomPaint>(paint)
            .painter!
            .shouldRepaint(original)) {
          return;
        }
      }
    });
    expect(
      tester.widget<CustomPaint>(paint).painter!.shouldRepaint(original),
      isTrue,
    );
  });
}
