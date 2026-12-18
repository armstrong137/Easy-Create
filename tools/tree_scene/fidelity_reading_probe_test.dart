import 'dart:ui' show PictureRecorder, ImageByteFormat;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'fidelity_reading_probe.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final bytes = await File(
      'assets/fonts/LXGWWenKaiLite-Medium.ttf',
    ).readAsBytes();
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });
  birthTest();
  if (const bool.fromEnvironment('WIDE_CHAPTERS')) {
    testWidgets('高清四牌缩放转屏后双击必须落在同一纸窗', (tester) async {
      const root =
          'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
      final asset = (await tester.runAsync(
        () => IllustratedArtAsset.load(
          '$root/tree_soil.json',
          read: (path) async =>
              ByteData.sublistView(await File(path).readAsBytes()),
        ),
      ))!;
      addTearDown(asset.dispose);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final hits = <String>[];
      for (final size in const [
        Size(360, 800),
        Size(430, 839),
        Size(900, 1280),
        Size(756, 369),
      ]) {
        await tester.binding.setSurfaceSize(size);
        for (final zoom in [1.0, .5, 0.0]) {
          await tester.pumpWidget(
            IllustratedReadingSurface(
              asset: asset,
              view: FidelityReadingView.lowerPair,
              overview: zoom,
              onOpen: hits.add,
              onSelect: (_) {},
            ),
          );
          final recorder = PictureRecorder();
          final boxes = asset.drawReading(
            Canvas(recorder),
            size,
            overview: zoom,
          );
          recorder.endRecording().dispose();
          expect(boxes.length, size.width > size.height ? 2 : 4);
          if (zoom == 1 && boxes.length == 4) {
            final a =
                boxes['chapter-a']!.paper.bottomCenter - const Offset(0, 4);
            final b = boxes['chapter-b']!.paper.topCenter + const Offset(0, 4);
            expect((a - b).distance, lessThan(100));
            for (final (first, second, expected) in [
              (a, b, <String>[]),
              (b, a, <String>[]),
              (a, a, ['chapter-a']),
              (b, b, ['chapter-b']),
            ]) {
              hits.clear();
              await tester.tapAt(first);
              await tester.pump(const Duration(milliseconds: 80));
              await tester.tapAt(second);
              await tester.pump(const Duration(milliseconds: 350));
              expect(hits, expected, reason: '$size $first → $second');
            }
          }
          for (final entry in boxes.entries) {
            await checkPaper(tester, entry.value.paper, hits, entry.key, size);
          }
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  for (final age in ['middle', 'candidate']) {
    if (const bool.fromEnvironment('PAIRED_SUPPORT')) {
      for (final file in [
        const bool.fromEnvironment('TREE_FIDELITY_BRANCH_STUDY')
            ? 'tree_branches.json'
            : 'tree_art.json',
        if (age == 'candidate') ...['tree_airy.json', 'tree_soil.json'],
      ]) {
        testWidgets('四牌转屏后按真实纸窗双击对应标签 $age $file', (tester) async {
          const root =
              'build/qa/fidelity-execution-baseline/paired-review/project';

          const ids = {
            'chapter-a': 'c9',
            'chapter-b': 'c10',
            'section-a': 's1',
            'section-b': 's2',
          };
          addTearDown(() => tester.binding.setSurfaceSize(null));
          IllustratedArtAsset? previous;
          addTearDown(() => previous?.dispose());
          for (final size in [
            const Size(360, 744),
            const Size(756, 369),
            const Size(430, 839),
            const Size(900, 1280),
          ]) {
            final asset = (await tester.runAsync(
              () => IllustratedArtAsset.load(
                '$root/tree_fidelity_$age/$file',
                readingViewport: size,
                reuse: previous,
                read: (path) async =>
                    ByteData.sublistView(await File(path).readAsBytes()),
              ),
            ))!;
            final hits = <String>[];
            await tester.binding.setSurfaceSize(size);
            await tester.pumpWidget(
              file == 'tree_branches.json' || file == 'tree_art.json'
                  ? FidelityReadingProbe(
                      asset: asset,
                      view: FidelityReadingView.lowerPair,
                      labelIds: ids,
                      onOpen: hits.add,
                    )
                  : IllustratedReadingSurface(
                      asset: asset,
                      view: FidelityReadingView.lowerPair,
                      onOpen: (id) => hits.add(ids[id]!),
                    ),
            );
            previous?.dispose();
            previous = asset;
            final rec = PictureRecorder();
            final seats = asset.drawReading(Canvas(rec), size);
            rec.endRecording().dispose();
            expect(seats.length, size.width > size.height ? 2 : 4);
            for (final seat in seats.entries) {
              await checkPaper(
                tester,
                seat.value.paper,
                hits,
                ids[seat.key]!,
                size,
              );
            }
          }
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
    testWidgets('两种方向逐窗双击并排除透明外角 $age', (tester) async {
      const base =
          'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project';
      final hits = <String>[];
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final view in FidelityReadingView.values) {
        final asset = (await tester.runAsync(
          () => IllustratedArtAsset.load(
            '$base/tree_fidelity_$age/tree_art.json',
            readingView: view,
            readingViewport: const Size(360, 744),
            read: (path) async =>
                ByteData.sublistView(await File(path).readAsBytes()),
          ),
        ))!;
        addTearDown(asset.dispose);
        for (final size in [const Size(360, 744), const Size(756, 369)]) {
          await tester.binding.setSurfaceSize(size);
          await tester.pumpWidget(
            FidelityReadingProbe(asset: asset, view: view, onOpen: hits.add),
          );
          final recorder = PictureRecorder();
          final seats = asset.drawReading(Canvas(recorder), size, view: view);
          recorder.endRecording().dispose();
          expect(seats.length, view == FidelityReadingView.lowerPair ? 2 : 1);
          for (final entry in seats.entries) {
            await checkPaper(tester, entry.value.paper, hits, entry.key, size);
          }
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
}

void birthTest() {
  testWidgets('独立章牌出生时同帧裁剪，其他节牌不变', (tester) async {
    const base =
        'build/qa/fidelity-execution-baseline/mobile-component-review-short-landscape/project';
    const size = Size(360, 744);
    final asset = (await tester.runAsync(
      () => IllustratedArtAsset.load(
        '$base/tree_fidelity_middle/tree_art.json',
        readingViewport: size,
        read: (path) async =>
            ByteData.sublistView(await File(path).readAsBytes()),
      ),
    ))!;
    addTearDown(asset.dispose);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final opened = <String>[];
    Future<void> show(String id) async {
      await tester.pumpWidget(
        FidelityReadingProbe(
          asset: asset,
          view: FidelityReadingView.lowerPair,
          onOpen: opened.add,
          labelIds: {'chapter-b': 'chapter30', 'section-b': id},
          allIds: const {'chapter30', 'old', 'new'},
        ),
      );
    }

    final initial = PictureRecorder();
    final center = asset
        .drawReading(Canvas(initial), size)['section-b']!
        .paper
        .center;
    initial.endRecording().dispose();
    Future<void> tap() async {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 350));
    }

    await tester.pumpWidget(
      FidelityReadingProbe(
        asset: asset,
        view: FidelityReadingView.lowerPair,
        onOpen: opened.add,
        labelIds: const {'chapter-b': 'chapter30', 'section-b': 'old'},
        allIds: const {'chapter30', 'old'},
      ),
    );
    await tap();
    expect(opened, ['old']);
    await show('new');
    await tester.pump(const Duration(milliseconds: 350));
    await tap();
    expect(opened, ['old']);
    await show('new');
    await tester.pump(const Duration(milliseconds: 620));
    await tap();
    await show('old');
    await tap();
    await show('new');
    await tap();
    expect(opened, ['old', 'new', 'old', 'new']);
    await tester.pumpWidget(const SizedBox.shrink());
    final paths = <String, Path>{};
    final frames = <int>[];
    final strip = PictureRecorder();
    final canvas = Canvas(strip)
      ..drawColor(const Color(0xFFF5EAD0), BlendMode.src);
    Rect? section;
    for (final progress in [0.0, .25, .65, .8, 1.0]) {
      final recorder = PictureRecorder();
      final seats = asset.drawReading(
        Canvas(recorder),
        size,
        paperPaths: paths,
        growthProgress: {'chapter-b': progress},
      );
      final picture = recorder.endRecording();
      final bytes = (await tester.runAsync(() async {
        final image = await picture.toImage(360, 744);
        final data = await image.toByteData();
        image.dispose();
        return data!.buffer.asUint8List();
      }))!;
      canvas.save();
      canvas.clipRect(Offset.zero & size);
      canvas.drawPicture(picture);
      canvas.restore();
      canvas.translate(size.width, 0);
      picture.dispose();
      frames.add(Object.hashAll(bytes));
      section ??= paths['section-b']!.getBounds();
      expect(paths['section-b']!.getBounds(), section);
      final paper = seats['chapter-b']!.paper;
      if (progress <= .65) {
        expect(paths.containsKey('chapter-b'), false);
      } else {
        final path = paths['chapter-b']!;
        expect(path.contains(paper.bottomCenter - const Offset(0, 30)), true);
        expect(
          path.contains(paper.topCenter + const Offset(0, 30)),
          progress == 1,
        );
      }
    }
    final result = strip.endRecording();
    if (const bool.fromEnvironment('EXPORT_FRAMES')) {
      await tester.runAsync(() async {
        final image = await result.toImage(1800, 744);
        final png = await image.toByteData(format: ImageByteFormat.png);
        image.dispose();
        await File(
          'build/qa/reading-birth.png',
        ).writeAsBytes(png!.buffer.asUint8List());
      });
    }
    result.dispose();
    expect(frames.toSet(), hasLength(5));
  });
}

Future<void> checkPaper(
  WidgetTester tester,
  Rect paper,
  List<String> hits,
  String id,
  Size size,
) async {
  final inner = Rect.fromCenter(
    center: paper.center,
    width: paper.width * .55,
    height: paper.height * .55,
  );
  Future<void> check(Offset p, bool inside) async {
    hits.clear();
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 350));
    expect(hits, inside ? [id] : <String>[], reason: '$size $id $p');
  }

  for (final p in [
    paper.center,
    inner.topLeft,
    inner.topRight,
    inner.bottomLeft,
    inner.bottomRight,
  ]) {
    await check(p, true);
  }
  for (final p in [
    paper.topLeft,
    paper.topRight,
    paper.bottomLeft,
    paper.bottomRight,
  ]) {
    await check(Offset.lerp(p, paper.center, .005)!, false);
  }
}
