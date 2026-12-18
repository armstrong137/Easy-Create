import 'dart:io';
import 'dart:ui' show PictureRecorder;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'package:novel_app/domain/entities/outline_chapter.dart';
import 'fidelity_outline_reading.dart';

void main() {
  testWidgets('仓库快照驱动纸窗、历史、转屏与删改重建', (tester) async {
    const root =
        'build/qa/fidelity-execution-baseline/paired-review/project/tree_fidelity_candidate';
    const portrait = Size(430, 839), landscape = Size(756, 369);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = NovelRepository(db);
    final snapshots = (await tester.runAsync(() async {
      final novel = (await repo.createNovel(title: '验证'))!;
      snapshot() => repo.watchOutline(novel.id).first;
      final empty = await snapshot();
      final a = await repo.createChapter(novelId: novel.id, title: '开端');
      final one = await snapshot();
      final b = await repo.createChapter(novelId: novel.id, title: '归途');
      final first = await repo.createSection(chapterId: b.id, title: '旧名');
      final two = await snapshot();
      await repo.renameSection(first.id, '风雪');
      final renamed = await snapshot();
      final second = await repo.createSection(chapterId: b.id, title: '落幕');
      final added = await snapshot();
      await repo.deleteSection(second.id);
      final removed = await snapshot();
      await repo.deleteChapter(b.id);
      return (
        empty,
        one,
        two,
        renamed,
        added,
        removed,
        await snapshot(),
        a.id,
        b.id,
        first.id,
        second.id,
      );
    }))!;
    final (empty, one, two, renamed, added, removed, last, a, b, s, t) =
        snapshots;
    final hits = <String>[];
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final art = (await tester.runAsync(
      () => IllustratedArtAsset.load(
        '$root/tree_soil.json',
        loadReadingDetail: true,
        read: (path) async =>
            ByteData.sublistView(await File(path).readAsBytes()),
      ),
    ))!;
    addTearDown(art.dispose);
    Future<IllustratedReadingSurface> show(
      List<OutlineChapter> data, {
      int? section,
      int? chapter,
      Size size = portrait,
    }) async {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        FidelityOutlineReading(
          asset: art,
          outline: data,
          chapterId: chapter,
          sectionId: section,
          onOpen: hits.add,
        ),
      );
      return tester.widget<IllustratedReadingSurface>(
        find.byType(IllustratedReadingSurface),
      );
    }

    Future<void> tap(String seat, String? expected, Size size) async {
      final recorder = PictureRecorder();
      final p = art.drawReading(Canvas(recorder), size)[seat]!.paper.center;
      recorder.endRecording().dispose();
      hits.clear();
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 350));
      expect(hits, expected == null ? isEmpty : [expected]);
    }

    expect((await show(empty)).titles, isEmpty);
    await tap('chapter-b', null, portrait);
    await show(one);
    await tester.pumpAndSettle();
    await tap('chapter-b', 'chapter:$a', portrait);
    await tap('chapter-a', null, portrait);
    await show(two);
    await tester.pumpAndSettle();
    expect((await show(renamed)).titles['section-b'], '风雪');
    await tap('section-b', 'section:$s', portrait);
    expect((await show(added)).progress['section-b'], 0);
    await tester.pumpAndSettle();
    await tap('section-b', 'section:$t', portrait);
    expect((await show(added, chapter: a)).activePlaques, {'chapter-a'});
    await tap('section-b', null, portrait);
    await tap('chapter-a', 'chapter:$a', portrait);
    expect((await show(added, size: landscape)).progress['section-b'], 1);
    await tap('section-b', 'section:$t', landscape);
    expect((await show(added, size: landscape, section: s)).activePlaques, {
      'chapter-b',
      'section-b',
    });
    await tap('section-b', 'section:$s', landscape);
    await show(removed);
    await tap('section-b', 'section:$s', portrait);
    await tap('section-a', null, portrait);
    await show(last, chapter: b);
    await tap('chapter-b', 'chapter:$a', portrait);
    await tap('section-b', null, portrait);

    final (full, extended) = (await tester.runAsync(() async {
      final novelId = last.single.chapter.novelId;
      for (var i = 2; i <= 30; i++) {
        await repo.createChapter(novelId: novelId, title: '第$i章');
      }
      final full = await repo.watchOutline(novelId).first;
      await repo.createSection(chapterId: full.last.chapter.id, title: '新节');
      return (full, await repo.watchOutline(novelId).first);
    }))!;
    expect(full.length, 30);
    final finalChapter = 'chapter:${full.last.chapter.id}';
    final newSection = 'section:${extended.last.sections.single.id}';
    await show(full);
    await tester.pumpAndSettle();
    await tap('chapter-a', null, portrait);
    await tap('chapter-b', finalChapter, portrait);
    final birth = await show(extended);
    expect(birth.progress, {'chapter-b': 1.0, 'section-b': 0.0});
    await tap('section-b', null, portrait);
    await show(extended, chapter: a);
    await tester.pump(const Duration(milliseconds: 1500));
    expect((await show(extended)).progress['section-b'], 1.0);
    await tap('section-b', newSection, portrait);
  });
}
