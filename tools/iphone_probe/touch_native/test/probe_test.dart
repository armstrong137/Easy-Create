import 'dart:io';
import 'dart:ui' as ui;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_app/core/content_font.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../source/main.dart';
import '../source/branches.dart';
import '../source/sprouting.dart';

void main() {
  late AppDatabase db;
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });
  Future<void> releaseTrial(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
    await db.close();
  }

  Widget trial() => ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider.overrideWithValue(db),
    ],
    child: const TouchApp(),
  );
  testWidgets('发芽途中双击，保留按下时的嫩茎直至主树接上', (t) async {
    await t.pumpWidget(trial());
    final sprout = find.byKey(const ValueKey('sprouting'));
    for (var i = 0; i < 60 && sprout.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    await t.pump();
    await t.pump(const Duration(milliseconds: 310));
    const left = Offset(80, 230);
    await t.tapAt(left);
    await t.pump(const Duration(milliseconds: 70));
    double age() =>
        (t.widget<CustomPaint>(sprout).painter! as Sprouting).progress.value;
    final atTap = age();
    expect(atTap, inExclusiveRange(0, .5));
    await t.tapAt(left);
    await t.pump();
    expect(sprout, findsOneWidget);
    expect(age(), atTap);
    final grown = find.byKey(const ValueKey('maturing'));
    for (var i = 0; i < 60 && grown.evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    expect(grown, findsOneWidget);
    await t.pump(const Duration(milliseconds: 290));
    expect(age(), atTap);
    double branchAge() => t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<GrowingBranch>()
        .first
        .progress
        .value;
    expect(branchAge(), 0);
    await t.pump(const Duration(milliseconds: 530));
    expect(branchAge(), 0);
    await t.pump(const Duration(milliseconds: 400));
    expect(branchAge(), greaterThan(0));
    expect(find.byKey(const ValueKey('maturing')), findsNothing);
    expect(find.byKey(const ValueKey('成树底图')), findsOneWidget);
    await t.pumpAndSettle();
    expect(sprout, findsNothing);
    expect(grown, findsNothing);
    expect(find.text('引\n子'), findsOneWidget);
    await releaseTrial(t);
  });
  for (final chapterCard in [true, false]) {
    testWidgets('双击成熟${chapterCard ? '章牌' : '节牌'}仅聚焦，空白仍可新增', (t) async {
      t.view.physicalSize = const Size(393, 699);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(trial());
      for (
        var i = 0;
        i < 60 && find.byKey(const ValueKey('left')).evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      Future<void> twiceAt(Offset pos) async {
        await t.tapAt(pos);
        await t.pump(const Duration(milliseconds: 70));
        await t.tapAt(pos);
        await t.pumpAndSettle();
      }

      Finder card(int c, int s) => find.byKey(ValueKey(('paper', (c, s))));
      const leftBlank = Offset(43, 575), rightBlank = Offset(350, 575);
      await twiceAt(leftBlank);
      // 图稿仍在异步解码时，嫩茎留在原位，开场动画必须已经停止。
      final opening = find.byKey(const ValueKey('sprouting'));
      if (opening.evaluate().isNotEmpty) {
        final painter = t.widget<CustomPaint>(opening).painter! as Sprouting;
        expect((painter.progress as AnimationController).isAnimating, isFalse);
      }
      for (
        var i = 0;
        i < 60 &&
            find.byKey(const ValueKey(('branch', (1, 0)))).evaluate().isEmpty;
        i++
      ) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      await t.pumpAndSettle();
      expect(opening, findsNothing);
      if (chapterCard) {
        await twiceAt(leftBlank);
      } else {
        await twiceAt(rightBlank);
        await twiceAt(rightBlank);
      }
      await twiceAt(t.getCenter(card(1, chapterCard ? 0 : 1)));
      expect(card(chapterCard ? 3 : 1, chapterCard ? 0 : 3), findsNothing);
      final chosen = t
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<GrowingBranch>()
          .singleWhere((p) => p.selected && p.slot.left == chapterCard);
      expect(chosen.slot, slots[chapterCard ? 0 : 2]);
      if (chapterCard) {
        await twiceAt(rightBlank);
        expect(card(2, 1), findsOneWidget);
        expect(card(1, 1), findsNothing);
        await twiceAt(const Offset(370, 180));
        expect(card(1, 1), findsOneWidget);
      }
      await twiceAt(chapterCard ? leftBlank : rightBlank);
      expect(card(chapterCard ? 3 : 1, chapterCard ? 0 : 3), findsOneWidget);
      if (chapterCard) {
        await twiceAt(const Offset(381, 110));
        expect(card(2, 2), findsOneWidget);
        expect(card(3, 1), findsNothing);
        await twiceAt(rightBlank);
        expect(card(3, 1), findsOneWidget);
      }
      await releaseTrial(t);
    });
  }
  testWidgets('无牌首屏，双击章与节，左右独立滑动、暂存和计时', (t) async {
    t.view.physicalSize = const Size(393, 699);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final picture = GlobalKey();
    if (const bool.fromEnvironment('EXPORT_TOUCH')) {
      await t.runAsync(() async {
        await (FontLoader(
          'ChapterSong',
        )..addFont(rootBundle.load('assets/chapter.ttf'))).load();
        await (FontLoader(
          'ChapterSongHan',
        )..addFont(rootBundle.load('assets/chapter-han.ttf'))).load();
        await (FontLoader(appFontFamily)..addFont(
              rootBundle.load('assets/fonts/EasyCreateChapter-Semibold.ttf'),
            ))
            .load();
        await (FontLoader('EasyCreateBrand')..addFont(
              rootBundle.load(
                'assets/fonts/CormorantGaramond-SemiBoldItalic.ttf',
              ),
            ))
            .load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
    }
    await t.pumpWidget(RepaintBoundary(key: picture, child: trial()));
    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('EXPORT_TOUCH')) return;
      final boundary =
          picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await t.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$name.png').writeAsBytes(data!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    for (
      var i = 0;
      i < 60 && find.byKey(const ValueKey('left')).evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    final sprout = find.byKey(const ValueKey('sprouting'));
    expect(sprout, findsOneWidget);
    await t.pump();
    await capture('intro-0000');
    final seed = t.widget<CustomPaint>(sprout).painter! as Sprouting;
    await t.runAsync(() async {
      Future<List<int>> soil(double phase) async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..translate(-360, -1200);
        Sprouting(
          seed.image,
          AlwaysStoppedAnimation(phase),
          seed.soil,
        ).paint(canvas, const Size(887, 1774));
        final frame = recorder.endRecording();
        final image = await frame.toImage(160, 150);
        final bytes = (await image.toByteData())!.buffer.asUint8List();
        image.dispose();
        frame.dispose();
        return bytes;
      }

      final initial = await soil(0);
      expect(await soil(.12), orderedEquals(initial));
      expect(await soil(.4), isNot(orderedEquals(initial)));
    });
    for (final (ms, name) in [
      (300, 'intro-0300'),
      (600, 'intro-0900'),
      (550, 'intro-1450'),
      (400, 'intro-1850'),
    ]) {
      await t.pump(Duration(milliseconds: ms));
      await capture(name);
    }
    await t.pumpAndSettle();
    expect(sprout, findsNothing);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 180)),
    );
    await t.pump();
    final left = find.byKey(const ValueKey('left')),
        right = find.byKey(const ValueKey('right'));
    Future<void> twice(Finder hit, {double y = 575}) async {
      final pos = Offset(t.getCenter(hit).dx, y);
      await t.tapAt(pos);
      await t.pump(const Duration(milliseconds: 70));
      await t.tapAt(pos);
      await t.pump();
    }

    expect(find.text('引\n子'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    await t.tap(find.byKey(const Key('速记按钮')));
    await t.pumpAndSettle();
    expect(find.text('记下这一刻'), findsOneWidget);
    void checkFont(TextStyle? style) {
      expect(style?.fontFamily, 'ChapterSong');
      expect(style?.fontFamilyFallback, contains('ChapterSongHan'));
      expect(style?.fontFamilyFallback, contains('EasyCreateBrand'));
      expect(style?.fontWeight, FontWeight.w600);
    }

    TextStyle? renderedText(String label) => t
        .widget<RichText>(
          find
              .descendant(of: find.text(label), matching: find.byType(RichText))
              .first,
        )
        .text
        .style;
    final prompt = renderedText('记下这一刻')!;
    expect(prompt.fontFamily, appFontFamily);
    expect(prompt.fontWeight, FontWeight.w700);
    final writing = t.widget<EditableText>(find.byType(EditableText)).style;
    expect(writing.fontFamily, appFontFamily);
    expect(writing.fontFamilyFallback, brandFallback);
    await t.enterText(find.byType(TextField), '永夜 Moon 7');
    await t.pump();
    await capture('font-editor');
    await t.tap(find.text('存入灵感卷轴'));
    await t.pumpAndSettle();
    expect((await db.select(db.inspirations).get()).map((e) => e.content), [
      '永夜 Moon 7',
    ]);
    await capture('empty');
    await t.tap(find.byKey(const Key('魔毯小球')));
    await t.pumpAndSettle();
    expect(find.text('灵感卷轴 · 1'), findsOneWidget);
    expect(find.text('永夜 Moon 7'), findsOneWidget);
    final scroll = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName.endsWith('scroll_full.png'),
    );
    await t.runAsync(() async {
      await precacheImage(t.widget<Image>(scroll).image, t.element(scroll));
    });
    await t.pumpAndSettle();
    expect(
      t
          .widget<RawImage>(
            find.descendant(of: scroll, matching: find.byType(RawImage)),
          )
          .image,
      isNotNull,
    );
    final title = renderedText('灵感卷轴 · 1')!;
    expect(title.fontFamily, appFontFamily);
    expect(title.fontFamilyFallback, brandFallback);
    expect(title.fontWeight, FontWeight.w700);
    await capture('ideas');
    await t.tap(find.byKey(const Key('魔毯收起按钮')));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await twice(right);
    expect(find.text('先双击左侧长出引子'), findsOneWidget);
    checkFont(renderedText('先双击左侧长出引子'));
    await t.pumpAndSettle();
    await twice(left);
    await twice(right);
    expect(find.text('引\n子'), findsOneWidget);
    expect(find.text('第\n一\n节'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 430));
    expect(find.byKey(const ValueKey('maturing')), findsOneWidget);
    await capture('growing');
    final branches = t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<GrowingBranch>();
    expect(branches.length, 2);
    expect(branches.every((p) => p.progress.value == 0), isTrue);
    for (final (ms, name) in [
      (320, 'vine-start'),
      (205, 'vine-rim'),
      (185, 'leaf-paper'),
      (145, 'letter'),
    ]) {
      await t.pump(Duration(milliseconds: ms));
      await capture(name);
    }
    await t.pumpAndSettle();
    await capture('first-pair');
    expect(find.byKey(const ValueKey('maturing')), findsNothing);
    await twice(right);
    await t.pumpAndSettle();
    expect(find.text('第\n二\n节'), findsOneWidget);
    await t.timedDrag(
      right,
      const Offset(0, 31),
      const Duration(milliseconds: 240),
    );
    await t.pumpAndSettle();
    expect(find.text('第\n一\n节'), findsOneWidget);
    await twice(left);
    await t.pumpAndSettle();
    Finder card(int chapter, int section) =>
        find.byKey(ValueKey(('paper', (chapter, section))));
    List<GrowingBranch> paints() => t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter)
        .whereType<GrowingBranch>()
        .toList();
    Future<void> tapCard(int chapter, int section) async {
      await t.tapAt(t.getCenter(card(chapter, section)));
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
    }

    Future<void> closeEditor() async {
      await t.tap(find.byTooltip('返回树'));
      await t.pumpAndSettle();
    }

    Future<void> menu() async {
      await t.tap(find.byTooltip('返回查看计时'));
      await t.pumpAndSettle();
    }

    Future<void> mode(String name) async {
      await menu();
      checkFont(renderedText('复制帧计时'));
      await capture('font-menu');
      await t.tap(find.text(name));
      await t.pumpAndSettle();
    }

    expect(card(1, 1), findsOneWidget);
    expect(card(2, 1), findsNothing);
    await t.tap(find.byKey(const Key('速记按钮')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '小节旁的速记');
    await t.tap(find.text('存入灵感卷轴'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('魔毯小球')));
    await t.pumpAndSettle();
    expect(find.text('灵感卷轴 · 2'), findsOneWidget);
    expect(find.text('永夜 Moon 7'), findsOneWidget);
    expect(
      t.getCenter(find.text('永夜 Moon 7')).dy,
      lessThan(t.getCenter(find.text('小节旁的速记')).dy),
    );
    await capture('ideas-two');
    await t.tap(find.byKey(const Key('魔毯收起按钮')));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await twice(right);
    await t.pump(const Duration(milliseconds: 110));
    await twice(right);
    final growing = paints()
        .where((p) => !p.slot.left && p.progress.value < 1)
        .toList();
    expect(growing.length, 2);
    expect(
      growing.first.progress.value,
      greaterThan(growing.last.progress.value),
    );
    await t.pumpAndSettle();
    await capture('six-seats');
    final upper = find.text('第\n一\n节').first;
    final lower = find.text('第\n一\n节').last;
    final topBefore = t.getCenter(upper), bottomBefore = t.getCenter(lower);
    final gesture = await t.startGesture(topBefore);
    await gesture.moveBy(const Offset(0, -23));
    await t.pump();
    await gesture.moveBy(const Offset(0, -40));
    await t.pump();
    expect(t.getCenter(upper).dy, lessThan(topBefore.dy - 5));
    expect(t.getCenter(lower), bottomBefore);
    expect(find.byType(AlertDialog), findsNothing);
    await capture('upper-drag-mid');
    await gesture.up();
    await t.pumpAndSettle();
    expect(t.getCenter(upper), topBefore);
    for (final c in [1, 2]) {
      for (final sec in [1, 2]) {
        await tapCard(c, sec);
        expect(find.byType(TextField), findsOneWidget);
        expect(
          t.widget<TextField>(find.byType(TextField)).autofillHints,
          isNull,
        );
        final note = '章$c 节$sec 草稿';
        await t.enterText(find.byType(TextField), note);
        await closeEditor();
        final selected = paints()
            .where((p) => !p.slot.left && p.selected)
            .single;
        expect(selected.slot, slots[2 + (c - 1) * 2 + sec - 1]);
      }
    }
    await t.dragFrom(t.getCenter(card(1, 2)), const Offset(0, 110));
    await t.pumpAndSettle();
    expect(
      paints().singleWhere((p) => p.slot.left && p.selected).slot,
      slots[0],
    );
    expect(
      paints().singleWhere((p) => !p.slot.left && p.selected).slot,
      slots[2],
    );
    await twice(right, y: 180);
    await t.pumpAndSettle();
    expect(card(1, 1), findsNothing);
    expect(card(1, 3), findsOneWidget);
    expect(card(2, 1), findsOneWidget);
    expect(card(2, 2), findsOneWidget);
    await t.dragFrom(t.getCenter(card(2, 2)), const Offset(0, 125));
    await t.pumpAndSettle();
    expect(
      paints().singleWhere((p) => !p.slot.left && p.selected).slot,
      slots[4],
    );
    expect(card(1, 3), findsOneWidget);
    await capture('selected-lower');
    await tapCard(1, 0);
    expect(
      paints().singleWhere((p) => !p.slot.left && p.selected).slot,
      slots[3],
    );
    await capture('selected-upper');
    // 右下远处空白不归下章组，滑动继续浏览当前选中的上章。
    await t.dragFrom(const Offset(381, 570), const Offset(0, 75));
    await t.pumpAndSettle();
    expect(
      paints().singleWhere((p) => p.slot.left && p.selected).slot,
      slots[0],
    );
    expect(
      paints().singleWhere((p) => !p.slot.left && p.selected).slot,
      slots[2],
    );
    await tapCard(1, 2);
    expect(find.text('章1 节2 草稿'), findsOneWidget);
    await closeEditor();
    await mode('A · 静态六枝原画');
    expect(find.byKey(const ValueKey('left')), findsNothing);
    expect(paints(), isEmpty);
    await capture('mode-a');
    await mode('B · 无生长');
    await tapCard(1, 2);
    expect(find.text('章1 节2 草稿'), findsOneWidget);
    await closeEditor();
    await twice(right, y: 180);
    expect(paints().every((p) => p.progress.value == 1), isTrue);
    await capture('mode-b');
    await mode('C · 有生长');
    expect(card(1, 4), findsOneWidget);
    await capture('mode-c');
    await tapCard(1, 0);
    expect(find.text('章节名称'), findsOneWidget);
    checkFont(renderedText('章节名称'));
    checkFont(renderedText('保存'));
    await t.enterText(find.byType(TextFormField), '山河');
    await t.tap(find.text('保存'));
    await t.pumpAndSettle();
    final renamed = t.widget<Text>(find.text('山\n河'));
    expect(renamed.style!.fontFamily, 'ChapterSong');
    expect(renamed.style!.fontFamilyFallback, contains('ChapterSongHan'));
    await capture('renamed-shanhe');
    await twice(left);
    await t.pumpAndSettle();
    expect(card(1, 0), findsNothing);
    expect(card(2, 0), findsOneWidget);
    expect(card(3, 0), findsOneWidget);
    expect(card(2, 1), findsOneWidget);
    expect(card(3, 1), findsNothing);
    Future<void> hold(Finder target) async {
      await t.longPressAt(t.getCenter(target));
      await t.pumpAndSettle();
    }

    await hold(card(2, 1));
    expect(find.textContaining('所属章：《第一章》'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    await tapCard(2, 1);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      '章2 节1 草稿',
    );
    await closeEditor();
    await hold(card(2, 1));
    await t.tap(find.text('确认删除'));
    await t.pumpAndSettle();
    expect(card(2, 1), findsNothing);
    expect(
      find.descendant(of: card(2, 2), matching: find.text('第\n一\n节')),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    await twice(right, y: 180);
    await t.pumpAndSettle();
    await tapCard(2, 3);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await closeEditor();
    await hold(card(2, 0));
    expect(find.textContaining('2 个小节'), findsOneWidget);
    checkFont(renderedText('确认删除'));
    await capture('delete-confirm');
    await t.tap(find.text('确认删除'));
    await t.pumpAndSettle();
    expect(card(2, 0), findsNothing);
    expect(card(1, 0), findsOneWidget);
    expect(
      find.descendant(of: card(3, 0), matching: find.text('第\n一\n章')),
      findsOneWidget,
    );
    expect(find.text('山\n河'), findsOneWidget);
    await t.longPressAt(const Offset(50, 575));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(card(4, 0), findsNothing);
    for (final c in [3, 1]) {
      await hold(card(c, 0));
      await t.tap(find.text('确认删除'));
      await t.pumpAndSettle();
    }
    expect(paints(), isEmpty);
    await capture('empty-after-delete');
    await twice(left);
    await t.pumpAndSettle();
    expect(card(4, 0), findsOneWidget);
    expect(find.text('引\n子'), findsOneWidget);
    await twice(right);
    await t.pumpAndSettle();
    await tapCard(4, 1);
    expect(
      t.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    await closeEditor();
    expect(t.binding.hasScheduledFrame, isFalse);
    await releaseTrial(t);
  });
}
