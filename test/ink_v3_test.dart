import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/core/content_font.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/nightfall/ink.dart';

void main() {
  final field = find.byKey(const Key('夜航正文'));
  late AppDatabase db;
  late InspirationRepository notes;
  late Chapter chapter;
  late Section section;
  int? result;
  setUp(() async {
    result = null;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final books = NovelRepository(db);
    notes = InspirationRepository(db);
    final book = (await books.createNovel(title: '雾港'))!;
    chapter = await books.createChapter(novelId: book.id);
    section = await books.createSection(chapterId: chapter.id);
  });
  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
    await db.close();
  }

  Future<void> open(
    WidgetTester t, {
    bool inSection = false,
    bool dark = false,
    String? previous,
    Inspiration? card,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: dark ? ThemeData.dark() : null,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<int>(
                    MaterialPageRoute(
                      builder: (_) => NightInk(
                        title: '引子',
                        previous: previous,
                        chapterId: chapter.id,
                        sectionId: inSection ? section.id : null,
                        card: card,
                      ),
                    ),
                  );
                },
                child: const Text('落笔'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('落笔'));
    await t.pumpAndSettle();
  }

  testWidgets('空白离开不建稿，挂章自动保存与完成只生成一段', (t) async {
    await open(t);
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(await db.select(db.inspirations).get(), isEmpty);
    await t.tap(find.text('落笔'));
    await t.pumpAndSettle();
    await t.enterText(field, '潮水。');
    await t.pump(const Duration(milliseconds: 820));
    await t.pumpAndSettle();
    expect(find.textContaining('已保存'), findsOneWidget);
    final first = await db.select(db.inspirations).getSingle();
    await t.enterText(field, '潮水退了。');
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    final saved = await db.select(db.inspirations).getSingle();
    expect(saved.content, '潮水退了。');
    expect(saved.chapterId, chapter.id);
    expect(saved.sectionId, isNull);
    expect(saved.id, first.id);
    expect(result, saved.id);
    await unmount(t);
  });

  testWidgets('借用保留原件并在小节末尾追加，标点工具不吞掉选中内容', (t) async {
    final previous = await notes.addInspiration('旧稿');
    await notes.assignToSection(previous.id, section.id);
    final seed = await notes.addInspiration('船灯');
    await open(t, inSection: true);
    await t.tap(find.text('借灵感'));
    await t.pumpAndSettle();
    await t.tap(find.text('船灯'));
    await t.pumpAndSettle();
    final controller = t.widget<TextField>(field).controller!;
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 2);
    await t.tap(find.byTooltip('插入对白'));
    await t.pumpAndSettle();
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    final after = await db.select(db.inspirations).get();
    expect(after, contains(seed));
    final card = after.singleWhere((c) => c.id == result);
    expect(card.content, '“船灯”');
    expect(card.sectionId, section.id);
    expect(card.chapterId, isNull);
    expect(
      card.cardOrder,
      greaterThan(after.singleWhere((c) => c.id == previous.id).cardOrder),
    );
    await unmount(t);
  });

  testWidgets('按句定位、对照试写，取消无损，采用只替换当前句', (t) async {
    await open(t);
    await t.enterText(field, '鲸来了！\n  潮声未止。');
    await t.pump(const Duration(milliseconds: 250));
    final wave = find.byKey(const Key('句子波形'));
    await t.tapAt(t.getCenter(wave) - Offset(t.getSize(wave).width / 4, 0));
    await t.pumpAndSettle();
    final controller = t.widget<TextField>(field).controller!;
    expect(controller.selection.extentOffset, 0);
    await t.tap(find.text('试写'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('平行句')), '另一句。');
    await t.tap(find.text('保留原句'));
    await t.pumpAndSettle();
    expect(controller.text, '鲸来了！\n  潮声未止。');
    await t.tap(find.text('试写'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('平行句')), '船来了。');
    await t.tap(find.text('采用'));
    await t.pumpAndSettle();
    expect(controller.text, '船来了。\n  潮声未止。');
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(
      (await db.select(db.inspirations).getSingle()).content,
      '船来了。\n  潮声未止。',
    );
    await unmount(t);
  });

  testWidgets('键盘弹起后仍可完成，正文归属变化时不覆盖原件', (t) async {
    final id = (await notes.addInspiration('原段落')).id;
    await notes.assignToSection(id, section.id);
    final original = await db.select(db.inspirations).getSingle();
    await open(t, card: original, inSection: true);
    t.view.viewInsets = const FakeViewPadding(bottom: 304);
    await notes.removeFromSection(id, from: original);
    await t.enterText(field, '改写稿');
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(find.text('另存灵感'), findsOneWidget);
    final untouched = await db.select(db.inspirations).getSingle();
    expect(untouched.content, '原段落');
    expect(untouched.sectionId, isNull);
    await t.tap(find.text('另存灵感'));
    await t.pumpAndSettle();
    expect((await db.select(db.inspirations).get()).length, 2);
    await unmount(t);
  });

  for (final dark in [false, true]) {
    testWidgets('小屏${dark ? "深色" : "浅色"}纸张可读，键盘上方试写不覆盖前文', (t) async {
      await open(t, dark: dark, previous: '上一句。');
      expect(find.text('上一句。'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NightInk),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      final editor = t.widget<TextField>(field);
      final paper = t
          .widget<Scaffold>(
            find.descendant(
              of: find.byType(NightInk),
              matching: find.byType(Scaffold),
            ),
          )
          .backgroundColor!;
      expect(editor.style!.fontFamily, appFontFamily);
      expect(editor.style!.fontFamilyFallback, brandFallback);
      expect(paper.computeLuminance() < .2, dark);
      expect(
        (paper.computeLuminance() - editor.style!.color!.computeLuminance())
            .abs(),
        greaterThan(.7),
      );
      t.view.viewInsets = const FakeViewPadding(bottom: 304);
      await t.enterText(field, '月亮落下来了。');
      await t.pump(const Duration(milliseconds: 250));
      await t.pumpAndSettle();
      expect(find.text('试写').hitTestable(), findsOneWidget);
      await t.tap(find.text('试写'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('平行句')), '月亮落在窗沿上。');
      expect(t.getBottomRight(find.text('采用')).dy, lessThan(264));
      await t.tap(find.text('采用'));
      await t.pumpAndSettle();
      expect(editor.controller!.text, '月亮落在窗沿上。');
      await t.tap(find.text('完成'));
      await t.pumpAndSettle();
      expect(
        (await db.select(db.inspirations).getSingle()).content,
        '月亮落在窗沿上。',
      );
      await unmount(t);
    });
  }

  testWidgets('旧稿被其他页面修改时保留两个版本', (t) async {
    final id = (await notes.addInspiration('一')).id;
    await notes.assignToChapter(id, chapter.id);
    final original = await db.select(db.inspirations).getSingle();
    await open(t, card: original);
    await notes.updateContent(id, '二');
    await t.enterText(field, '三');
    await t.tap(find.text('完成'));
    await t.pumpAndSettle();
    expect(find.text('另存灵感'), findsOneWidget);
    await t.tap(find.text('另存灵感'));
    await t.pumpAndSettle();
    final after = await db.select(db.inspirations).get();
    expect(after.singleWhere((c) => c.id == id).content, '二');
    expect(after.singleWhere((c) => c.chapterId == null).content, '三');
    expect(result, isNull);
    await unmount(t);
  });
}
