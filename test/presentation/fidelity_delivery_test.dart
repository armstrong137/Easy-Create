import 'dart:io';
import 'dart:ui' as ui;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/home/planet_scene/planet_scene.dart'
    show advanced3DProvider;
import 'package:novel_app/presentation/outline/outline_page.dart';
import 'package:novel_app/presentation/outline/tree_scene/fidelity/fidelity_book_growth.dart';
import 'package:novel_app/presentation/outline/tree_scene/fidelity/fidelity_outline_reading.dart';
import 'package:novel_app/presentation/outline/tree_scene/fidelity/fidelity_resources.dart';
import 'package:novel_app/presentation/outline/tree_scene/fidelity/fidelity_reading_probe.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'package:novel_app/presentation/section/section_page.dart';

void main() {
  if (const bool.fromEnvironment('CAPTURE_FIXED_GROWTH')) {
    TestWidgetsFlutterBinding.ensureInitialized();
    test('按固定机位输出正式生长画面、时间和树龄', () async {
      await (FontLoader(
            'EasyCreateChapter',
          )..addFont(rootBundle.load('assets/fonts/EasyCreateChapter-Semibold.ttf')))
          .load();
      final resources = await FidelityResources.load();
      addTearDown(resources.dispose);
      final folder = Directory('build/qa/delivery/fixed-film')
        ..createSync(recursive: true);
      const size = Size(1088, 1446);
      for (var i = 0; i <= 150; i++) {
        final age = i / 150;
        final picture = ui.PictureRecorder();
        final canvas = Canvas(picture);
        resources.asset.drawParchment(canvas, size, 1);
        BookGrowthPainter(resources.growth, age).paint(canvas, size);
        final stamp = TextPainter(
          text: TextSpan(
            text:
                '${(i / 30).toStringAsFixed(2)} s     树龄 ${age.toStringAsFixed(3)}',
            style: const TextStyle(
              fontFamily: 'EasyCreateChapter',
              fontSize: 28,
              color: Color(0xff443322),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        stamp.paint(canvas, Offset((size.width - stamp.width) / 2, 1372));
        stamp.dispose();
        final frame = picture.endRecording();
        final image = await frame.toImage(1088, 1446);
        frame.dispose();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File(
          '${folder.path}/${i.toString().padLeft(4, '0')}.png',
        ).writeAsBytesSync(bytes!.buffer.asUint8List());
      }
    }, timeout: const Timeout(Duration(minutes: 4)));
  }

  testWidgets('默认大纲用真实纸窗完成创建、挂章、写作和小节回程', (tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = NovelRepository(db);
    final cards = InspirationRepository(db);
    final old = (await repo.createNovel(title: '另一本'))!;
    await repo.createChapter(novelId: old.id);
    final novel = (await repo.createNovel(title: '星野'))!;
    final note = await cards.addInspiration('未完成的星图');
    final boundary = GlobalKey();
    await tester.runAsync(() async {
      await (FontLoader(
            'EasyCreateChapter',
          )..addFont(rootBundle.load('assets/fonts/EasyCreateChapter-Semibold.ttf')))
          .load();
      await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
            rootBundle.load(
              'packages/cupertino_icons/assets/CupertinoIcons.ttf',
            ),
          ))
          .load();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          advanced3DProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'EasyCreateChapter'),
          home: RepaintBoundary(
            key: boundary,
            child: Stack(
              fit: StackFit.expand,
              children: [
                OutlinePage(novelId: novel.id, title: novel.title),
                Positioned(
                  left: 0,
                  bottom: 0,
                  child: Draggable<Inspiration>(
                    data: note,
                    feedback: const SizedBox.square(dimension: 10),
                    child: const SizedBox.square(
                      key: Key('测试卡片'),
                      dimension: 35,
                      child: ColoredBox(color: Colors.transparent),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final load = find.byType(FutureBuilder<FidelityResources>);
    expect(load, findsOneWidget);
    final surface = find.byType(IllustratedReadingSurface);
    for (var i = 0; i < 500 && surface.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    final probe = find.byType(FidelityReadingProbe);
    Map<String, String> labels() =>
        tester.widget<FidelityReadingProbe>(probe).labelIds;
    Offset point(String slot) {
      final target = find
          .descendant(of: surface, matching: find.byType(CustomPaint))
          .first;
      final dynamic painter = tester.widget<CustomPaint>(target).painter;
      final path = painter.paths[slot] as Path;
      final center = path.getBounds().center;
      expect(path.contains(center), isTrue);
      return tester.getTopLeft(target) + center;
    }

    var recording = const bool.fromEnvironment('CAPTURE_GROWTH');
    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('CAPTURE_DELIVERY') && !recording) return;
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage(
          pixelRatio: tester.view.devicePixelRatio,
        );
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final file = File('build/qa/delivery/outline-$name.png');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    // 正常入口按 20 帧/秒推进测试时钟，帧序与真实绘制使用的树龄一起归档。
    final frames = <String>[];
    Future<void> record(int count) async {
      if (!recording) return;
      for (int i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        final state = tester.widget<FidelityReadingProbe>(probe);
        final index = frames.length;
        final age = state.drawCurrentTree?.age ?? 1;
        frames.add('$index,${index * 50},$age,${state.overview}');
        await capture('film/${index.toString().padLeft(4, '0')}');
      }
    }

    expect(surface, findsOneWidget);
    expect(labels(), isEmpty);
    await capture('empty');
    await record(10);
    Future<void> operate(String key) async {
      if (key == '魔树全景切换') {
        await tester.tap(find.byKey(Key(key)));
        return;
      }
      final box = tester.getRect(surface);
      final point = Offset(key == '左空白区' ? box.left + 6 : box.right - 6,
          box.top + box.height * .82);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(point);
    }
    for (final key in ['左空白区', '右空白区']) {
      await operate(key);
      await record(32);
      await tester.pumpAndSettle();
    }
    final container = ProviderScope.containerOf(
      tester.element(find.byType(OutlinePage)),
      listen: false,
    );
    final current = container
        .read(outlineProvider(novel.id))
        .requireValue
        .single;
    final chapter = current.chapter.id;
    final section = current.sections.single.id;
    expect(labels(), {
      'chapter-b': 'chapter:$chapter',
      'section-b': 'section:$section',
    });
    await capture('first');
    final chapterAt = point('chapter-b');
    final start = tester.getCenter(find.byKey(const Key('测试卡片')));
    await tester.pump();
    final drag = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveTo(chapterAt);
    await tester.pump(const Duration(milliseconds: 100));
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      container
          .read(chapterInspirationsProvider(novel.id))
          .requireValue[chapter]
          ?.single
          .id,
      note.id,
    );
    await tester.longPressAt(chapterAt);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('菜单本章灵感')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('未完成的星图'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('全文编辑框')), '星图的背面是故乡。');
    await tester.tap(find.byKey(const Key('编辑器返回')));
    await tester.pumpAndSettle();
    expect(
      container
          .read(chapterInspirationsProvider(novel.id))
          .requireValue[chapter]
          ?.single
          .content,
      '星图的背面是故乡。',
    );
    await tester.tapAt(point('section-b'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).sectionId,
      section,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(labels()['chapter-b'], 'chapter:$chapter');
    Future<void> add(String key) async {
      await operate(key);
      await record(key == '魔树全景切换' ? 12 : 32);
      await tester.pumpAndSettle();
    }

    for (var i = 2; i <= 11; i++) {
      await add('左空白区');
      final outline = container.read(outlineProvider(novel.id)).requireValue;
      expect(outline.length, i);
      expect(labels()['chapter-b'], 'chapter:${outline.last.chapter.id}');
      expect(labels().length, i <= 10 ? 2 : 1);
      if (i == 2) {
        await capture('near-2');
        // 430 宽第二章的下框木心到主干之间，不能出现整列露底的断枝。
        final target = find
            .descendant(of: surface, matching: find.byType(CustomPaint))
            .first;
        final painter = tester.widget<CustomPaint>(target).painter!;
        final recorder = ui.PictureRecorder();
        painter.paint(
          Canvas(recorder)..translate(-180, -726),
          tester.getSize(target),
        );
        final picture = recorder.endRecording();
        final gaps = await tester.runAsync(() async {
          final image = await picture.toImage(54, 32);
          final bytes = (await image.toByteData())!;
          image.dispose();
          return <int>[
            for (var x = 0; x < 54; x++)
              if (!List.generate(
                32,
                (y) => bytes.getUint8((y * 54 + x) * 4 + 3),
              ).any((alpha) => alpha >= 200))
                x + 180,
          ];
        });
        picture.dispose();
        expect(gaps, isEmpty, reason: '第二章下框托枝未接入主干');
      }
      if (i == 4 || i == 10 || i == 11) {
        await capture('near-$i');
        await add('魔树全景切换');
        await capture('full-$i');
        await add('魔树全景切换');
      }
    }
    await add('右空白区');
    await add('右空白区');
    await capture('crown');
    if (recording) {
      recording = false;
      File(
        'build/qa/delivery/outline-film/frames.csv',
      ).writeAsStringSync(['frame,ms,age,overview', ...frames].join('\n'));
    }
    expect(labels(), contains('section-a'));
    final last = labels()['chapter-b'];
    await tester.dragFrom(const Offset(96, 400), const Offset(0, 160));
    await tester.pumpAndSettle();
    expect(labels()['chapter-b'], isNot(last));
    expect(labels(), contains('chapter-a'));
    expect(tester.widget<FidelityReadingProbe>(probe).drawCurrentTree, isNull);
    await tester.dragFrom(const Offset(96, 400), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(labels()['chapter-b'], last);
    for (final size in const [
      Size(360, 800),
      Size(900, 1280),
      Size(756, 369),
      Size(430, 932),
    ]) {
      for (final dpr in [1.0, 3.0]) {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = size * dpr;
        await tester.pumpAndSettle();
        expect(labels()['chapter-b'], last);
        for (final slot in labels().keys) {
          expect(
            tester.getRect(surface).contains(point(slot)),
            isTrue,
            reason: '$size $dpr $slot',
          );
        }
        await capture('viewport-${size.width.toInt()}-${dpr.toInt()}');
      }
    }
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 932);
    await tester.pumpAndSettle();
    final sameAsset = tester.widget<FidelityReadingProbe>(probe).asset;
    for (var i = 0; i < 20; i++) {
      await add('魔树全景切换');
      await add('魔树全景切换');
      expect(tester.widget<FidelityReadingProbe>(probe).asset, same(sameAsset));
      expect(labels()['chapter-b'], last);
    }
    for (final count in [30, 100, 1000]) {
      final existing = container
          .read(outlineProvider(novel.id))
          .requireValue
          .length;
      await db.batch((batch) {
        batch.insertAll(db.chapters, [
          for (int i = existing; i < count - 1; i++)
            ChaptersCompanion.insert(
              novelId: novel.id,
              title: '试章$i',
              sortOrder: i,
            ),
        ]);
      });
      await tester.pumpAndSettle();
      await add('左空白区');
      final outline = container.read(outlineProvider(novel.id)).requireValue;
      expect(outline.length, count);
      expect(labels(), {'chapter-b': 'chapter:${outline.last.chapter.id}'});
      await add('右空白区');
      await capture('scale-$count');
      final pointInView = point('section-b');
      expect(tester.getRect(surface).contains(pointInView), isTrue);
      await tester.tapAt(pointInView);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final sectionId = container
          .read(outlineProvider(novel.id))
          .requireValue
          .last
          .sections
          .single
          .id;
      expect(
        tester.widget<SectionPage>(find.byType(SectionPage)).sectionId,
        sectionId,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final chapterPoint = point('chapter-b');
      await tester.tapAt(chapterPoint);
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tapAt(chapterPoint);
      await tester.pumpAndSettle();
      final name = '星野第$count章';
      await tester.enterText(find.byKey(const Key('重命名输入框')), name);
      await tester.tap(find.byKey(const Key('重命名确认按钮')));
      await tester.pumpAndSettle();
      expect(
        container
            .read(outlineProvider(novel.id))
            .requireValue
            .last
            .chapter
            .title,
        name,
      );
      await tester.dragFrom(const Offset(88, 400), const Offset(0, 160));
      await tester.pumpAndSettle();
      expect(labels()['chapter-b'], 'chapter:${outline[count - 2].chapter.id}');
      expect(
        tester.widget<FidelityReadingProbe>(probe).drawCurrentTree,
        isNull,
      );
      await tester.dragFrom(const Offset(88, 400), const Offset(0, -160));
      await tester.pumpAndSettle();
      expect(labels()['chapter-b'], 'chapter:${outline.last.chapter.id}');
      // 长书跳到抽样章后，按实际纸窗长按。相邻章节的滑动由上面的手势覆盖。
      for (final index in [0, count ~/ 2 - 1, count - 1]) {
        final snapshot = container.read(outlineProvider(novel.id)).requireValue;
        final target = snapshot[index].chapter;
        tester
            .widget<FidelityOutlineReading>(find.byType(FidelityOutlineReading))
            .onSelect!('chapter:${target.id}');
        await tester.pumpAndSettle();
        final slot = index == 0 ? 'chapter-a' : 'chapter-b';
        expect(labels()[slot], 'chapter:${target.id}');
        expect(
          tester.widget<FidelityReadingProbe>(probe).drawCurrentTree,
          isNull,
        );
        await tester.longPressAt(point(slot));
        await tester.pumpAndSettle();
        expect(find.text(target.title), findsOneWidget);
        await tester.tap(find.text('取消'));
        await tester.pumpAndSettle();
      }
    }
    await tester.longPressAt(point('chapter-b'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('菜单删除')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('删除确认按钮')));
    await tester.pumpAndSettle();
    final remaining = container.read(outlineProvider(novel.id)).requireValue;
    expect(remaining, hasLength(999));
    expect(labels()['chapter-b'], 'chapter:${remaining.last.chapter.id}');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
