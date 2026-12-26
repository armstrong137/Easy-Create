import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/nightfall/jacket.dart';
import 'package:novel_app/presentation/nightfall/reel.dart';
import 'package:novel_app/presentation/nightfall/voyage.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  Future<void> open(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const NightApp(classic: SizedBox.shrink()),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
    await db.close();
  }

  testWidgets('空库切换开场和取消命名均不写入，接写只保存选中的开场', (t) async {
    await open(t);
    expect(find.text(openings.first.title), findsOneWidget);
    await t.tap(find.byTooltip('下一幕'));
    await t.pumpAndSettle();
    expect(find.text(openings[1].title), findsOneWidget);
    await t.tap(find.text('开始写作'));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(15, 20));
    await t.pumpAndSettle();
    expect(await db.select(db.novels).get(), isEmpty);
    expect(await db.select(db.inspirations).get(), isEmpty);
    await t.tap(find.text('开始写作'));
    await t.pumpAndSettle();
    await t.tap(find.text('接着写'));
    await t.pumpAndSettle();
    final first = (await db.select(db.chapters).get()).single;
    expect(first.title, '引子');
    final note = (await db.select(db.inspirations).get()).single;
    expect(note.content, openings[1].lines.first);
    expect(note.chapterId, first.id);
    expect(find.byKey(const Key('夜航正文')), findsOneWidget);
    await unmount(t);
  });
  testWidgets('夜航打开纸面检索时使用深色结果文字', (t) async {
    final books = NovelRepository(db);
    final notes = InspirationRepository(db);
    final book = (await books.createNovel(title: '夜窗'))!;
    final chapter = await books.createChapter(novelId: book.id);
    final idea = await notes.addInspiration('桥下有光');
    await notes.assignToChapter(idea.id, chapter.id);
    await open(t);
    await t.tap(find.byTooltip('分镜与全书'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('通读、检索与复制全书'));
    await t.tap(find.text('通读、检索与复制全书'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '桥下');
    await t.pumpAndSettle();
    final result = find.text('桥下有光');
    final style = t.widget<Text>(result).style;
    final inherited = DefaultTextStyle.of(t.element(result)).style;
    expect(
      (style?.color ?? inherited.color)!.computeLuminance(),
      lessThan(.15),
    );
    await unmount(t);
  });
  testWidgets('旧稿按卡序展示，跨章与节翻幕不改变内容或归属', (t) async {
    final books = NovelRepository(db);
    final notes = InspirationRepository(db);
    final book = (await books.createNovel(title: '旧日'))!;
    final chapter = await books.createChapter(novelId: book.id);
    final section = await books.createSection(chapterId: chapter.id);
    final a = await notes.addInspiration('引子段落');
    final b = await notes.addInspiration('后一幕');
    final c = await notes.addInspiration('前一幕');
    await notes.assignToChapter(a.id, chapter.id);
    await notes.assignToSection(b.id, section.id);
    await notes.assignToSection(c.id, section.id);
    final before = await db.select(db.inspirations).get();
    await open(t);
    for (final content in ['引子段落', '前一幕', '后一幕']) {
      if (content != '引子段落') {
        await t.tap(find.byTooltip('下一幕'));
        await t.pumpAndSettle();
      }
      expect(find.text(content), findsOneWidget);
    }
    expect(await db.select(db.inspirations).get(), before);
    await unmount(t);
  });

  testWidgets('深色窄屏滑动选书，修改封面不会改写章节', (t) async {
    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    final books = NovelRepository(db);
    final a = (await books.createNovel(title: '潮汐'))!;
    final b = (await books.createNovel(title: '松林'))!;
    await books.createChapter(novelId: a.id);
    await books.createChapter(novelId: b.id);
    final before = await db.select(db.chapters).get();
    await prefs.setInt('night.book', a.id);
    await open(t);
    expect(
      Theme.of(t.element(find.byType(Scaffold).first)).brightness,
      Brightness.dark,
    );
    await t.drag(find.byType(PageView), const Offset(-146, 0));
    await t.pumpAndSettle();
    expect(prefs.getInt('night.book'), b.id);
    await t.tap(find.byTooltip('分镜与全书'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('更换封面'));
    await t.tap(find.text('更换封面'));
    await t.pumpAndSettle();
    final covers = find.byWidgetPredicate((w) => w is Jacket && w.small);
    expect(covers, findsNWidgets(3));
    await t.tap(covers.last);
    await t.pumpAndSettle();
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    expect(prefs.getInt('night.scene.${b.id}'), 2);
    expect(prefs.getInt('night.scene.${a.id}'), isNull);
    expect(await db.select(db.chapters).get(), before);
    await unmount(t);
  });
}
