import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/outline/outline_page.dart';
import 'package:novel_app/presentation/section/section_page.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../source/branches.dart';
import '../source/main.dart';

void main() {
  testWidgets('原大纲在两组枝牌间按记录 ID 挂卡、编辑、重开与回收', (t) async {
    t.view.physicalSize = const Size(393, 699);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final novels = NovelRepository(db);
    final notes = InspirationRepository(db);
    final novel = (await novels.createNovel(title: '青山之间的日记 Moon'))!;
    final other = (await novels.createNovel(title: '另一部作品'))!;
    final top = await novels.createChapter(novelId: novel.id);
    final a = await novels.createSection(chapterId: top.id);
    final foreign = await novels.createChapter(novelId: other.id);
    final untouched = await novels.createSection(chapterId: foreign.id);
    final bottom = await novels.createChapter(novelId: novel.id);
    final b = await novels.createSection(chapterId: bottom.id);
    final card = await notes.addInspiration('山海之间');
    final keep = await notes.addInspiration('异书原文');
    await notes.assignToSection(keep.id, untouched.id);
    final bCard = await notes.addInspiration('下章原文');
    await notes.assignToSection(bCard.id, b.id);
    Finder paper(int c, int s) => find.byKey(ValueKey(('paper', (c, s))));
    Finder key(String k) => find.byKey(Key(k));
    Future<Inspiration> read(int id) =>
        (db.select(db.inspirations)..where((r) => r.id.equals(id))).getSingle();
    Future<void> close() async {
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(Duration.zero);
    }

    Future<void> open() async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: TouchApp.library(
            home: OutlinePage(novelId: novel.id, title: novel.title),
          ),
        ),
      );
      await t.pump();
      await t.pump();
      expect(find.byType(TouchTree), findsOneWidget);
      for (var i = 0; i < 60 && paper(top.id, a.id).evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      // 恢复已有作品时，首个可见纸窗帧就要有树和每根托枝。
      expect(
        t
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((w) => w.painter is GrowingBranch)
            .length,
        find
            .byWidgetPredicate((w) {
              final k = w.key;
              return k is ValueKey<(String, (int, int))> &&
                  k.value.$1 == 'paper';
            })
            .evaluate()
            .length,
      );
      await t.pumpAndSettle();
      final title = find.text(novel.title);
      expect(title, findsOneWidget);
      expect(
        t.getRect(title).right,
        lessThanOrEqualTo(t.getRect(key('灵感卷轴折叠态')).left),
      );
      expect(
        t.getRect(title).left,
        greaterThan(t.getRect(find.byTooltip('返回书架')).right),
      );
      expect(paper(top.id, a.id), findsOneWidget);
      expect(paper(bottom.id, b.id), findsOneWidget);
      expect(paper(foreign.id, untouched.id), findsNothing);
    }

    Future<void> drag(int id, Finder target) async {
      await t.tap(key('魔毯小球'));
      await t.pumpAndSettle();
      final g = await t.startGesture(t.getCenter(key('魔毯灵感_$id')));
      await t.pump(const Duration(milliseconds: 650));
      await t.pump();
      // 先离开卷轴，再落到原先被卷轴盖住的枝牌。
      await g.moveTo(const Offset(16, 560));
      await t.pump(const Duration(milliseconds: 170));
      await g.moveTo(t.getCenter(target));
      await t.pump(const Duration(milliseconds: 150));
      await g.up();
      await t.pumpAndSettle();
    }

    Future<void> cut(Finder tile) async {
      await t.longPressAt(t.getCenter(tile));
      await t.pumpAndSettle();
      await t.tap(key('菜单删除'));
      await t.pumpAndSettle();
      await t.tap(key('删除确认按钮'));
      await t.pumpAndSettle();
      expect(tile, findsNothing);
    }

    Future<void> doubleAt(Offset pos) async {
      await t.tapAt(pos);
      await t.pump(const Duration(milliseconds: 70));
      await t.tapAt(pos);
      await t.pumpAndSettle();
    }

    Future<void> tapPaper(Finder target) async {
      final finger = await t.startGesture(t.getCenter(target));
      await t.pump(const Duration(milliseconds: 16));
      expect(key('枝牌按下反馈'), findsOneWidget);
      expect(find.byType(SectionPage), findsNothing);
      await finger.up();
      // 与独立手势复验使用同一个双击判定窗口。
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(key('枝牌按下反馈'), findsNothing);
    }

    ui.Image treeSheet() => t
        .widget<RawImage>(
          find
              .descendant(
                of: find.byType(TouchTree),
                matching: find.byType(RawImage),
              )
              .first,
        )
        .image!;
    ui.Image branchSheet() => t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<GrowingBranch>()
        .first
        .image;

    try {
      await open();
      final firstTree = treeSheet();
      final firstBranches = branchSheet();
      expect(firstBranches.width, 370, reason: '首枝只需要原有的透明枝图');
      expect(firstBranches.height, 339);
      await drag(card.id, paper(top.id, a.id));
      expect((await read(card.id)).sectionId, a.id);
      await tapPaper(paper(top.id, a.id));
      expect(t.widget<SectionPage>(find.byType(SectionPage)).sectionId, a.id);
      await t.tap(key('主区卡_${card.id}'));
      await t.pumpAndSettle();
      await t.enterText(key('全文编辑框'), '青山入梦 Moon');
      await t.tap(key('编辑器返回'));
      await t.pumpAndSettle();
      expect((await read(card.id)).content, '青山入梦 Moon');
      await t.tap(find.byIcon(CupertinoIcons.back).first);
      await t.pumpAndSettle();
      await doubleAt(const Offset(356, 173));
      await doubleAt(const Offset(356, 562));
      final created = await db.select(db.sections).get();
      expect(created.map((s) => s.chapterId), [
        top.id,
        foreign.id,
        bottom.id,
        top.id,
        bottom.id,
      ]);
      final extra = created[3];
      expect(paper(top.id, extra.id), findsOneWidget);
      await close();
      expect(firstTree.debugDisposed, isTrue);
      expect(firstBranches.debugDisposed, isTrue);
      await open();
      expect(treeSheet().isCloneOf(firstTree), isTrue, reason: '重开应复用已解码的树身');
      expect(
        branchSheet().isCloneOf(firstBranches),
        isTrue,
        reason: '重开应复用已解码的枝牌',
      );
      await tapPaper(paper(top.id, a.id));
      expect(find.text('青山入梦 Moon'), findsOneWidget);
      await t.tap(find.byIcon(CupertinoIcons.back).first);
      await t.pumpAndSettle();
      // 上下两组含同名小节，逐张通过原菜单和原卷轴核实真实归属。
      final targets = [
        (top.id, 0),
        (bottom.id, 0),
        (top.id, a.id),
        (top.id, extra.id),
        (bottom.id, b.id),
        (bottom.id, created.last.id),
      ];
      final attached = <(int, int), int>{};
      for (final (i, target) in targets.indexed) {
        final (c, s) = target;
        final place = paper(c, s);
        await t.longPressAt(t.getCenter(place));
        await t.pumpAndSettle();
        await t.tap(key('菜单重命名'));
        await t.pumpAndSettle();
        final name = '云海${i + 1}';
        await t.enterText(key('重命名输入框'), name);
        await t.tap(key('重命名确认按钮'));
        await t.pumpAndSettle();
        final note = await notes.addInspiration('写在$name');
        await t.pumpAndSettle();
        await drag(note.id, place);
        expect(find.byKey(ValueKey(('灵感数', target))), findsOneWidget);
        attached[target] = note.id;
      }
      await close();
      await open();
      for (final (i, target) in targets.indexed) {
        final (c, s) = target;
        final value = await read(attached[target]!);
        expect((
          value.chapterId,
          value.sectionId,
        ), s == 0 ? (c, null) : (null, s));
        final name = s == 0
            ? (await (db.select(
                db.chapters,
              )..where((r) => r.id.equals(c))).getSingle()).title
            : (await (db.select(
                db.sections,
              )..where((r) => r.id.equals(s))).getSingle()).title;
        expect(name, '云海${i + 1}');
        if (s == 0) continue;
        await tapPaper(paper(c, s));
        expect(t.widget<SectionPage>(find.byType(SectionPage)).sectionId, s);
        expect(find.text('写在$name'), findsOneWidget);
        await t.tap(find.byIcon(CupertinoIcons.back).first);
        await t.pumpAndSettle();
      }
      await cut(paper(top.id, a.id));
      expect(paper(top.id, extra.id), findsOneWidget);
      expect((await read(card.id)).sectionId, isNull);
      expect((await read(card.id)).content, '青山入梦 Moon');
      expect((await read(bCard.id)).sectionId, b.id);
      expect((await read(keep.id)).sectionId, untouched.id);
      final chapterNote = await notes.addInspiration('章内灵感');
      await t.pumpAndSettle();
      await drag(chapterNote.id, paper(bottom.id, 0));
      expect((await read(chapterNote.id)).chapterId, bottom.id);
      expect(
        find.descendant(
          of: find.byKey(ValueKey(('灵感数', (bottom.id, 0)))),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      await tapPaper(paper(bottom.id, 0));
      expect(find.text('本章灵感'), findsOneWidget);
      await t.tap(find.text('章内灵感'));
      await t.pumpAndSettle();
      expect(key('全文编辑框'), findsOneWidget);
      await t.tap(key('编辑器返回'));
      await t.pumpAndSettle();
      await doubleAt(const Offset(42, 570));
      final chapters = await db.select(db.chapters).get();
      expect(chapters.length, 4);
      expect(paper(chapters.last.id, 0), findsOneWidget);
      expect(paper(top.id, 0), findsNothing);
      await t.dragFrom(const Offset(75, 396), const Offset(0, 65));
      await t.pumpAndSettle();
      await t.dragFrom(const Offset(75, 396), const Offset(0, 65));
      await t.pumpAndSettle();
      expect(paper(top.id, extra.id), findsOneWidget);
      for (final target in targets.reversed) {
        if (target == (top.id, a.id)) continue;
        final (c, s) = target;
        await cut(paper(c, s));
      }
      for (final id in attached.values) {
        final value = await read(id);
        expect((value.chapterId, value.sectionId), (null, null));
      }
      expect((await read(keep.id)).sectionId, untouched.id);
      expect(paper(chapters.last.id, 0), findsOneWidget);
    } finally {
      await close();
      await db.close();
    }
  });
}
