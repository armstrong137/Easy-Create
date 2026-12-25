import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/section/card_editor_page.dart';
import 'package:novel_app/presentation/section/section_page.dart';

void main() {
  final field = find.byKey(const Key('全文编辑框'));
  final back = find.byKey(const Key('编辑器返回'));
  late AppDatabase db;
  late Section section;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final books = NovelRepository(db);
    final novel = (await books.createNovel(title: '山海之间'))!;
    final chapter = await books.createChapter(novelId: novel.id);
    section = await books.createSection(chapterId: chapter.id);
  });
  tearDown(() => db.close());

  Future<void> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sectionCardsProvider.overrideWith((_, _) => Stream.value([])),
        ],
        child: MaterialApp(
          home: SectionPage(sectionId: section.id, initialTitle: section.title),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('开始写作'));
    await t.pumpAndSettle();
  }

  testWidgets('小节直接写作只生成一张卡，显示真实字数与保存状态', (t) async {
    await open(t);
    expect(await db.select(db.inspirations).get(), isEmpty);
    await t.enterText(field, '青 山\n🌔');
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text('3 字'), findsOneWidget);
    expect(find.text('已保存'), findsNothing);
    await t.pump(const Duration(milliseconds: 710));
    await t.pumpAndSettle();
    expect(find.text('已保存'), findsOneWidget);
    await t.enterText(field, '青山入梦');
    await t.tap(back);
    await t.pumpAndSettle();
    final saved = await db.select(db.inspirations).getSingle();
    expect(saved.content, '青山入梦');
    expect(saved.sectionId, section.id);
    expect(saved.chapterId, isNull);
  });

  testWidgets('专注与排版不会重置输入，离开页面恢复全局控件', (t) async {
    await open(t);
    await t.enterText(field, '风穿过长廊');
    final before = t.widget<TextField>(field).style!.fontSize!;
    await t.tap(find.byTooltip('正文排版'));
    await t.pumpAndSettle();
    await t.tap(find.text('舒展'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field).style!.fontSize, greaterThan(before));
    await t.tap(find.byTooltip('专注写作'));
    await t.pumpAndSettle();
    expect(writerFocusMode.value, isTrue);
    expect(t.widget<TextField>(field).controller!.text, '风穿过长廊');
    await t.tap(back);
    await t.pumpAndSettle();
    expect(writerFocusMode.value, isFalse);
    expect((await db.select(db.inspirations).getSingle()).content, '风穿过长廊');
  });

  testWidgets('新手稿保存冲突保留双方原文，恢复基线可原地重试', (t) async {
    await open(t);
    await t.enterText(field, '初稿');
    await t.pump(const Duration(milliseconds: 850));
    await t.pumpAndSettle();
    final card = await db.select(db.inspirations).getSingle();
    final notes = InspirationRepository(db);
    await notes.updateContent(card.id, '另一窗口');
    await t.enterText(field, '第二稿');
    await t.tap(back);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(field).controller!.text, '第二稿');
    expect((await db.select(db.inspirations).getSingle()).content, '另一窗口');
    await notes.updateContent(card.id, '初稿');
    await t.tap(find.text('保存失败，点此重试'));
    await t.pumpAndSettle();
    expect(find.text('已保存'), findsOneWidget);
    final saved = await db.select(db.inspirations).getSingle();
    expect(saved.id, card.id);
    expect(saved.sectionId, section.id);
    expect(saved.content, '第二稿');
    await t.tap(back);
    await t.pumpAndSettle();
  });

  testWidgets('空白退出不产生空稿，失效小节不遗留孤卡', (t) async {
    await open(t);
    await t.enterText(field, '   ');
    await t.tap(back);
    await t.pumpAndSettle();
    expect(await db.select(db.inspirations).get(), isEmpty);
    await db.delete(db.sections).go();
    await t.tap(find.text('开始写作'));
    await t.pumpAndSettle();
    await t.enterText(field, '仍需保留的手稿');
    await t.tap(back);
    await t.pumpAndSettle();
    expect(find.text('保存失败，点此重试'), findsOneWidget);
    expect(await db.select(db.inspirations).get(), isEmpty);
    await t.tap(find.text('另存到卷轴并返回'));
    await t.pumpAndSettle();
    final copy = await db.select(db.inspirations).getSingle();
    expect(copy.sectionId, isNull);
    expect(copy.content, '仍需保留的手稿');
  });
}
