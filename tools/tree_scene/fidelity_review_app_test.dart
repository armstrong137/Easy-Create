import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'fidelity_book_growth.dart';
import 'dart:ui' show PictureRecorder;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'package:novel_app/presentation/section/section_page.dart';
import 'fidelity_review_app.dart';
import 'fidelity_reading_probe.dart';

void main() {
  testWidgets('独立包入口实载、改章名、进入小节及全景返回', (tester) async {
    const root = 'build/qa/fidelity-execution-baseline/live-review/project';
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
    await tester.runAsync(() async {
      final bytes = await File(
        'assets/fonts/LXGWWenKaiLite-Medium.ttf',
      ).readAsBytes();
      await (FontLoader(
        'LXGWWenKai',
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    });
    await tester.pumpWidget(const FidelityReviewApp());
    final surface = find.byType(IllustratedReadingSurface);
    for (var i = 0; i < 300 && surface.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.textContaining('复验加载失败'), findsNothing);
    IllustratedReadingSurface current() =>
        tester.widget<IllustratedReadingSurface>(surface);
    final scene = current();
    expect(scene.titles, {
      'chapter-b': '第30章',
      'section-a': '第2节',
      'section-b': '第3节',
    });
    final rec = PictureRecorder();
    final seats = scene.asset.drawReading(
      Canvas(rec),
      size,
      chapterPort: scene.chapterPort,
      titles: scene.titles,
      onlyAssigned: true,
    );
    rec.endRecording().dispose();
    final p = seats['chapter-b']!.paper.center;
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(p);
    await tester.pumpAndSettle();
    expect(find.text('重命名这一章'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '夜航');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '夜航');
    await tester.tapAt(seats['section-b']!.paper.center);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).initialTitle,
      '第3节',
    );
    expect(find.textContaining('第30章 · 第3节'), findsWidgets);
    Navigator.of(tester.element(find.byType(SectionPage))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('全景'));
    await tester.pumpAndSettle();
    expect(current().overview, 1);
    await tester.tap(find.text('返回章节'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '夜航');
    await tester.tap(find.text('新增章'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(current().titles, {'chapter-b': '第31章'});
    final start = current().chapterPort!;
    await tester.pump(const Duration(milliseconds: 350));
    final middle = current().chapterPort!;
    expect((middle - start).distance, greaterThan(1));
    expect(current().progress['chapter-b'], closeTo(.25, .03));
    await tester.pumpAndSettle();
    final end = current().chapterPort!;
    expect((end - middle).distance, greaterThan(1));
    expect(current().progress['chapter-b'], 1);
    await tester.tap(find.text('新增节'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(current().titles['section-b'], '第一节');
    expect(current().chapterPort, end);
    expect(current().progress['section-b'], 0);
    await tester.pumpAndSettle();
    expect(current().progress['section-b'], 1);
    await tester.dragFrom(const Offset(80, 420), const Offset(0, 110));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '夜航');
    await tester.dragFrom(const Offset(80, 420), const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(current().chapterPort, end);
    expect(current().progress.values, everyElement(1.0));
    await tester.tap(find.text('生长书'));
    for (var n = 0; n < 300 && find.text('树龄 0%').evaluate().isEmpty; n++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(surface, findsNothing);
    expect(find.text('树龄 0%'), findsOneWidget);
    final film = PictureRecorder();
    final grid = Canvas(film)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    void capture(int i) {
      final paint = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is BookGrowthPainter,
        ),
      );
      final painter = paint.painter as BookGrowthPainter;
      expect(painter.age, closeTo(i / 10, .001));
      grid.save();
      grid.translate((i % 4) * 258.0, (i ~/ 4) * 348.0);
      grid.clipRect(Offset.zero & const Size(258, 348));
      painter.paint(grid, const Size(258, 348));
      grid.restore();
    }

    capture(0);
    final pages =
        (tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (w) =>
                            w is CustomPaint && w.painter is BookGrowthPainter,
                      ),
                    )
                    .painter
                as BookGrowthPainter)
            .assets;
    await tester.runAsync(() async {
      for (var count = 1; count < 10; count++) {
        final tree = pages.reading(count / 10);
        final rec = PictureRecorder();
        tree.draw(Canvas(rec));
        final picture = rec.endRecording();
        final image = await picture.toImage(1088, 1446);
        picture.dispose();
        final bytes = (await image.toByteData())!;
        image.dispose();
        for (final entry in tree.ports.entries) {
          // 一章才能新增节，两节才能占用上节牌。
          if (count < 2 && entry.key != 'chapter-b') continue;
          if (count < 3 && entry.key == 'section-a') continue;
          final p = entry.value;
          final alpha = bytes.getUint8(
            (p.dy.round() * 1088 + p.dx.round()) * 4 + 3,
          );
          expect(
            alpha,
            greaterThanOrEqualTo(200),
            reason: '节点 $count 挂点 ${entry.key}',
          );
        }
      }
    });
    for (var i = 1; i <= 10; i++) {
      await tester.tap(find.text(i.isOdd ? '新增章' : '新增节'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('树龄 ${i * 10 - 5}%'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('树龄 ${i * 10}%'), findsOneWidget);
      capture(i);
      if (i == 1 || i == 2 || i == 4 || i == 7) {
        await tester.tap(find.text('进入阅读'));
        await tester.pumpAndSettle();
        expect(current().titles['chapter-b'], '第${(i + 1) ~/ 2}章');
        expect(current().titles['section-b'], i.isEven ? '第一节' : null);
        final frame = current();
        expect(frame.drawCurrentTree, isNotNull);
        final record = PictureRecorder();
        final canvas = Canvas(record)
          ..drawColor(const Color(0xfff5ead0), BlendMode.src);
        final paper = frame.asset.drawReading(
          canvas,
          size,
          titles: frame.titles,
          onlyAssigned: true,
          drawCurrentTree: frame.drawCurrentTree,
        );
        expect(paper.keys, unorderedEquals(frame.titles.keys));
        final shot = record.endRecording();
        await tester.runAsync(() async {
          final img = await shot.toImage(430, 839);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'build/qa/early-read-$i.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          img.dispose();
        });
        shot.dispose();
        expect(paper['chapter-b']!.paper.height, greaterThanOrEqualTo(120));
        if (i == 2) {
          final assigned = tester
              .widget<FidelityReadingProbe>(find.byType(FidelityReadingProbe))
              .labelIds['section-b'];
          await tester.tapAt(paper['section-b']!.paper.center);
          await tester.pump(const Duration(milliseconds: 350));
          await tester.pumpAndSettle();
          expect(find.byType(SectionPage), findsOneWidget);
          final page = tester.widget<SectionPage>(find.byType(SectionPage));
          expect('section:${page.sectionId}', assigned);
          expect(page.initialTitle, '第一节');
          Navigator.of(tester.element(find.byType(SectionPage))).pop();
          await tester.pumpAndSettle();
        }
        if (i == 4) {
          await tester.dragFrom(const Offset(80, 420), const Offset(0, 110));
          await tester.pumpAndSettle();
          expect(current().titles['chapter-a'], '第1章');
          expect(current().activePlaques, contains('chapter-a'));
        }
        await tester.tap(find.text('返回生长'));
        await tester.pumpAndSettle();
        capture(i);
      }
    }
    final picture = film.endRecording();
    await tester.runAsync(() async {
      final image = await picture.toImage(1032, 1044);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        'build/qa/book-growth.png',
      ).writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
    picture.dispose();
    await tester.tap(find.text('进入阅读'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '第5章');
    expect(current().titles['section-b'], '第一节');
    await tester.tap(find.text('示例书'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '第31章');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
