import 'dart:typed_data' show Float64List;
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'fidelity_canopy.dart';
import 'fidelity_twigs.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'dart:ui' show PictureRecorder;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'package:novel_app/presentation/section/section_page.dart';
import 'fidelity_live_outline.dart';
import 'fidelity_outline_reading.dart';
import 'fidelity_reading_probe.dart';

void main() {
  testWidgets('实时订阅、切章、进入正式小节改名并返回原焦点', (tester) async {
    const root =
        'build/qa/fidelity-execution-baseline/paired-review/project/tree_fidelity_candidate';
    const size = Size(430, 839);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() => db.close().timeout(const Duration(seconds: 5)));
    final repo = NovelRepository(db);
    final (novel, a, first, second, b) = (await tester.runAsync(() async {
      final novel = (await repo.createNovel(title: '书'))!;
      final a = await repo.createChapter(novelId: novel.id, title: '开端');
      final first = await repo.createSection(chapterId: a.id, title: '旧名');
      final second = await repo.createSection(chapterId: a.id, title: '第二节');
      final b = await repo.createChapter(novelId: novel.id, title: '终章');
      return (novel, a, first, second, b);
    }))!;
    final cards = InspirationRepository(db);
    final card = (await tester.runAsync(() async {
      final item = await cards.addInspiration('旧正文');
      await cards.assignToSection(item.id, first.id);
      return item;
    }))!;
    const source = 'assets/source/magic_tree/fidelity_v1';
    final layout = jsonDecode(
      File('$source/art_layout.json').readAsStringSync(),
    );
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    final art = (await tester.runAsync(
      () => IllustratedArtAsset.load(
        '$root/tree_soil.json',
        loadReadingDetail: true,
        matureLayers: layout['matureReferenceVisibleLayers'],
        readingViewport: size,
        cameraBounds: tree.ellipse,
        read: (p) async => ByteData.sublistView(await File(p).readAsBytes()),
      ),
    ))!;
    addTearDown(art.dispose);
    final master = layout['matureReferenceVisibleLayers']['sourceId'];
    final page = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
        await File('$source/raw/$master.png').readAsBytes(),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return image;
    }))!;
    addTearDown(page.dispose);
    final sheet = (await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
        await File('$source/raw/plaque-support-sheet-v1.png').readAsBytes(),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return image;
    }))!;
    addTearDown(sheet.dispose);
    final twigs = FidelityTwigs(tree, page, supportSheet: sheet);
    await tester.runAsync(
      () =>
          (FontLoader('LXGWWenKai')..addFont(
                File(
                  'assets/fonts/LXGWWenKaiLite-Medium.ttf',
                ).readAsBytes().then(ByteData.sublistView),
              ))
              .load(),
    );
    // 同一根枝的每个像素只能取自前绘或后绘，分界处不能漏画或重复叠加。
    await tester.runAsync(() async {
      final rows = <List<int>>[];
      for (final step in [0, 1, 2, 3, 4]) {
        final g = step / 4;
        final port = tree.branch(500).portAt(g);
        Future<ByteData> sample(int order) async {
          final rec = PictureRecorder();
          final c = Canvas(rec)..scale(2);
          void branch(Canvas canvas, [double? pixel]) {
            twigs.draw(canvas, [500], extent: 500 + g, pixel: pixel);
          }

          late Float64List matrix;
          art.drawReading(
            c,
            size,
            chapterPort: port,
            onlyAssigned: true,
            drawBehindTree: (canvas) {
              if (order == 0) branch(canvas);
              if (order == 2) {
                matrix = canvas.getTransform();
              }
            },
            drawBranches: order == 1
                ? (canvas, _, m) =>
                      branch(canvas, 1 / Offset(m[0], m[1]).distance)
                : null,
          );
          if (order == 2) {
            c.scale(.5);
            c.transform(matrix);
            branch(c);
          }
          final pic = rec.endRecording();
          final img = await pic.toImage(860, 1678);
          pic.dispose();
          final data = (await img.toByteData())!;
          img.dispose();
          return data;
        }

        final back = await sample(0),
            split = await sample(1),
            front = await sample(2);
        var above = 0, below = 0, seams = 0, rounded = 0;
        for (var i = 0; i < back.lengthInBytes; i += 4) {
          final a = back.getUint32(i),
              b = split.getUint32(i),
              c = front.getUint32(i);
          if (b != a && b != c) {
            // 前绘对照经过 getTransform 回读，单独记录 RGB 量化误差，alpha 必须完全一致。
            if (split.getUint8(i + 3) != front.getUint8(i + 3) ||
                [0, 1, 2].any(
                  (k) =>
                      (split.getUint8(i + k) - front.getUint8(i + k)).abs() > 2,
                )) {
              seams++;
            } else {
              rounded++;
            }
          } else if (a != c) {
            if (b == a) {
              below++;
            } else {
              above++;
            }
          }
        }
        rows.add([step, above, below, rounded, seams]);
      }
      await File('build/qa/rear-growth.json').writeAsString(jsonEncode(rows));
      for (final row in rows) {
        expect(row.last, 0, reason: row.toString());
      }
      expect(rows.last[1], greaterThan(0));
      expect(rows.last[2], greaterThan(0));
    });
    final groundY =
        jsonDecode(
              File('$root/tree_soil.json').readAsStringSync(),
            )['readingGroundY']
            as num;
    final measurements = <List<num>>[];
    for (final viewport in [
      const Size(360, 800),
      size,
      const Size(430, 932),
      const Size(900, 1280),
    ]) {
      for (var index = 1; index < 10; index++) {
        final recording = PictureRecorder();
        final paths = <String, Path>{};
        final port = tree.port(index);
        late double ground;
        final window = art.drawReading(
          Canvas(recording),
          viewport,
          chapterPort: port,
          paperPaths: paths,
          drawBehindTree: (canvas) {
            final m = canvas.getTransform();
            ground = m[13] + m[5] * groundY;
          },
          drawBranches: (_, ports, _) =>
              expect((ports['chapter-b']! - port).distance, lessThan(.001)),
        );
        recording.endRecording().dispose();
        expect(window, hasLength(4));
        for (final e in window.entries) {
          expect(e.value.frame.top, greaterThanOrEqualTo(63.99));
          expect(
            e.value.frame.bottom,
            lessThanOrEqualTo(viewport.height - 63.99),
          );
          expect(e.value.paper.height, greaterThanOrEqualTo(120));
          expect(e.value.fontSize, greaterThanOrEqualTo(18));
          expect(paths[e.key]!.contains(e.value.paper.center), isTrue);
        }
        final overview = PictureRecorder();
        late double overviewGround;
        final full = art.drawReading(
          Canvas(overview),
          viewport,
          chapterPort: port,
          overview: 1,
          drawBehindTree: (canvas) {
            final m = canvas.getTransform();
            overviewGround = m[13] + m[5] * groundY;
            expect(m[13], greaterThanOrEqualTo(7.99));
            expect(m[12], greaterThanOrEqualTo(7.99));
            expect(
              m[12] + m[0] * art.canvas.width,
              lessThanOrEqualTo(viewport.width - 7.99),
            );
            expect(
              m[13] + m[5] * art.canvas.height,
              lessThanOrEqualTo(viewport.height - 79.99),
            );
          },
        );
        overview.endRecording().dispose();
        for (final seat in full.values) {
          expect(seat.frame.top, greaterThanOrEqualTo(7.99));
          expect(seat.frame.bottom, lessThanOrEqualTo(viewport.height - 79.99));
        }
        measurements.add([
          viewport.width,
          viewport.height,
          index + 1,
          ground,
          overviewGround,
        ]);
      }
    }
    await tester.runAsync(
      () => File(
        'build/qa/trunk-ground.json',
      ).writeAsString(jsonEncode(measurements)),
    );
    for (final row in measurements) {
      if (row[2] <= 5) {
        expect(
          row[3],
          lessThanOrEqualTo(row[1] - 15.99),
          reason: row.toString(),
        );
      }
    }
    final rec = PictureRecorder();
    final seats = art.drawReading(Canvas(rec), size);
    rec.endRecording().dispose();
    final requests = <int>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          home: FidelityLiveOutline(
            novelId: novel.id,
            asset: art,
            twigs: twigs,
            onRenameChapter: requests.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    IllustratedReadingSurface surface() =>
        tester.widget<IllustratedReadingSurface>(
          find.byType(IllustratedReadingSurface),
        );
    Future<void> tap(String seat, {bool twice = false}) async {
      final shot = PictureRecorder();
      final current = surface();
      final p = art
          .drawReading(
            Canvas(shot),
            size,
            chapterPort: current.chapterPort,
            cameraPort: current.cameraPort,
            titles: current.titles,
            onlyAssigned: true,
          )[seat]!
          .paper
          .center;
      shot.endRecording().dispose();
      await tester.tapAt(p);
      if (twice) {
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(p);
      }
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    expect(surface().titles.values, unorderedEquals(['开端', '终章']));
    await tap('chapter-a');
    expect(surface().titles['section-a'], '旧名');
    await tap('section-a');
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).sectionId,
      first.id,
    );
    await tester.enterText(find.byType(TextField), '风雪夜');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('主区卡_${card.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('全文编辑框')), '风雪夜的正文');
    await tester.tap(find.byKey(const Key('编辑器返回')));
    await tester.pumpAndSettle();
    expect((await db.select(db.inspirations).getSingle()).content, '风雪夜的正文');
    await tester.tap(find.byIcon(CupertinoIcons.back));
    await tester.pumpAndSettle();
    expect(surface().titles['section-a'], '风雪夜');
    expect(surface().activePlaques, {'chapter-a', 'section-a'});
    Future<void> swipe(Offset start, Offset delta) async {
      await tester.dragFrom(start, delta);
      await tester.pumpAndSettle();
      expect(find.byType(SectionPage), findsNothing);
      expect(surface().asset, same(art));
    }

    const up = Offset(0, -110), down = Offset(0, 110);
    final left = seats['chapter-a']!.paper.center;
    final right = seats['section-a']!.paper.center;
    await swipe(left, down);
    await swipe(right, down);
    expect(surface().activePlaques, {'chapter-a', 'section-a'});
    await swipe(right, up);
    expect(surface().activePlaques, {'chapter-a', 'section-b'});
    await swipe(left, up);
    expect(surface().activePlaques, {'chapter-b'});
    await swipe(right, up);
    expect(surface().activePlaques, {'chapter-b'});
    await swipe(const Offset(214, 400), const Offset(70, 130));
    expect(surface().activePlaques, {'chapter-a', 'section-b'});
    expect(surface().progress.values, everyElement(1.0));
    await swipe(const Offset(350, 400), down);
    expect(surface().activePlaques, {'chapter-a', 'section-a'});
    await tap('section-b', twice: true);
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).sectionId,
      second.id,
    );
    await tester.tap(find.byIcon(CupertinoIcons.back));
    await tester.pumpAndSettle();
    await tap('chapter-b', twice: true);
    expect(requests, [b.id]);
    await repo.renameChapter(a.id, '初雪');
    await tester.pumpAndSettle();
    expect(surface().titles['chapter-a'], '初雪');
    await tester.tapAt(seats['section-b']!.paper.center);
    await repo.deleteSection(second.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(surface().titles['section-b'], '风雪夜');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(SectionPage), findsNothing);
    expect(surface().titles['section-b'], '风雪夜');
    await tester.tapAt(seats['section-b']!.paper.center);
    await repo.deleteChapter(a.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(SectionPage), findsNothing);
    await tester.pumpAndSettle();
    expect(surface().titles, {'chapter-b': '终章'});
    // 用同一个订阅逐次写入，跨越第十章时从单章切回双章。
    var latest = b;
    for (var i = 2; i <= 30; i++) {
      latest = await repo.createChapter(novelId: novel.id, title: '第$i章');
    }
    for (var i = 1; i <= 3; i++) {
      await repo.createSection(chapterId: latest.id, title: '终篇$i');
    }
    await tester.pumpAndSettle();
    expect(surface().titles, {
      'chapter-b': '第30章',
      'section-a': '终篇2',
      'section-b': '终篇3',
    });
    expect(surface().chapterPort, tree.port(29));
    final scene = surface();
    final shot = PictureRecorder();
    final canvas = Canvas(shot)
      ..scale(3)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final paths = <String, Path>{};
    final frames = art.drawReading(
      canvas,
      size,
      chapterPort: scene.chapterPort,
      titles: scene.titles,
      onlyAssigned: true,
      paperPaths: paths,
      activePlaques: scene.activePlaques,
      drawBranches: (target, ports, matrix) {
        expect((ports['chapter-b']! - tree.port(29)).distance, lessThan(.0001));
        expect(ports.keys, unorderedEquals(scene.titles.keys));
        scene.drawBranches!(target, ports, matrix);
      },
    );
    for (final entry in frames.entries) {
      expect(paths[entry.key]!.contains(entry.value.paper.center), isTrue);
      expect(entry.value.frame.top, greaterThanOrEqualTo(64));
      expect(entry.value.frame.bottom, lessThanOrEqualTo(size.height - 64));
    }
    for (final viewport in [
      const Size(360, 744),
      size,
      const Size(756, 369),
      const Size(900, 1280),
    ]) {
      for (final index in [10, 29, 99, 999]) {
        final recorder = PictureRecorder();
        final hit = <String, Path>{};
        final point = tree.port(index);
        final layout = art.drawReading(
          Canvas(recorder),
          viewport,
          chapterPort: point,
          titles: scene.titles,
          onlyAssigned: true,
          paperPaths: hit,
          drawBranches: (target, ports, matrix) {
            expect((ports['chapter-b']! - point).distance, lessThan(.001));
            twigs.draw(
              target,
              [index],
              extent: 1000,
              pixel: 1 / Offset(matrix[0], matrix[1]).distance,
            );
            twigs.drawSupports(target, ports);
          },
        );
        recorder.endRecording().dispose();
        expect(layout.length, viewport.width > viewport.height ? 2 : 3);
        for (final e in layout.entries) {
          final f = e.value.frame;
          expect(f.left, greaterThanOrEqualTo(0));
          expect(f.right, lessThanOrEqualTo(viewport.width));
          expect(f.top, greaterThanOrEqualTo(63.99));
          expect(f.bottom, lessThanOrEqualTo(viewport.height - 63.99));
          expect(hit[e.key]!.contains(e.value.paper.center), isTrue);
          expect(e.value.paper.height, greaterThanOrEqualTo(120));
        }
      }
    }
    final picture = shot.endRecording();
    await tester.runAsync(() async {
      final image = await picture.toImage(1290, 2517);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        'build/qa/live-30.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
    picture.dispose();
    expect(
      frames['section-b']!.frame.top - frames['section-a']!.frame.bottom,
      closeTo(16, .001),
    );
    final toggle = find.byKey(const Key('魔树全景切换'));
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final zoom = surface().overview;
    expect(zoom, inExclusiveRange(0, 1));
    final half = PictureRecorder();
    final halfSeats = art.drawReading(
      Canvas(half),
      size,
      overview: zoom,
      chapterPort: scene.chapterPort,
      titles: scene.titles,
      onlyAssigned: true,
    );
    half.endRecording().dispose();
    final midPaper = halfSeats['section-a']!.paper;
    final oldPaper = frames['section-a']!.paper;
    final movingPoint =
        midPaper.center +
        Offset(
          (midPaper.center.dx - oldPaper.center.dx).sign * midPaper.width * .25,
          (midPaper.center.dy - oldPaper.center.dy).sign *
              midPaper.height *
              .25,
        );
    expect(frames['section-a']!.paper.contains(movingPoint), isFalse);
    await tester.tapAt(movingPoint);
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).initialTitle,
      '终篇2',
    );
    await tester.tap(find.byIcon(CupertinoIcons.back));
    await tester.pumpAndSettle();
    expect(surface().overview, 1);
    expect(surface().titles['section-b'], '终篇2');
    for (final viewport in [
      const Size(756, 369),
      const Size(360, 744),
      const Size(900, 1280),
      size,
    ]) {
      await tester.binding.setSurfaceSize(viewport);
      await tester.pumpAndSettle();
      final current = surface();
      expect(current.overview, 1);
      expect(current.asset, same(art));
      final full = PictureRecorder();
      final c = Canvas(full)
        ..scale(3)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      final windows = <String, Path>{};
      final overviewSeats = art.drawReading(
        c,
        viewport,
        overview: 1,
        chapterPort: current.chapterPort,
        cameraPort: current.cameraPort,
        onlyAssigned: true,
        titles: current.titles,
        activePlaques: current.activePlaques,
        paperPaths: windows,
        drawBranches: current.drawBranches,
        drawBehindTree: (target) {
          final m = target.getTransform();
          expect(m[0], closeTo(m[5], .00001));
          expect(m[12] / 3, greaterThanOrEqualTo(7.99));
          expect(m[13] / 3, greaterThanOrEqualTo(7.99));
          expect(
            (m[12] + m[0] * art.canvas.width) / 3,
            lessThanOrEqualTo(viewport.width - 7.99),
          );
          expect(
            (m[13] + m[5] * art.canvas.height) / 3,
            lessThanOrEqualTo(viewport.height - 79.99),
          );
        },
      );
      final snap = full.endRecording();
      for (final e in overviewSeats.entries) {
        expect(windows[e.key]!.contains(e.value.paper.center), isTrue);
        expect(windows[e.key]!.contains(e.value.paper.topLeft), isFalse);
        expect(
          e.value.frame.bottom,
          lessThanOrEqualTo(viewport.height - 79.99),
        );
      }
      if (viewport == size) {
        await tester.runAsync(() async {
          final image = await snap.toImage(1290, 2517);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'build/qa/live-overview.png',
          ).writeAsBytes(png!.buffer.asUint8List());
          image.dispose();
        });
      }
      snap.dispose();
    }
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(surface().overview, 0);
    for (var i = 0; i < 20; i++) {
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(surface().overview, 1);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(surface().overview, 0);
      expect(surface().asset, same(art));
      expect(surface().titles['section-b'], '终篇2');
      expect(surface().progress.values, everyElement(1.0));
    }
    await swipe(right, up);
    await tester.tapAt(frames['section-a']!.paper.center);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).initialTitle,
      '终篇2',
    );
    await tester.tap(find.byIcon(CupertinoIcons.back));
    await tester.pumpAndSettle();
    await swipe(right, up);
    await swipe(right, down);
    expect(surface().titles['section-b'], '终篇2');
    await swipe(right, down);
    expect(surface().activePlaques, {'chapter-b', 'section-a'});
    for (var i = 29; i >= 1; i--) {
      await swipe(left, down);
      final slot = i == 1 ? 'chapter-a' : 'chapter-b';
      expect(surface().titles[slot], i == 1 ? '终章' : '第$i章');
      expect(surface().titles.containsKey('chapter-a'), i <= 10);
      expect(surface().chapterPort, tree.port(i == 1 ? 1 : i - 1));
      expect(surface().progress.values, everyElement(1.0));
    }
    for (var i = 2; i <= 30; i++) {
      await swipe(left, up);
      expect(surface().titles['chapter-b'], '第$i章');
    }
    expect(surface().activePlaques, {'chapter-b', 'section-a'});
    await swipe(left, up);
    expect(surface().titles['chapter-b'], '第30章');
    // 快速反向时从屏上当帧续接，不能把挂点当成镜头一起移动。
    await tester.dragFrom(left, down);
    await tester.pump();
    expect(surface().chapterPort, tree.port(28));
    expect(surface().cameraPort, tree.port(29));
    await tester.pump(const Duration(milliseconds: 140));
    final middle = surface().cameraPort!;
    expect((middle - tree.port(28)).distance, greaterThan(1));
    expect((middle - tree.port(29)).distance, greaterThan(1));
    final recorder = PictureRecorder();
    final movingPaths = <String, Path>{};
    final moving = art.drawReading(
      Canvas(recorder),
      size,
      chapterPort: surface().chapterPort,
      cameraPort: middle,
      onlyAssigned: true,
      titles: surface().titles,
      paperPaths: movingPaths,
      drawBranches: (_, ports, _) {
        expect((ports['chapter-b']! - tree.port(28)).distance, lessThan(.001));
      },
    );
    recorder.endRecording().dispose();
    final center = moving['chapter-b']!.paper.center;
    expect(movingPaths['chapter-b']!.contains(center), isTrue);
    expect(
      (center - seats['chapter-b']!.paper.center).distance,
      greaterThan(1),
    );
    await tester.dragFrom(left, up);
    await tester.pump();
    expect((surface().cameraPort! - middle).distance, lessThan(.001));
    expect(surface().chapterPort, tree.port(29));
    await tester.pumpAndSettle();
    expect(surface().cameraPort, tree.port(29));
    await tester.dragFrom(left, down);
    await tester.pumpAndSettle();
    await tester.dragFrom(left, up);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    final movingRecorder = PictureRecorder();
    final during = art.drawReading(
      Canvas(movingRecorder),
      size,
      chapterPort: surface().chapterPort,
      cameraPort: surface().cameraPort,
      onlyAssigned: true,
      titles: surface().titles,
    );
    movingRecorder.endRecording().dispose();
    final tapPoint = during['section-b']!.paper.center;
    expect(frames['section-b']!.paper.contains(tapPoint), isFalse);
    await tester.tapAt(tapPoint);
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).initialTitle,
      '终篇2',
    );
    await tester.tap(find.byIcon(CupertinoIcons.back));
    await tester.pumpAndSettle();
    final pending = await tester.startGesture(left);
    await pending.moveBy(down);
    await tester.pump();
    await repo.deleteChapter(latest.id);
    await tester.pumpAndSettle();
    expect(surface().titles['chapter-b'], '第29章');
    await pending.up();
    await tester.pumpAndSettle();
    expect(surface().titles['chapter-b'], '第29章');
    // 保持同一 SQLite 订阅批量追加，验证规模增长不会让每个后台章节占用一个帧回调。
    Future<void> append(int first, int last) async {
      await db.batch((batch) {
        batch.insertAll(db.chapters, [
          for (var i = first; i <= last; i++)
            ChaptersCompanion.insert(
              novelId: novel.id,
              title: '第$i章',
              sortOrder: i + 1,
            ),
        ]);
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(surface().titles['chapter-b'], '第$last章');
    }

    await append(30, 100);
    await tester.pumpAndSettle();
    expect(surface().chapterPort, tree.port(99));
    final original = List.generate(100, tree.port);
    await append(101, 1000);
    final callbacks = tester.binding.transientCallbackCount;
    expect(callbacks, lessThan(10), reason: '同一批新增 900 章只需共用一条出生时间轴');
    await tester.pump(const Duration(milliseconds: 350));
    expect(surface().progress['chapter-b'], closeTo(.25, .025));
    await tester.pumpAndSettle();
    expect(surface().chapterPort, tree.port(999));
    expect(List.generate(100, tree.port), original);
    await swipe(left, down);
    expect(surface().titles['chapter-b'], '第999章');
    expect(surface().chapterPort, tree.port(998));
    expect(surface().progress['chapter-b'], 1);
    await swipe(left, up);
    expect(surface().chapterPort, tree.port(999));
    expect(surface().progress['chapter-b'], 1);
    final snapshot = tester
        .widget<FidelityOutlineReading>(find.byType(FidelityOutlineReading))
        .outline;
    expect(snapshot, hasLength(1000));
    Set<String> ids() => tester
        .widget<FidelityReadingProbe>(find.byType(FidelityReadingProbe))
        .allIds;
    final stableIds = ids();
    final checked = <int>[];
    final visibility = <List<int>>[];
    final branchCalls = <int, int>{};
    Future<void> verifyWindow(int number) async {
      final current = surface();
      final rec = PictureRecorder();
      final canvas = Canvas(rec)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      final paths = <String, Path>{};
      final seats = art.drawReading(
        canvas,
        size,
        chapterPort: current.chapterPort,
        cameraPort: current.cameraPort,
        onlyAssigned: true,
        titles: current.titles,
        paperPaths: paths,
        activePlaques: current.activePlaques,
        drawBranches: current.drawBranches,
      );
      final pic = rec.endRecording();
      await tester.runAsync(() async {
        // 以同帧端口独立绘制接枝，对照先画枝后画树的独立合成顺序。
        final baseRec = PictureRecorder(), maskRec = PictureRecorder();
        final branchCanvas = Canvas(maskRec);
        late Map<String, Offset> joints;
        Path? rear;
        final polygon = Path()
          ..addPolygon([
            for (final xy
                in layout['matureReferenceVisibleLayers']['visibleSource']['rear-crown'])
              Offset(xy[0].toDouble(), xy[1].toDouble()),
          ], true);
        art.drawReading(
          Canvas(baseRec),
          size,
          chapterPort: current.chapterPort,
          cameraPort: current.cameraPort,
          onlyAssigned: true,
          titles: current.titles,
          activePlaques: current.activePlaques,
          drawBranches: (target, ports, matrix) {
            branchCalls[number] = (branchCalls[number] ?? 0) + 1;
            if (rear != null) return;
            rear = polygon.transform(matrix);
            joints = ports;
            branchCanvas.transform(matrix);
            current.drawBranches!(branchCanvas, ports, matrix);
          },
        );
        Future<ByteData> pixels(ui.Picture picture) async {
          final image = await picture.toImage(430, 839);
          final bytes = await image.toByteData();
          image.dispose();
          picture.dispose();
          return bytes!;
        }

        final basePic = baseRec.endRecording();
        final fullRec = PictureRecorder();
        art.drawReading(
          Canvas(fullRec),
          size,
          chapterPort: current.chapterPort,
          cameraPort: current.cameraPort,
          onlyAssigned: true,
          titles: current.titles,
          activePlaques: current.activePlaques,
          drawBranches: current.drawBranches,
        );
        final expectedRec = PictureRecorder();
        art.drawReading(
          Canvas(expectedRec),
          size,
          chapterPort: current.chapterPort,
          cameraPort: current.cameraPort,
          onlyAssigned: true,
          titles: current.titles,
          activePlaques: current.activePlaques,
          drawBehindTree: (canvas) =>
              current.drawBranches!(canvas, joints, canvas.getTransform()),
        );
        final expected = await pixels(expectedRec.endRecording());
        final base = await pixels(basePic);
        final mask = await pixels(maskRec.endRecording());
        final actual = await pixels(fullRec.endRecording());
        var hidden = 0, visible = 0, overdraw = 0, escaped = 0, exposed = 0;
        for (var i = 0; i < base.lengthInBytes; i += 4) {
          final alpha = mask.getUint8(i + 3);
          final opaque = base.getUint8(i + 3) == 255;
          if (opaque && alpha >= 128) hidden++;
          if (expected.getUint32(i) != actual.getUint32(i)) {
            final p = Offset((i ~/ 4) % 430 + .5, i ~/ 1720 + .5);
            if (rear!.contains(p)) {
              exposed++;
            } else {
              overdraw++;
            }
          }
          if (base.getUint32(i) == actual.getUint32(i)) continue;
          if (alpha == 0) escaped++;
          if (alpha >= 128 && base.getUint8(i + 3) == 0) visible++;
        }
        visibility.add([number, hidden, visible, overdraw, escaped, exposed]);
      });
      if ([1, 5, 10, 11, 100, 501, 1000].contains(number)) {
        await tester.runAsync(() async {
          final img = await pic.toImage(430, 839);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'build/qa/window-$number.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          img.dispose();
        });
      }
      pic.dispose();
      final slot = number == 1 ? 'chapter-a' : 'chapter-b';
      if (number <= 10) {
        expect(
          seats['chapter-b']!.frame.top - seats['chapter-a']!.frame.bottom,
          closeTo(16, .001),
        );
      }
      if (number == 100 || number == 1000) {
        expect(
          seats[slot]!.frame.top,
          inInclusiveRange(64.0, size.height * .35),
          reason: '冠层近景顶部留白过大',
        );
      }
      final p = seats[slot]!.paper.center;
      expect(paths[slot]!.contains(p), isTrue);
      final before = requests.length;
      await tester.tapAt(p);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(p);
      await tester.pumpAndSettle();
      expect(requests.length, before + 1);
      expect(requests.last, snapshot[number - 1].chapter.id);
      checked.add(number);
    }

    await verifyWindow(1000);
    for (var n = 999; n >= 1; n--) {
      await tester.dragFrom(left, down);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 340));
      await tester.pump();
      final current = surface();
      expect(identical(ids(), stableIds), isTrue, reason: '历史窗口不应重建千章 ID 集合');
      final slot = n == 1 ? 'chapter-a' : 'chapter-b';
      expect(
        current.titles[slot],
        snapshot[n - 1].chapter.title,
        reason: '历史第 $n 章',
      );
      expect(current.activePlaques, contains(slot));
      expect(current.progress.values, everyElement(1.0));
      expect(current.chapterPort, tree.port(n == 1 ? 1 : n - 1));
      expect(current.cameraPort, current.chapterPort);
      if (const [
        999,
        501,
        500,
        352,
        351,
        100,
        96,
        95,
        32,
        31,
        30,
        11,
        10,
        5,
        1,
      ].contains(n)) {
        await verifyWindow(n);
      }
    }
    File(
      'build/qa/branch-visibility.json',
    ).writeAsStringSync(jsonEncode(visibility));
    File('build/qa/branch-calls.json').writeAsStringSync(
      jsonEncode(branchCalls.map((k, v) => MapEntry(k.toString(), v))),
    );
    expect(branchCalls, hasLength(16));
    expect(branchCalls.values, everyElement(1));
    expect(visibility, hasLength(16));
    for (final row in visibility) {
      if ([1, 5, 10, 1000].contains(row.first)) {
        expect(row[1], greaterThan(0), reason: row.toString());
      }
      expect(row[3], 0, reason: row.toString());
      expect(row[4], 0, reason: row.toString());
    }
    expect(visibility.any((row) => row[2] > 0), isTrue);
    expect(visibility.singleWhere((r) => r.first == 501).last, greaterThan(0));
    File('build/qa/scale-window.json').writeAsStringSync(
      jsonEncode({
        'chapters': snapshot.length,
        'callbacks': callbacks,
        'historySteps': 999,
        'doubleTaps': checked,
      }),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
