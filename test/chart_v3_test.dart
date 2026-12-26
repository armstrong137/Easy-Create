import 'package:drift/native.dart';
import 'package:flutter/cupertino.dart'
    show CupertinoAlertDialog, CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/nightfall/chart.dart';

void main() {
  late AppDatabase db;
  late NovelRepository books;
  late Novel book;
  (int, int)? result;

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> init(WidgetTester t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    books = NovelRepository(db);
    book = (await books.createNovel(title: '未明'))!;
    result = null;
    await t.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await Navigator.push<(int, int)>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => NightChart(
                        book: book,
                        chapterId: result?.$1,
                        sectionId: result?.$2,
                      ),
                    ),
                  );
                },
                child: const Text('目录'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
    await db.close();
  }

  testWidgets('空书始于引子，追加的小节属于点选的章节，分别改名并返回位置', (t) async {
    await init(t);
    await tap(t, find.text('目录'));
    await tap(t, find.text('添加新章'));
    final intro = (await db.select(db.chapters).get()).single;
    expect(intro.title, '引子');
    expect(result, (intro.id, 0));
    await books.createChapter(novelId: book.id);
    await tap(t, find.text('目录'));
    await tap(t, find.text('添加小节').first);
    final part = (await db.select(db.sections).get()).single;
    expect(part.chapterId, intro.id);
    expect(result, (intro.id, part.id));
    await tap(t, find.text('目录'));
    for (final (oldTitle, title) in [('引子', '序幕'), ('第一节', '开场')]) {
      await tap(t, find.byTooltip('改名 · $oldTitle'));
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await t.enterText(find.byType(TextField), title);
      await tap(t, find.text('保存'));
      expect(find.text(title), findsOneWidget);
    }
    await tap(t, find.text('序幕'));
    expect(result, (intro.id, 0));
    await tap(t, find.text('目录'));
    await tap(t, find.text('开场'));
    expect(result, (intro.id, part.id));
    await unmount(t);
  });

  testWidgets('长目录直接定位当前小节，章与节分别计数，排除其他书和未投递灵感', (t) async {
    await init(t);
    final notes = InspirationRepository(db);
    final other = (await books.createNovel(title: '他乡'))!;
    final elsewhere = await books.createChapter(novelId: other.id);
    await notes.assignToChapter(
      (await notes.addInspiration('他乡')).id,
      elsewhere.id,
    );
    await notes.addInspiration('瓶中信');
    for (var i = 0; i < 12; i++) {
      await books.createChapter(novelId: book.id);
    }
    final chapter = await books.createChapter(novelId: book.id, title: '远航');
    final part = await books.createSection(chapterId: chapter.id, title: '上岸');
    await notes.assignToChapter(
      (await notes.addInspiration('灯塔')).id,
      chapter.id,
    );
    await notes.assignToSection((await notes.addInspiration('海滩')).id, part.id);
    await notes.assignToSection((await notes.addInspiration('港湾')).id, part.id);
    result = (chapter.id, part.id);
    await tap(t, find.text('目录'));
    expect(find.textContaining('3 个片段'), findsOneWidget);
    expect(find.text('1 段'), findsOneWidget);
    expect(find.text('2 段'), findsOneWidget);
    expect(find.text('上岸').hitTestable(), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.bookmark_fill), findsOneWidget);
    result = null;
    await tap(t, find.text('上岸'));
    expect(result, (chapter.id, part.id));
    await unmount(t);
  });
}
