import 'dart:io';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'dart:ui' show PictureRecorder;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'package:novel_app/presentation/section/section_page.dart';
import 'fidelity_live_outline.dart';

void main() {
  testWidgets('实时订阅、切章、进入正式小节改名并返回原焦点', (tester) async {
    const root =
        'build/qa/fidelity-execution-baseline/paired-review/project/tree_fidelity_candidate';
    const size = Size(430, 839);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => db.close().timeout(const Duration(seconds: 5)));
    final repo = NovelRepository(db);
    final (novel, a, first, second, b) = (await tester.runAsync(() async {
      final novel = (await repo.createNovel(title: '书'))!;
      final a = await repo.createChapter(novelId: novel.id, title: '开端');
      final first = await repo.createSection(chapterId: a.id, title: '旧名');
      final second = await repo.createSection(chapterId: a.id, title: '第二节');
      final b = await repo.createChapter(novelId: novel.id, title: '终章');
      return (novel, a, first, second, b);
    }))!;
    final cards = InspirationRepository(db);
    final card = (await tester.runAsync(() async {
      final item = await cards.addInspiration('旧正文');
      await cards.assignToSection(item.id, first.id);
      return item;
    }))!;
    final art = (await tester.runAsync(
      () => IllustratedArtAsset.load(
        '$root/tree_soil.json',
        loadReadingDetail: true,
        readingViewport: size,
        read: (p) async => ByteData.sublistView(await File(p).readAsBytes()),
      ),
    ))!;
    addTearDown(art.dispose);
    final rec = PictureRecorder();
    final seats = art.drawReading(Canvas(rec), size);
    rec.endRecording().dispose();
    final requests = <int>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: FidelityLiveOutline(
            novelId: novel.id,
            asset: art,
            onRenameChapter: requests.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    IllustratedReadingSurface surface() =>
        tester.widget<IllustratedReadingSurface>(
          find.byType(IllustratedReadingSurface),
        );
    Future<void> tap(String seat, {bool twice = false}) async {
      final p = seats[seat]!.paper.center;
      await tester.tapAt(p);
      if (twice) {
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(p);
      }
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    expect(surface().titles.values, unorderedEquals(['开端', '终章']));
    await tap('chapter-a');
    expect(surface().titles['section-a'], '旧名');
    await tap('section-a');
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).sectionId,
      first.id,
    );
    await tester.enterText(find.byType(TextField), '风雪夜');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('主区卡_${card.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('全文编辑框')), '风雪夜的正文');
    await tester.tap(find.byKey(const Key('编辑器返回')));
    await tester.pumpAndSettle();
    expect((await db.select(db.inspirations).getSingle()).content, '风雪夜的正文');
    await tester.tap(find.byIcon(CupertinoIcons.back));
    await tester.pumpAndSettle();
    expect(surface().titles['section-a'], '风雪夜');
    expect(surface().activePlaques, {'chapter-a', 'section-a'});
    Future<void> swipe(Offset start, Offset delta) async {
      await tester.dragFrom(start, delta);
      await tester.pumpAndSettle();
      expect(find.byType(SectionPage), findsNothing);
      expect(surface().asset, same(art));
    }

    const up = Offset(0, -110), down = Offset(0, 110);
    final left = seats['chapter-a']!.paper.center;
    final right = seats['section-a']!.paper.center;
    await swipe(left, down);
    await swipe(right, down);
    expect(surface().activePlaques, {'chapter-a', 'section-a'});
    await swipe(right, up);
    expect(surface().activePlaques, {'chapter-a', 'section-b'});
    await swipe(left, up);
    expect(surface().activePlaques, {'chapter-b'});
    await swipe(right, up);
    expect(surface().activePlaques, {'chapter-b'});
    await swipe(const Offset(214, 400), const Offset(70, 130));
    expect(surface().activePlaques, {'chapter-a', 'section-b'});
    expect(surface().progress.values, everyElement(1.0));
    await swipe(const Offset(350, 400), down);
    expect(surface().activePlaques, {'chapter-a', 'section-a'});
    await tap('section-b', twice: true);
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).sectionId,
      second.id,
    );
    await tester.tap(find.byIcon(CupertinoIcons.back));
    await tester.pumpAndSettle();
    await tap('chapter-b', twice: true);
    expect(requests, [b.id]);
    await repo.renameChapter(a.id, '初雪');
    await tester.pumpAndSettle();
    expect(surface().titles['chapter-a'], '初雪');
    await tester.tapAt(seats['section-b']!.paper.center);
    await repo.deleteSection(second.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(surface().titles['section-b'], '风雪夜');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(SectionPage), findsNothing);
    expect(surface().titles['section-b'], '风雪夜');
    await tester.tapAt(seats['section-b']!.paper.center);
    await repo.deleteChapter(a.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(SectionPage), findsNothing);
    await tester.pumpAndSettle();
    expect(surface().titles, {'chapter-b': '终章'});
    // 用同一个订阅逐次写入，跨越第十章时从单章切回双章。
    var latest = b;
    for (var i = 2; i <= 30; i++) {
      latest = await repo.createChapter(novelId: novel.id, title: '第$i章');
    }
    for (var i = 1; i <= 3; i++) {
      await repo.createSection(chapterId: latest.id, title: '终篇$i');
    }
    await tester.pumpAndSettle();
    expect(surface().titles, {
      'chapter-b': '第30章',
      'section-a': '终篇2',
      'section-b': '终篇3',
    });
    await swipe(right, down);
    expect(surface().titles['section-b'], '终篇2');
    await swipe(right, down);
    expect(surface().activePlaques, {'chapter-b', 'section-a'});
    for (var i = 29; i >= 1; i--) {
      await swipe(left, down);
      final slot = i == 1 ? 'chapter-a' : 'chapter-b';
      expect(surface().titles[slot], i == 1 ? '终章' : '第$i章');
      expect(surface().titles.containsKey('chapter-a'), i <= 10);
      expect(surface().progress.values, everyElement(1.0));
    }
    for (var i = 2; i <= 30; i++) {
      await swipe(left, up);
      expect(surface().titles['chapter-b'], '第$i章');
    }
    expect(surface().activePlaques, {'chapter-b', 'section-a'});
    await swipe(left, up);
    expect(surface().titles['chapter-b'], '第30章');
    final pending = await tester.startGesture(left);
    await pending.moveBy(down);
    await tester.pump();
    await repo.deleteChapter(latest.id);
    await tester.pumpAndSettle();
    expect(surface().titles['chapter-b'], '第29章');
    await pending.up();
    await tester.pumpAndSettle();
    expect(surface().titles['chapter-b'], '第29章');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
