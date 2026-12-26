import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/core/content_font.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/nightfall/palette.dart';
import 'package:novel_app/presentation/outline/manuscript.dart';
import 'package:novel_app/presentation/shared/paper_horizon.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('展卷按章和卡序连读，搜索不串书，按卡片恢复进度与夜色', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    // 在测试时钟内结束数据库监听，释放 Drift 延迟到下一轮事件循环的查询。
    Future<void> unmount() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    }

    final notes = InspirationRepository(db);
    final repo = NovelRepository(db);
    final book = (await repo.createNovel(title: '夜航'))!;
    final other = (await repo.createNovel(title: '他山'))!;
    final chapter = await repo.createChapter(novelId: book.id);
    final section = await repo.createSection(chapterId: chapter.id);
    final foreign = await repo.createChapter(novelId: other.id);
    final idea = await notes.addInspiration('远方的船');
    await notes.assignToChapter(idea.id, chapter.id);
    final first = await notes.addInspiration('明日再会 Moon');
    await notes.assignToSection(first.id, section.id);
    final next = await notes.addInspiration('夜色如水');
    await notes.assignToSection(next.id, section.id);
    await notes.assignToChapter(
      (await notes.addInspiration('另一部的 Moon')).id,
      foreign.id,
    );
    await notes.addInspiration('未挂靠的 Moon');
    Future<void> show() async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: Manuscript(
              novelId: book.id,
              title: book.title,
              current: null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show();
    await tester.tap(find.byKey(const Key('连读书稿')));
    await tester.pumpAndSettle();
    expect(find.text('远方的船'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-230, 0), 600);
    await tester.pumpAndSettle();
    expect(find.text('夜色如水'), findsOneWidget);
    await tester.tap(find.byTooltip('夜间阅读'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回目录'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'moon');
    await tester.pumpAndSettle();
    expect(find.textContaining('另一部'), findsNothing);
    expect(find.textContaining('未挂靠'), findsNothing);
    await tester.tap(find.textContaining('再会 Moon'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    await unmount();
    await show();
    await tester.tap(find.byKey(const Key('连读书稿')));
    await tester.pumpAndSettle();
    expect(find.text('明日再会 Moon'), findsOneWidget);
    expect(find.byTooltip('日间阅读'), findsOneWidget);
    await unmount();
    await db.close();
  });

  testWidgets('新版目录跟随深色，正文独立切换日间，改稿传回检索命中的原卡', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final books = NovelRepository(db);
    final notes = InspirationRepository(db);
    final book = (await books.createNovel(title: '潮汐'))!;
    const dark = Folio(true);
    Inspiration? edited;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: dark.theme,
          home: Manuscript(
            folio: true,
            novelId: book.id,
            title: book.title,
            current: null,
            editCard: (card) => edited = card,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PaperHorizon), findsNothing);
    expect(find.text('还没有章节'), findsOneWidget);
    final chapter = await books.createChapter(novelId: book.id);
    final section = await books.createSection(chapterId: chapter.id);
    final other = await notes.addInspiration('另一段');
    await notes.assignToChapter(other.id, chapter.id);
    final note = await notes.addInspiration('潮水退去');
    await notes.assignToSection(note.id, section.id);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '潮水');
    await tester.pumpAndSettle();
    final result = find.text(note.content);
    expect(tester.widget<Text>(result).style?.color, dark.ink);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(find.byType(PaperHorizon), findsNothing);
    TextStyle? body() => tester
        .widget<SelectableText>(
          find.byWidgetPredicate(
            (w) => w is SelectableText && w.data == note.content,
          ),
        )
        .style;
    expect(body()?.fontFamily, appFontFamily);
    expect(body()?.color, dark.ink);
    await tester.tap(find.byTooltip('日间阅读'));
    await tester.pumpAndSettle();
    expect(body()?.color, const Folio(false).ink);
    expect(prefs.getBool('reader.night'), false);
    await tester.tap(find.byKey(const Key('从连读改稿')));
    await tester.pumpAndSettle();
    expect(edited?.id, note.id);
    await tester.tap(find.byTooltip('返回目录'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(result).style?.color, dark.ink);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await db.close();
  });
}
