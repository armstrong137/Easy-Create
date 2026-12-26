import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/nightfall/bottles.dart';
import 'package:novel_app/presentation/nightfall/palette.dart';

void main() {
  late AppDatabase db;
  late InspirationRepository notes;
  int? delivered;
  final input = find.byKey(const Key('瓶中正文'));

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    notes = InspirationRepository(db);
    delivered = null;
  });

  Future<void> tap(WidgetTester t, Finder control) async {
    await t.tap(control);
    await t.pumpAndSettle();
  }

  Future<void> show(
    WidgetTester t,
    NightBottles page, {
    bool dark = false,
  }) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: dark ? const Folio(true).theme : null,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  delivered = await Navigator.push<int>(
                    context,
                    MaterialPageRoute<int>(builder: (_) => page),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tap(t, find.text('打开'));
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
    await db.close();
  }

  testWidgets('没有书也能直接速记，窄屏键盘下保存换行和组合字符', (t) async {
    await show(t, const NightBottles(capture: true));
    t.view.viewInsets = const FakeViewPadding(bottom: 304);
    expect(find.textContaining('送入'), findsNothing);
    const text = '  灯塔\n🌙👨‍👧';
    await t.enterText(input, text);
    await t.pumpAndSettle();
    await tap(t, find.text('保存'));
    expect((await db.select(db.inspirations).get()).single.content, text);
    expect(delivered, isNull);
    await unmount(t);
  });

  testWidgets('刚保存就能再写一条，提示避开速记按钮', (t) async {
    await show(t, const NightBottles());
    await tap(t, find.text('记下灵感'));
    await t.enterText(input, '归航');
    await t.tap(find.text('保存'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 450));
    await t.pumpAndSettle();
    expect(
      t.getBottomLeft(find.text('灵感已保存')).dy,
      lessThan(t.getTopLeft(find.text('记下灵感')).dy),
    );
    await tap(t, find.text('记下灵感'));
    expect(t.widget<TextField>(input).controller!.text, isEmpty);
    await unmount(t);
  });

  testWidgets('两瓶相遇互换首尾，写出第三条，不更改原件', (t) async {
    final a = await notes.addInspiration('风从桥下经过');
    final b = await notes.addInspiration('雨落在月球上');
    await show(t, const NightBottles());
    await tap(t, find.text('两瓶相遇'));
    final controller = t.widget<TextField>(input).controller!;
    final ends = controller.text.split('\n\n\n\n');
    expect(ends, unorderedEquals([a.content, b.content]));
    await tap(t, find.text('换一组'));
    expect(controller.text, ends.reversed.join('\n\n\n\n'));
    final story = ends.reversed.join('\n\n月亮听见了。\n\n');
    await t.enterText(input, story);
    await t.pumpAndSettle();
    await tap(t, find.text('另存'));
    final pool = await db.select(db.inspirations).get();
    expect(
      pool.map((e) => e.content),
      unorderedEquals([a.content, b.content, story]),
    );
    expect(
      pool.every((e) => e.sectionId == null && e.chapterId == null),
      isTrue,
    );
    await unmount(t);
  });

  for (final section in [false, true]) {
    testWidgets('查找并投递到${section ? "小节" : "章"}，返回正确的原卡编号', (t) async {
      final books = NovelRepository(db);
      final novel = (await books.createNovel(title: '未明'))!;
      final chapter = await books.createChapter(novelId: novel.id);
      final part = await books.createSection(chapterId: chapter.id);
      final note = await notes.addInspiration('灯塔 Moon');
      await notes.addInspiration('归途');
      await show(
        t,
        NightBottles(
          destination: '未明',
          chapterId: chapter.id,
          sectionId: section ? part.id : null,
        ),
      );
      await tap(t, find.byTooltip('搜索灵感'));
      await t.enterText(find.byType(TextField), ' MOON ');
      await t.pumpAndSettle();
      expect(find.text('归途'), findsNothing);
      await tap(t, find.text('灯塔 Moon'));
      await t.enterText(input, '灯塔如月');
      await t.pumpAndSettle();
      await tap(t, find.textContaining('送入'));
      expect(delivered, note.id);
      final moved = (await db.select(db.inspirations).get()).singleWhere(
        (e) => e.id == note.id,
      );
      expect(moved.content, '灯塔如月');
      expect(moved.sectionId, section ? part.id : null);
      expect(moved.chapterId, section ? null : chapter.id);
      await unmount(t);
    });
  }

  testWidgets('夜间检索能收起键盘、恢复原顺序，并保留未保存的修改', (t) async {
    await notes.addInspiration('岸上的烟火');
    await notes.addInspiration('远处的船');
    await show(t, const NightBottles(), dark: true);
    expect(
      t.widget<Text>(find.text('岸上的烟火')).style!.color,
      const Folio(true).ink,
    );
    await tap(t, find.byTooltip('搜索灵感'));
    t.view.viewInsets = const FakeViewPadding(bottom: 304);
    await t.enterText(find.byType(TextField), '不匹配');
    await t.pumpAndSettle();
    expect(find.text('没有找到灵感'), findsOneWidget);
    await t.enterText(find.byType(TextField), '远处');
    await t.pumpAndSettle();
    expect(find.text('远处的船'), findsOneWidget);
    expect(find.text('岸上的烟火'), findsNothing);
    t.view.viewInsets = FakeViewPadding.zero;
    await tap(t, find.text('取消'));
    expect(
      t.getTopLeft(find.text('岸上的烟火')).dy,
      lessThan(t.getTopLeft(find.text('远处的船')).dy),
    );
    await tap(t, find.text('岸上的烟火'));
    await t.enterText(input, '岸上亮起灯火');
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('关闭'));
    await tap(t, find.text('继续写'));
    expect(t.widget<TextField>(input).controller!.text, '岸上亮起灯火');
    expect((await db.select(db.inspirations).get()).first.content, '岸上的烟火');
    await unmount(t);
  });

  testWidgets('送入失效章节时回滚并保留输入', (t) async {
    await notes.addInspiration('旧稿');
    await show(t, const NightBottles(chapterId: 999, destination: '撤走的章节'));
    await tap(t, find.text('旧稿'));
    await t.enterText(input, '新稿');
    await t.pumpAndSettle();
    await tap(t, find.textContaining('送入'));
    expect(find.text('新稿'), findsOneWidget);
    expect((await db.select(db.inspirations).get()).single.content, '旧稿');
    expect(delivered, isNull);
    await unmount(t);
  });
}
