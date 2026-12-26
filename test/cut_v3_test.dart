import 'package:drift/native.dart';
import 'package:flutter/cupertino.dart' show CupertinoActionSheet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/nightfall/cinema.dart';
import 'package:novel_app/presentation/nightfall/cut.dart';

void main() {
  test('剪辑只改当前挂靠组，拒绝过期、跨组及不完整的顺序', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final novels = NovelRepository(db);
    final notes = InspirationRepository(db);
    final novel = (await novels.createNovel(title: '北海'))!;
    final chapter = await novels.createChapter(novelId: novel.id);
    final section = await novels.createSection(chapterId: chapter.id);
    final a = (await notes.addInspiration('一')).id;
    final b = (await notes.addInspiration('二')).id;
    final c = (await notes.addInspiration('三')).id;
    final d = (await notes.addInspiration('四')).id;
    await notes.assignToChapter(a, chapter.id);
    await notes.assignToChapter(b, chapter.id);
    await notes.assignToSection(c, section.id);
    await notes.assignToSection(d, section.id);

    Future<Inspiration> card(int id) => (db.select(
      db.inspirations,
    )..where((row) => row.id.equals(id))).getSingle();
    final first = [await card(a), await card(b)];
    final second = [await card(d), await card(c)];
    Future<bool> save(List<int> ids) => saveNightCut(db, notes, first, ids);
    expect(await save([b]), isFalse);
    expect(await save([b, b]), isFalse);
    expect(await save([b, c]), isFalse);
    expect(await save([b, a]), isTrue);
    expect((await card(b)).cardOrder, 0);
    expect((await card(a)).cardOrder, 1);
    expect(await save([a, b]), isFalse);
    expect((await card(b)).cardOrder, 0);
    expect(await saveNightCut(db, notes, second, [c, d]), isTrue);
    expect((await card(c)).cardOrder, 0);
    final current = [await card(c), await card(d)];
    await notes.updateContent(c, '改稿');
    expect(await saveNightCut(db, notes, current, [d, c]), isFalse);
    expect((await card(c)).cardOrder, 0);
    expect((await card(c)).content, '改稿');
    final edited = [await card(c), await card(d)];
    await notes.removeFromSection(d);
    expect(await saveNightCut(db, notes, edited, [d, c]), isFalse);
    final another = (await notes.addInspiration('五')).id;
    await notes.assignToSection(another, section.id);
    expect(await saveNightCut(db, notes, edited, [d, c]), isFalse);
    expect((await card(another)).cardOrder, -1);
    expect((await card(d)).sectionId, isNull);
  });

  testWidgets('试映使用临时顺序，退回后还原，点段落送回该卡', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = [
      for (final n in [1, 2])
        Inspiration(
          id: n,
          chapterId: 4,
          content: n == 1 ? '山' : '海',
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
          cardOrder: n,
        ),
    ];
    int? result;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.push<int>(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        NightCut(title: '潮', cards: source, backdrop: 0),
                  ),
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorderItem!(0, 1);
    await tester.pumpAndSettle();
    expect(source.first.id, 1);
    expect(find.text('保存顺序'), findsOneWidget);
    await tester.tap(find.text('山'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActionSheet), findsOneWidget);
    await tester.tap(find.text('继续剪辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('试映'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<NightCinema>(find.byType(NightCinema)).cards.first.id,
      2,
    );
    await tester.tap(find.byTooltip('退出放映'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('还原'));
    await tester.pumpAndSettle();
    expect(find.text('保存顺序'), findsNothing);
    expect(
      tester.getTopLeft(find.text('山')).dy,
      lessThan(tester.getTopLeft(find.text('海')).dy),
    );
    await tester.tap(find.text('海'));
    await tester.pumpAndSettle();
    expect(result, 2);
  });
}
