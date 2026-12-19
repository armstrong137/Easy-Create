import 'dart:convert';
import 'package:flutter/foundation.dart' show listEquals;
import 'dart:io';
import 'dart:typed_data' show Uint32List;
import 'dart:ui' as ui;
import 'fidelity_book_growth.dart';
import 'fidelity_live_outline.dart';
import 'dart:ui' show PictureRecorder;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'package:novel_app/presentation/section/section_page.dart';
import 'fidelity_review_app.dart';
import 'fidelity_reading_probe.dart';

void main() {
  testWidgets('独立包入口实载、改章名、进入小节及全景返回', (tester) async {
    const wide = bool.fromEnvironment('WIDE_CHAPTERS');
    const root = wide
        ? 'build/qa/fidelity-execution-baseline/wide-rest-review/project'
        : 'build/qa/fidelity-execution-baseline/live-review/project';
    const output = wide ? 'build/qa/wide-app' : 'build/qa';
    Directory(output).createSync(recursive: true);
    const filmExport = wide && bool.fromEnvironment('EXPORT_FRAMES');
    if (filmExport) Directory('$output/film').createSync(recursive: true);
    Future<void> saveFrame(
      PictureRecorder rec,
      String series,
      int i,
      int w,
      int h,
    ) async {
      final pic = rec.endRecording();
      final image = await pic.toImage(w, h);
      pic.dispose();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File(
        '$output/film/$series-${i.toString().padLeft(3, '0')}.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    }

    const size = Size(430, 839);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var stemLoads = 0;
    var rootLoads = 0;
    var woodLoads = 0, shadowLoads = 0;
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (data) async {
        final path = utf8.decode(
          data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        if (!path.startsWith('tree_fidelity_candidate/')) return null;
        if (const {
          'mature-open-trunk-v1.png',
          'mature-open-upper-v1.png',
          'mature-left-airy-v1.png',
          'mature-right-sprays-v1.png',
          'mature-right-fringe-v1.png',
        }.contains(path.split('/').last)) {
          woodLoads++;
        }
        if (path.endsWith('/ground-contact.png')) shadowLoads++;
        if (RegExp(r'mature-open-(high|low|core)-v1').hasMatch(path)) {
          stemLoads++;
        }
        if (RegExp(
          r'mature-open-(west|east|neck|front|lefttoe|righttoe)-v1',
        ).hasMatch(path)) {
          rootLoads++;
        }
        return ByteData.sublistView(File('$root/$path').readAsBytesSync());
      },
    );
    await tester.runAsync(() async {
      final bytes = await File(
        'assets/fonts/LXGWWenKaiLite-Medium.ttf',
      ).readAsBytes();
      await (FontLoader(
        'LXGWWenKai',
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    });
    final screen = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(key: screen, child: const FidelityReviewApp()),
    );
    final surface = find.byType(IllustratedReadingSurface);
    for (var i = 0; i < 300 && surface.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.textContaining('复验加载失败'), findsNothing);
    if (wide) {
      expect(woodLoads, 0);
      expect(shadowLoads, 1); // 仅分层合成所需地影。
    }
    IllustratedReadingSurface current() =>
        tester.widget<IllustratedReadingSurface>(surface);
    for (var n = 29; n >= 2; n--) {
      await tester.dragFrom(const Offset(80, 420), const Offset(0, 110));
      await tester.pumpAndSettle();
      if (![10, 5, 2].contains(n)) continue;
      final live = current();
      expect(live.asset.usesWideChapters, wide);
      expect(live.titles.length, 4);
      if (wide && n == 10) {
        Future<void> compareAt(Size size, String prefix) async {
          await tester.binding.setSurfaceSize(size);
          await tester.pumpAndSettle();
          expect(current().titles.length, 4);
          final rects = <Rect>[];
          for (final label in ['高清', '生长书', '新增章', '全景', '新增节']) {
            final control = find.widgetWithText(TextButton, label);
            final style = TextButtonTheme.of(tester.element(control)).style;
            final background = style?.backgroundColor?.resolve({});
            expect(background, isNotNull, reason: label);
            expect(background!.a, greaterThanOrEqualTo(.9), reason: label);
            expect(
              background.computeLuminance(),
              greaterThan(.7),
              reason: label,
            );
            final rect = tester.getRect(control);
            if (label == '全景') expect(rect.bottom, lessThanOrEqualTo(64));
            expect(rect.intersect(Offset.zero & size), rect, reason: label);
            expect(rects.any(rect.overlaps), isFalse, reason: label);
            rects.add(rect);
            expect(
              rect.bottom <= 64 || rect.top >= size.height - 64,
              isTrue,
              reason: label,
            );
          }
          final button = tester.getRect(find.widgetWithText(TextButton, '高清'));
          final width = size.width.toInt() * 3;
          Future<Uint32List> capture(String mode, {String? filename}) async {
            expect(find.text(mode), findsOneWidget);
            expect(current().titles, live.titles);
            expect(current().chapterPort, live.chapterPort);
            expect(current().cameraPort, live.cameraPort);
            expect(current().activePlaques, live.activePlaques);
            return (await tester.runAsync(() async {
              final boundary =
                  screen.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final img = await boundary.toImage(pixelRatio: 3);
              final bytes = await img.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '$output/${prefix}compare-${filename ?? mode}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              final pixels = (await img.toByteData())!.buffer.asUint32List();
              expect(img.width, width);
              expect(img.height, size.height.toInt() * 3);
              img.dispose();
              return pixels;
            }))!;
          }

          Future<Uint32List> switchTo(String from, String to) async {
            await tester.tap(find.text(from));
            for (var i = 0; i < 300 && find.text(to).evaluate().isEmpty; i++) {
              await tester.runAsync(
                () => Future<void>.delayed(const Duration(milliseconds: 10)),
              );
              await tester.pump(const Duration(milliseconds: 16));
            }
            await tester.pumpAndSettle();
            return capture(to, filename: to == '高清' ? '复原' : null);
          }

          Future<void> reverseTurn(String mode, double dy) async {
            if (size != const Size(430, 839) ||
                !const bool.fromEnvironment('EXPORT_TURNS')) {
              return;
            }
            // 从静止排版独立推算跨冠时三个共用纸窗的位置，核对真实画布的点击路径。
            Map<String, Offset> centers() {
              final scene = current();
              final boxes = scene.asset.drawReading(
                null,
                size,
                chapterPort: scene.chapterPort,
                titles: scene.titles,
                onlyAssigned: true,
                drawBranches: scene.drawBranches,
              );
              return {
                for (final id in ['chapter-b', 'section-a', 'section-b'])
                  id: boxes[id]!.paper.center,
              };
            }

            final initial = centers();
            final upper = current().asset.drawReading(
              null,
              size,
              chapterPort: current().chapterPort,
              titles: current().titles,
              onlyAssigned: true,
              drawBranches: current().drawBranches,
            )['chapter-a']!;
            late Map<String, Offset> crown;
            final start = current().treeOrigin!;
            var n = 0;
            Future<void> frame(int ms) async {
              await tester.pump(Duration(milliseconds: ms));
              if (dy < 0 && n == 0) {
                final paint = tester.widget<CustomPaint>(
                  find.descendant(
                    of: surface,
                    matching: find.byType(CustomPaint),
                  ),
                );
                expect(paint.painter!.hitTest(upper.paper.center), isTrue);
              }
              if (dy < 0 && n > 0) {
                if (n == 1) crown = centers();
                final paint = tester.widget<CustomPaint>(
                  find.descendant(
                    of: surface,
                    matching: find.byType(CustomPaint),
                  ),
                );
                final full = mode == 'full';
                final steps = full ? 5 : 3;
                final duration = full ? 64 : 48;
                final t = n <= steps + 1
                    ? Curves.easeInOut.transform((n - 1) * duration / 320)
                    : Curves.easeInOut.transform(steps * duration / 320) *
                          (1 - Curves.easeInOut.transform((n - steps - 2) / 5));
                if (n <= steps + 1 || (full && n == steps + 2)) {
                  expect(
                    paint.painter!.hitTest(upper.paper.center),
                    isFalse,
                    reason: '退场上章不可再点击',
                  );
                }
                if (n > steps + 1 && t < 1) {
                  final paper = Offset.lerp(
                    upper.paper.center,
                    upper.frame.centerRight,
                    t,
                  )!;
                  expect(
                    paint.painter!.hitTest(paper),
                    isTrue,
                    reason: '返程上章第$n帧',
                  );
                  final bottom = Offset.lerp(
                    upper.frame.bottomRight,
                    upper.frame.centerRight,
                    t,
                  )!;
                  expect(
                    bottom.dy,
                    lessThan(
                      Offset.lerp(
                            initial['chapter-b'],
                            crown['chapter-b'],
                            t,
                          )!.dy -
                          upper.frame.height / 2,
                    ),
                  );
                }
                for (final id in initial.keys) {
                  final point = Offset.lerp(initial[id], crown[id], t)!;
                  expect(
                    paint.painter!.hitTest(point),
                    isTrue,
                    reason: '跨冠第$n帧 $id $point',
                  );
                }
              }
              await tester.runAsync(() async {
                final boundary =
                    screen.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary;
                final img = await boundary.toImage(pixelRatio: 3);
                final bytes = await img.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                await File(
                  '$output/turn-$mode-$n.png',
                ).writeAsBytes(bytes!.buffer.asUint8List());
                img.dispose();
              });
              n++;
            }

            await frame(0);
            await tester.dragFrom(const Offset(80, 420), Offset(0, dy));
            await frame(0);
            expect(current().titles['chapter-b'], dy > 0 ? '第9章' : '第11章');
            expect((current().treeOrigin! - start).distance, lessThan(.01));
            for (var i = 0; i < (mode == 'full' ? 5 : 3); i++) {
              await frame(mode == 'full' ? 64 : 48);
            }
            final mid = current().treeOrigin!;
            expect((mid - start).distance, greaterThan(1));
            await tester.dragFrom(const Offset(80, 420), Offset(0, -dy));
            await frame(0);
            expect((current().treeOrigin! - mid).distance, lessThan(.01));
            for (var i = 0; i < 5; i++) {
              await frame(64);
            }
            await tester.pumpAndSettle();
            expect((current().treeOrigin! - start).distance, lessThan(.01));
            expect(current().titles, live.titles);
          }

          final hd = await capture('高清');
          if (size == const Size(430, 839)) {
            // 第十章金线两头应融进木纹，中段仍能清楚看到亮芯。
            int bright(int x) {
              var count = 0;
              for (var y = 2090; y < 2250; y++) {
                for (var i = x - 6; i <= x + 6; i++) {
                  final rgba = hd[y * width + i];
                  if ((rgba & 255) >= 250 &&
                      ((rgba >> 8) & 255) >= 225 &&
                      ((rgba >> 16) & 255) < 160) {
                    count++;
                  }
                }
              }
              return count;
            }

            expect(bright(410), lessThan(15));
            expect(bright(490), greaterThan(50));
            expect(bright(575), lessThan(15));
          }
          await reverseTurn('wide', 110);
          await reverseTurn('crown', -110);
          await reverseTurn('full', -110);
          final woodBefore = woodLoads, shadowBefore = shadowLoads;
          final master = await switchTo('高清', '母稿');
          expect(shadowLoads, shadowBefore + 1);
          final reference = tester
              .widget<ReadingArtComparison>(find.byType(ReadingArtComparison))
              .master!;
          final layers = await switchTo('母稿', '分层');
          expect(reference.debugDisposed, isTrue);
          expect(woodLoads, woodBefore);
          final created = <ui.Image>[];
          final previous = ui.Image.onCreate;
          ui.Image.onCreate = (image) {
            previous?.call(image);
            created.add(image);
          };
          final Uint32List trunk;
          try {
            trunk = await switchTo('分层', '木干');
          } finally {
            ui.Image.onCreate = previous;
          }
          final wood = created.where((image) => !image.debugDisposed).toList();
          expect(wood, hasLength(5));
          expect(woodLoads, woodBefore + 5);
          if (size == const Size(430, 839)) {
            await tester.tap(find.text('全景'));
            await tester.pumpAndSettle();
            expect(current().overview, 1);
            await capture('木干', filename: '木干全景');
            await tester.tap(find.text('返回章节'));
            await tester.pumpAndSettle();
            expect(current().overview, 0);
            final section = current().asset.drawReading(
              null,
              size,
              chapterPort: current().chapterPort,
              drawBranches: (_, _, _) {},
            )['section-b']!;
            await tester.tapAt(section.paper.center);
            await tester.pump(const Duration(milliseconds: 350));
            await tester.pumpAndSettle();
            expect(find.textContaining('第10章 · 第3节'), findsWidgets);
            Navigator.of(tester.element(find.byType(SectionPage))).pop();
            await tester.pumpAndSettle();
            expect(find.text('木干'), findsOneWidget);
          }
          final previousLoads = stemLoads;
          final previousRoots = rootLoads;
          final stem = await switchTo('木干', '精纹');
          expect(rootLoads, previousRoots);
          expect(stemLoads - previousLoads, 3);
          var changed = 0;
          for (var i = width * 64 * 3; i < stem.length - width * 64 * 3; i++) {
            if (stem[i] != trunk[i]) changed++;
          }
          expect(changed, greaterThan(0));
          Uint32List? stemFull;
          if (size == const Size(430, 839)) {
            await tester.tap(find.text('全景'));
            await tester.pumpAndSettle();
            expect(current().overview, 1);
            stemFull = await capture('精纹', filename: '精纹全景');
            await tester.tap(find.text('返回章节'));
            await tester.pumpAndSettle();
            expect(current().overview, 0);
          }
          final roots = await switchTo('精纹', '根盘');
          expect(rootLoads - previousRoots, 6);
          expect(stemLoads - previousLoads, 3);
          var rootChanges = 0;
          for (var i = width * 192; i < roots.length - width * 192; i++) {
            if (roots[i] != stem[i]) rootChanges++;
          }
          expect(rootChanges, greaterThan(1000));
          if (size == const Size(430, 839)) {
            await tester.tap(find.text('全景'));
            await tester.pumpAndSettle();
            expect(current().overview, 1);
            final full = await capture('根盘', filename: '根盘全景');
            for (var i = width * 192; i < full.length; i++) {
              if (full[i] != stemFull![i]) fail('根盘全景未恢复 $i');
            }
            await tester.tap(find.text('返回章节'));
            await tester.pumpAndSettle();
            expect(current().overview, 0);
          }
          final slim = await switchTo('根盘', '窄框');
          await reverseTurn('slim', 110);
          final liveSlim = current();
          expect(
            liveSlim.treeOrigin,
            liveSlim.asset.readingOrigin(
              size,
              liveSlim.chapterPort!,
              liveSlim.titles.keys,
              supportStudy: true,
            ),
          );
          if (size == const Size(430, 839)) {
            await tester.tap(find.text('全景'));
            await tester.pumpAndSettle();
            expect(current().overview, 1);
            await capture('窄框', filename: '窄框全景');
            await tester.tap(find.text('返回章节'));
            await tester.pumpAndSettle();
            final boxes = liveSlim.asset.drawReading(
              null,
              size,
              chapterPort: liveSlim.chapterPort,
              drawBranches: (_, _, _) {},
              supportStudy: true,
            );
            await tester.tapAt(boxes['section-a']!.paper.center);
            await tester.pump(const Duration(milliseconds: 350));
            await tester.pumpAndSettle();
            expect(find.textContaining('第10章 · 第2节'), findsWidgets);
            Navigator.of(tester.element(find.byType(SectionPage))).pop();
            await tester.pumpAndSettle();
            // 固定框侧接点，只比较木轴一端的实绘覆盖，排除选中光色变化。
            Future<List<int>> branchMask() async {
              final probe = tester.widget<FidelityReadingProbe>(
                find.byType(FidelityReadingProbe),
              );
              final rec = PictureRecorder();
              probe.drawBranches!(
                Canvas(rec),
                const {
                  'chapter-a': Offset(960, 780),
                  'chapter-b': Offset(800, 900),
                },
                const {'chapter-b': 0},
                1,
              );
              final pic = rec.endRecording();
              final mask = await tester.runAsync(() async {
                final image = await pic.toImage(1088, 1446);
                final bytes = (await image.toByteData())!.buffer.asUint8List();
                image.dispose();
                return [
                  for (int i = 3; i < bytes.length; i += 4)
                    if (bytes[i] > 127) i,
                ];
              });
              pic.dispose();
              expect(mask, isNotEmpty);
              return mask!;
            }

            final beforeTurn = await branchMask();
            await tester.dragFrom(const Offset(80, 420), const Offset(0, 110));
            await tester.pump();
            expect(listEquals(await branchMask(), beforeTurn), isTrue);
            await tester.pumpAndSettle();
            expect(current().titles['chapter-b'], '第9章');
            await tester.dragFrom(const Offset(80, 420), const Offset(0, -110));
            await tester.pumpAndSettle();
            expect(current().titles['chapter-b'], '第10章');
            expect(current().titles['section-b'], '第2节');
            expect(current().activePlaques, contains('section-b'));
            await tester.dragFrom(
              const Offset(335, 420),
              const Offset(0, -110),
            );
            await tester.pumpAndSettle();
            expect(current().titles, live.titles);
          }
          final restored = await switchTo('窄框', '高清');
          expect(wood.every((image) => image.debugDisposed), isTrue);
          var changedSlim = 0;
          var changedTrunk = 0;
          var changes = 0;
          for (var i = 0; i < hd.length; i++) {
            if (hd[i] != restored[i]) fail('高清切换后未复原 $i');
            if (button.contains(
              Offset((i % width + .5) / 3, (i ~/ width + .5) / 3),
            )) {
              continue;
            }
            if (slim[i] != trunk[i]) changedSlim++;
            if (trunk[i] != hd[i]) changedTrunk++;
            if (master[i] != layers[i]) fail('母稿与分层像素不同 $i');
            if (hd[i] != master[i]) changes++;
          }
          expect(changes, greaterThan(1000));
          expect(changedTrunk, greaterThan(10000));
          expect(changedSlim, greaterThan(10000));
        }

        await compareAt(const Size(360, 800), '360-');
        await compareAt(const Size(900, 1280), '900-');
        await compareAt(size, '');
      }
      for (final zoom in [0.0, 1.0]) {
        final paths = <String, Path>{};
        final rec = PictureRecorder();
        final canvas = Canvas(rec)
          ..scale(3)
          ..drawColor(const Color(0xfff5ead0), BlendMode.src);
        final seats = live.asset.drawReading(
          canvas,
          size,
          chapterPort: live.chapterPort,
          cameraPort: live.cameraPort,
          overview: zoom,
          titles: live.titles,
          onlyAssigned: true,
          activePlaques: live.activePlaques,
          drawBranches: live.drawBranches,
          paperPaths: paths,
        );
        final pic = rec.endRecording();
        await tester.runAsync(() async {
          final image = await pic.toImage(1290, 2517);
          await File('$output/four-$n-${zoom.toInt()}.png').writeAsBytes(
            (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List(),
          );
          image.dispose();
        });
        pic.dispose();
        final isolated = PictureRecorder();
        final contacts = <String, Offset>{};
        live.asset.drawReading(
          Canvas(isolated)..scale(3),
          size,
          chapterPort: live.chapterPort,
          cameraPort: live.cameraPort,
          overview: zoom,
          titles: live.titles,
          onlyAssigned: true,
          drawCurrentTree: (age: 1.0, ports: const {}, draw: (_) {}),
          drawBranches: (_, ports, m) {
            for (final e in ports.entries) {
              contacts[e.key] = Offset(
                m[12] + m[0] * e.value.dx,
                m[13] + m[5] * e.value.dy,
              );
            }
          },
        );
        final frames = isolated.endRecording();
        await tester.runAsync(() async {
          final image = await frames.toImage(1290, 2517);
          final data = (await image.toByteData())!;
          image.dispose();
          expect(contacts.length, 4);
          for (final e in contacts.entries) {
            final p = e.value;
            final alpha = data.getUint8(
              (p.dy.floor() * 1290 + p.dx.floor()) * 4 + 3,
            );
            if (wide || e.key != 'chapter-b') {
              expect(
                alpha,
                greaterThanOrEqualTo(200),
                reason: [n, zoom, e.key].toString(),
              );
            }
          }
        });
        frames.dispose();
        for (final e in seats.entries) {
          expect(paths[e.key]!.contains(e.value.paper.center), isTrue);
          for (final other in seats.entries) {
            if (other.key != e.key) {
              expect(other.value.frame.overlaps(e.value.paper), isFalse);
            }
          }
        }
      }
    }
    for (var n = 2; n < 30; n++) {
      await tester.dragFrom(const Offset(80, 420), const Offset(0, -110));
      await tester.pumpAndSettle();
    }
    final scene = current();
    // 使用复验包的一体式枝牌，单独实绘各席位，避免母树或另一块牌掩盖空帧。
    await tester.runAsync(() async {
      final strip = PictureRecorder();
      final grid = Canvas(strip)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      const slots = ['chapter-a', 'chapter-b', 'section-a', 'section-b'];
      const stages = [0.0, .25, .65, .8, 1.0];
      for (final slot in slots) {
        var previous = -1;
        for (final g in stages) {
          final rec = PictureRecorder();
          final paths = <String, Path>{};
          final seats = scene.asset.drawReading(
            Canvas(rec),
            size,
            titles: {slot: '夜航'},
            onlyAssigned: true,
            paperPaths: paths,
            growthProgress: {slot: g},
            drawCurrentTree: (age: 1.0, ports: const {}, draw: (_) {}),
          );
          final pic = rec.endRecording();
          final img = await pic.toImage(430, 839);
          pic.dispose();
          final bytes = (await img.toByteData())!;
          var area = 0;
          for (var i = 3; i < bytes.lengthInBytes; i += 4) {
            if (bytes.getUint8(i) >= 128) area++;
          }
          if (g == 0) expect(area, 0);
          expect(area, greaterThan(previous), reason: '$slot 进度 $g 可见像素');
          previous = area;
          expect(paths.containsKey(slot), g > .65);
          final center = seats[slot]!.frame.center;
          grid.drawImageRect(
            img,
            Rect.fromCenter(center: center, width: 200, height: 260),
            Rect.fromLTWH(
              stages.indexOf(g) * 200.0,
              slots.indexOf(slot) * 260.0,
              200,
              260,
            ),
            Paint(),
          );
          img.dispose();
        }
      }
      final pic = strip.endRecording();
      final img = await pic.toImage(1000, 1040);
      pic.dispose();
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!;
      await File(
        '$output/live-plaque-birth.png',
      ).writeAsBytes(png.buffer.asUint8List());
      img.dispose();
    });

    expect(scene.titles, {
      'chapter-b': '第30章',
      'section-a': '第2节',
      'section-b': '第3节',
    });
    final rec = PictureRecorder();
    final seats = scene.asset.drawReading(
      Canvas(rec),
      size,
      chapterPort: scene.chapterPort,
      titles: scene.titles,
      onlyAssigned: true,
    );
    rec.endRecording().dispose();
    final p = seats['chapter-b']!.paper.center;
    await tester.tapAt(p);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(p);
    await tester.pumpAndSettle();
    expect(find.text('重命名这一章'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '夜航');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '夜航');
    await tester.tapAt(seats['section-b']!.paper.center);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SectionPage>(find.byType(SectionPage)).initialTitle,
      '第3节',
    );
    expect(find.textContaining('第30章 · 第3节'), findsWidgets);
    Navigator.of(tester.element(find.byType(SectionPage))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('全景'));
    if (filmExport) {
      var previous = 0.0;
      for (var i = 0; i <= 10; i++) {
        await tester.pump(Duration(milliseconds: i == 0 ? 0 : 32));
        final live = current();
        expect(live.overview, inInclusiveRange(previous, 1.0));
        previous = live.overview;
        // 同帧保留完整界面，检查实际镜头、纸窗与操作区，另存纯树层对照。
        await tester.runAsync(() async {
          final boundary =
              screen.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final name = i.toString().padLeft(3, '0');
          await File(
            '$output/film/screen-$name.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
        });
        final rec = PictureRecorder();
        live.asset.drawReading(
          Canvas(rec)
            ..scale(2)
            ..drawColor(const Color(0xfff5ead0), BlendMode.src),
          size,
          chapterPort: live.chapterPort,
          cameraPort: live.cameraPort,
          overview: live.overview,
          titles: live.titles,
          onlyAssigned: true,
          activePlaques: live.activePlaques,
          drawBranches: live.drawBranches,
        );
        await tester.runAsync(() => saveFrame(rec, 'zoom', i, 860, 1678));
      }
    }
    await tester.pumpAndSettle();
    expect(current().overview, 1);
    if (wide) {
      final back = find.byKey(const Key('魔树全景切换'));
      expect(tester.getRect(back).bottom, lessThanOrEqualTo(64));
      await tester.tap(back);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(current().overview, closeTo(.5, .01));
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(current().overview, 1);
    }
    await tester.tap(find.text('返回章节'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '夜航');
    // 成熟树不改变章数，实际新增一节并沿同一条时间轴复验。
    final chapterPort = current().chapterPort;
    await tester.tap(find.text('新增节'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final states = <int>{};
    final sequence = PictureRecorder();
    final timeline = Canvas(sequence)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    var elapsed = 0;
    for (final ms in [0, 350, 910, 1120, 1400]) {
      if (ms != 0) await tester.pump(Duration(milliseconds: ms - elapsed));
      elapsed = ms;
      final frame = current();
      expect(frame.chapterPort, chapterPort);
      expect(frame.progress['chapter-b'], 1);
      expect(frame.titles['section-a'], '第3节');
      final recorder = PictureRecorder();
      final paths = <String, Path>{};
      final slots = frame.asset.drawReading(
        Canvas(recorder),
        size,
        chapterPort: frame.chapterPort,
        cameraPort: frame.cameraPort,
        drawBranches: frame.drawBranches,
        activePlaques: frame.activePlaques,
        titles: frame.titles,
        onlyAssigned: true,
        growthProgress: frame.progress,
        paperPaths: paths,
      );
      final picture = recorder.endRecording();
      timeline.save();
      timeline.translate(states.length * 430.0, 0);
      timeline.clipRect(Offset.zero & size);
      timeline.drawPicture(picture);
      timeline.restore();
      final hash = await tester.runAsync(() async {
        final image = await picture.toImage(430, 839);
        final bytes = (await image.toByteData())!;
        image.dispose();
        return Object.hashAll(bytes.buffer.asUint8List());
      });
      picture.dispose();
      states.add(hash!);
      final paper = slots['section-b']!.paper;
      expect(paths.containsKey('section-b'), ms > 910, reason: '$ms 毫秒纸窗');
      if (ms > 910) {
        expect(
          paths['section-b']!.contains(
            paper.bottomCenter - const Offset(0, 20),
          ),
          isTrue,
        );
        expect(
          paths['section-b']!.contains(paper.topCenter + const Offset(0, 20)),
          ms == 1400,
        );
      }
    }
    expect(states, hasLength(5));
    final sequencePic = sequence.endRecording();
    await tester.runAsync(() async {
      final film = await sequencePic.toImage(2150, 839);
      final png = (await film.toByteData(format: ui.ImageByteFormat.png))!;
      await File(
        '$output/chapter30-section-birth.png',
      ).writeAsBytes(png.buffer.asUint8List());
      film.dispose();
    });
    sequencePic.dispose();
    await tester.pumpAndSettle();
    await tester.tap(find.text('新增章'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(current().titles, {'chapter-b': '第31章'});
    final start = current().chapterPort!;
    await tester.pump(const Duration(milliseconds: 350));
    final middle = current().chapterPort!;
    expect((middle - start).distance, greaterThan(1));
    expect(current().progress['chapter-b'], closeTo(.25, .03));
    await tester.pumpAndSettle();
    final end = current().chapterPort!;
    expect((end - middle).distance, greaterThan(1));
    expect(current().progress['chapter-b'], 1);
    await tester.tap(find.text('新增节'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(current().titles['section-b'], '第一节');
    expect(current().chapterPort, end);
    expect(current().progress['section-b'], 0);
    await tester.pumpAndSettle();
    expect(current().progress['section-b'], 1);
    await tester.dragFrom(const Offset(80, 420), const Offset(0, 110));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '夜航');
    await tester.dragFrom(const Offset(80, 420), const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(current().chapterPort, end);
    expect(current().progress.values, everyElement(1.0));
    if (wide) {
      // 切回上一章，镜头尚未停稳就反向，检查实际组件接续当帧位置。
      final initial = current().treeOrigin!;
      await tester.dragFrom(const Offset(80, 420), const Offset(0, 110));
      await tester.pump();
      expect(current().titles['chapter-b'], '夜航');
      expect((current().treeOrigin! - initial).distance, lessThan(.01));
      await tester.pump(const Duration(milliseconds: 144));
      final interrupted = current().treeOrigin!;
      expect((interrupted - initial).distance, greaterThan(1));
      await tester.dragFrom(const Offset(80, 420), const Offset(0, -110));
      await tester.pump();
      expect((current().treeOrigin! - interrupted).distance, lessThan(.01));
      await tester.pumpAndSettle();
      expect(current().chapterPort, end);
      expect((current().treeOrigin! - initial).distance, lessThan(.01));
    }
    await tester.tap(find.text('生长书'));
    for (var n = 0; n < 300 && find.text('树龄 0%').evaluate().isEmpty; n++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(surface, findsNothing);
    expect(find.text('树龄 0%'), findsOneWidget);
    final film = PictureRecorder();
    final grid = Canvas(film)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    void capture(int i) {
      final paint = tester.widget<CustomPaint>(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is BookGrowthPainter,
        ),
      );
      final painter = paint.painter as BookGrowthPainter;
      expect(painter.age, closeTo(i / 10, .001));
      grid.save();
      grid.translate((i % 4) * 258.0, (i ~/ 4) * 348.0);
      grid.clipRect(Offset.zero & const Size(258, 348));
      painter.paint(grid, const Size(258, 348));
      grid.restore();
    }

    capture(0);
    final pages =
        (tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (w) =>
                            w is CustomPaint && w.painter is BookGrowthPainter,
                      ),
                    )
                    .painter
                as BookGrowthPainter)
            .assets;
    await tester.runAsync(() async {
      final rows = <List<Object>>[];
      if (wide) {
        if (filmExport) {
          for (var i = 0; i <= 150; i++) {
            final rec = PictureRecorder();
            BookGrowthPainter(pages, i / 150).paint(
              Canvas(rec)..drawColor(const Color(0xfff5ead0), BlendMode.src),
              const Size(1088, 1446),
            );
            await saveFrame(rec, 'age', i, 1088, 1446);
          }
        }
        expect(pages.crown, isNotNull);
        final transitions = <List<int>>[];
        for (final tick in [
          210,
          213,
          216,
          222,
          228,
          234,
          240,
          241,
          242,
          243,
          246,
          252,
          258,
          264,
          270,
          273,
          300,
        ]) {
          final age = tick / 300;
          Future<ByteData> draw(int mode) async {
            final rec = PictureRecorder();
            final canvas = Canvas(rec);
            if (mode == 0) {
              BookGrowthPainter(
                pages,
                age,
              ).paint(canvas, const Size(1088, 1446));
            } else if (mode == 1) {
              pages.reading(age).draw(canvas);
            } else {
              pages.drawGround(canvas, age);
              pages.tree.draw(
                canvas,
                age,
                pages.seed,
                pages.middle,
                pages.branch,
                pages.master,
              );
            }
            final pic = rec.endRecording();
            final frame = await pic.toImage(1088, 1446);
            pic.dispose();
            final data = (await frame.toByteData())!;
            frame.dispose();
            return data;
          }

          final growth = await draw(0),
              reading = await draw(1),
              old = await draw(2);
          var drift = 0, changed = 0;
          for (var i = 0; i < growth.lengthInBytes; i += 4) {
            if (growth.getUint32(i) != reading.getUint32(i)) drift++;
            if (growth.getUint32(i) != old.getUint32(i)) changed++;
          }
          transitions.add([tick, drift, changed]);
          expect(drift, 0, reason: '第 $tick 帧生长和阅读不一致');
          if (tick == 222) expect(changed, greaterThan(0));
          if (tick >= 273) expect(changed, 0);
        }
        File(
          '$output/body-switch.json',
        ).writeAsStringSync(jsonEncode(transitions));
        final roots = <List<int>>[];
        for (var i = 0; i <= 20; i++) {
          final rec = PictureRecorder();
          pages.reading(i / 20).draw(Canvas(rec)..translate(0, -1250));
          final picture = rec.endRecording();
          final image = await picture.toImage(1088, 140);
          picture.dispose();
          final pixels = (await image.toByteData())!;
          image.dispose();
          var left = 1088, right = 0, bottom = 0, contact = 0;
          for (var y = 1250; y < 1390; y++) {
            for (var x = 0; x < 1088; x++) {
              final alpha = pixels.getUint8(((y - 1250) * 1088 + x) * 4 + 3);
              if (alpha >= 128) {
                if (x < left) left = x;
                if (x > right) right = x;
                bottom = y;
              }
              if (y == 1330 && alpha >= 5 && alpha < 128) contact++;
            }
          }
          roots.add([i, left, right, bottom, contact]);
        }
        File('$output/roots.json').writeAsStringSync(jsonEncode(roots));
        expect(roots.every((r) => r.last > 0), isTrue, reason: '根下缺少接地阴影');
        for (final row in roots) {
          expect(row[3], inInclusiveRange(1322, 1325), reason: row.toString());
        }
        final twigs = tester
            .widget<FidelityLiveOutline>(find.byType(FidelityLiveOutline))
            .twigs!;
        final report = <List<num>>[];
        for (final view in const [
          Size(360, 744),
          Size(430, 839),
          Size(900, 1280),
          Size(756, 369),
        ]) {
          Offset? last;
          Rect? initialFrame, initialPaper;
          ByteData? before;
          for (var tick = -1; tick <= 50; tick++) {
            final g = tick < 0 ? 0.0 : tick / 50;
            final pose = pages.reading(.2 + .1 * g);
            final pair = scene.asset.hasFourReadingSeats(
              view,
              currentTree: pose,
            );
            final upper = tick >= 0 && pair;
            final id = upper ? 'chapter-a' : 'chapter-b';
            final paths = <String, Path>{};
            final rec = PictureRecorder();
            double ground = 0;
            final boxes = scene.asset.drawReading(
              Canvas(rec)..drawColor(const Color(0xfff5ead0), BlendMode.src),
              view,
              drawCurrentTree: pose,
              drawBranches: (canvas, ports, _) => twigs.drawSupports(
                canvas,
                ports,
                progress: {if (upper) 'chapter-b': (g / .65).clamp(0.0, 1.0)},
                lowerRoot: twigs.tree.port(upper ? 1 : 0),
                upperRoot: upper ? twigs.tree.port(0) : null,
                attachment: 0,
                growingRoots: pose.ports,
              ),
              onlyAssigned: true,
              firstPair: upper,
              titles: {
                if (upper) 'chapter-a': '第一章',
                'chapter-b': upper ? '第二章' : '第一章',
              },
              growthProgress: {if (upper) 'chapter-b': g},
              paperPaths: paths,
              drawBehindTree: (c) {
                final m = c.getTransform();
                ground = m[13] + 1347 * m[5];
              },
            );
            final picture = rec.endRecording();
            if (tick == -1 || tick == 0 || tick == 50) {
              final img = await picture.toImage(
                view.width.toInt(),
                view.height.toInt(),
              );
              if (tick == -1) before = await img.toByteData();
              if (tick == 0) {
                final after = (await img.toByteData())!;
                var changed = 0;
                for (var i = 0; i < after.lengthInBytes; i += 4) {
                  if (before!.getUint32(i) != after.getUint32(i)) changed++;
                }
                expect(changed, 0, reason: '$view 换排起点像素');
              }
              final bytes = await img.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '$output/window-${view.width.toInt()}-$tick.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              img.dispose();
            }
            picture.dispose();
            final box = boxes[id]!;
            initialFrame ??= box.frame;
            initialPaper ??= box.paper;
            if (pair) {
              for (final (rect, old) in [
                (box.frame, initialFrame),
                (box.paper, initialPaper),
              ]) {
                expect(
                  rect.height,
                  closeTo(old.height, .001),
                  reason: '$view $tick',
                );
                expect(rect.width, closeTo(old.width, .001));
                if (tick == 0) {
                  expect((rect.center - old.center).distance, lessThan(.001));
                }
              }
            }
            final delta = last == null
                ? 0.0
                : (box.paper.center - last).distance;
            last = box.paper.center;
            report.add([
              view.width,
              tick,
              delta,
              ground,
              box.frame.top,
              box.frame.bottom,
              box.paper.height,
            ]);
            expect(paths[id]!.contains(last), isTrue);
            expect(delta, lessThan(12), reason: '$view $tick');
            expect(
              box.frame.top,
              greaterThanOrEqualTo(63.99),
              reason: '$view $tick',
            );
            expect(
              box.frame.bottom,
              lessThanOrEqualTo(view.height - 63.99),
              reason: '$view $tick',
            );
            expect(
              ground,
              lessThanOrEqualTo(view.height - 15.99),
              reason: '$view $tick',
            );
          }
        }
        File(
          '$output/first-viewports.json',
        ).writeAsStringSync(jsonEncode(report));
      }
      for (var tick = 30; tick < 300; tick++) {
        final tree = pages.reading(tick / 300);
        if (tick >= 60) {
          expect(
            scene.asset.hasFourReadingSeats(size, currentTree: tree),
            isTrue,
            reason: '第 $tick 帧双章丢失',
          );
        }
        final rec = PictureRecorder();
        tree.draw(Canvas(rec)..translate(-360, -500));
        final picture = rec.endRecording();
        final image = await picture.toImage(320, 550);
        picture.dispose();
        final bytes = (await image.toByteData())!;
        image.dispose();
        for (final entry in tree.ports.entries) {
          if (tick <= 30 && entry.key != 'chapter-b') continue;
          if (tick <= 60 && entry.key == 'section-a') continue;
          final p = entry.value;
          int alpha(int x, int y) =>
              bytes.getUint8(((y - 500) * 320 + x - 360) * 4 + 3);
          final x = p.dx.round(), y = p.dy.round();
          var hits = 0;
          for (var u = x - 4; u <= x + 4; u++) {
            for (var v = y - 4; v <= y + 4; v++) {
              if (alpha(u, v) >= 200) hits++;
            }
          }
          final reason = '第 $tick 帧 ${entry.key}';
          expect(alpha(x, y), greaterThanOrEqualTo(200), reason: reason);
          expect(hits, greaterThanOrEqualTo(70), reason: reason);
          rows.add([tick, entry.key, x, y, alpha(x, y), hits]);
        }
      }
      await File('$output/port-track.json').writeAsString(jsonEncode(rows));
    });
    Offset firstCenter(String id) {
      final live = current();
      final rec = PictureRecorder();
      final paths = <String, Path>{};
      final box = live.asset.drawReading(
        Canvas(rec),
        size,
        titles: live.titles,
        onlyAssigned: true,
        drawCurrentTree: live.drawCurrentTree,
        chapterPort: live.chapterPort,
        growthProgress: live.progress,
        firstPair: live.firstPair,
        paperPaths: paths,
      )[id]!;
      rec.endRecording().dispose();
      expect(paths[id]!.contains(box.paper.center), isTrue);
      return box.paper.center;
    }

    for (var i = 1; i <= 10; i++) {
      if (i == 3 || i == 4 || i == 10) {
        await tester.tap(find.text('进入阅读'));
        await tester.pumpAndSettle();
      }
      final previous = wide && i == 3 ? firstCenter('chapter-b') : null;
      await tester.tap(find.text(i.isOdd ? '新增章' : '新增节'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      var last = previous;
      final firstTrack = <List<double>>[];
      Future<void> sampleFirst(int count) async {
        for (var k = 0; k < count; k++) {
          final next = firstCenter('chapter-a');
          expect((next - last!).distance, lessThan(12), reason: '首章换排第 $k 帧');
          firstTrack.add([next.dx, next.dy, (next - last!).distance]);
          last = next;
          await tester.pump(const Duration(milliseconds: 28));
        }
      }

      if (previous != null) {
        await sampleFirst(25);
      } else if (i != 10) {
        await tester.pump(const Duration(milliseconds: 700));
      }
      if (i == 10) {
        final track = <List<double>>[];
        final ground = <double>[];
        final manifest = jsonDecode(
          File(
            '$root/tree_fidelity_candidate/tree_soil.json',
          ).readAsStringSync(),
        );
        final groundY = (manifest['readingGroundY'] as num).toDouble();
        final record = PictureRecorder();
        final strip = Canvas(record)
          ..drawColor(const Color(0xfff5ead0), BlendMode.src);
        for (var step = 0; step <= 48; step++) {
          final live = current();
          strip.save();
          strip.translate((step ~/ 12) * size.width, 0);
          strip.clipRect(step % 12 == 0 ? Offset.zero & size : Rect.zero);
          final boxes = live.asset.drawReading(
            strip,
            size,
            drawBehindTree: (canvas) {
              final matrix = canvas.getTransform();
              ground.add(matrix[13] + groundY * matrix[5]);
            },
            titles: live.titles,
            onlyAssigned: true,
            drawCurrentTree: live.drawCurrentTree,
            chapterPort: live.chapterPort,
            cameraPort: live.cameraPort,
            drawBranches: live.drawBranches,
            growthProgress: live.progress,
          );
          strip.restore();
          final row = [
            live.drawCurrentTree?.age ?? 1.0,
            for (final key in ['chapter-a', 'chapter-b', 'section-b']) ...[
              boxes[key]!.paper.center.dx,
              boxes[key]!.paper.center.dy,
            ],
          ];
          track.add(row);
          await tester.pump(const Duration(milliseconds: 32));
        }
        final result = record.endRecording();
        await tester.runAsync(() async {
          await File('$output/maturity.json').writeAsString(jsonEncode(track));
          final image = await result.toImage(2150, 839);
          await File('$output/maturity.png').writeAsBytes(
            (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List(),
          );
          image.dispose();
        });
        result.dispose();
        expect(ground, hasLength(track.length));
        expect(
          ground.reduce((a, b) => a > b ? a : b),
          lessThanOrEqualTo(size.height - 15.99),
        );
        expect(track.first.first, closeTo(.9, .003));
        expect(track.last.first, 1);
        final assigned = tester
            .widget<FidelityReadingProbe>(find.byType(FidelityReadingProbe))
            .labelIds['section-b'];
        await tester.tapAt(Offset(track.last[5], track.last[6]));
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pumpAndSettle();
        final section = tester.widget<SectionPage>(find.byType(SectionPage));
        expect('section:${section.sectionId}', assigned);
        Navigator.of(tester.element(find.byType(SectionPage))).pop();
        await tester.pumpAndSettle();
        for (var j = 1; j < track.length; j++) {
          for (var k = 1; k < track[j].length; k++) {
            expect(
              (track[j][k] - track[j - 1][k]).abs(),
              lessThan(12),
              reason: '成熟过渡第 $j 帧坐标 $k',
            );
          }
        }
        await tester.tap(find.text('返回生长'));
      } else if (i == 3 || i == 4) {
        final moving = current();
        final slot = i == 3 ? 'chapter-b' : 'section-b';
        // 高清节牌先用前 30% 伸出独立接枝，框体在 65% 时追上出生时间轴。
        final expectedFrame = wide && i == 4 ? (.5 - .3) * .65 / .35 : .5;
        expect(moving.progress[slot], closeTo(expectedFrame, .03));
        if (i == 3) {
          expect(moving.titles['chapter-a'], '第1章');
        }
        final actual = moving.drawCurrentTree!.ports[slot]!;
        final expected = pages.reading((i - .5) / 10).ports[slot]!;
        expect((actual - expected).distance, lessThan(2));
        if (previous != null) {
          await sampleFirst(26);
          File(
            '$output/first-pair.json',
          ).writeAsStringSync(jsonEncode(firstTrack));
        }
        if (i == 4) {
          await tester.pump(const Duration(milliseconds: 550));
          final live = current();
          final record = PictureRecorder();
          final seats = live.asset.drawReading(
            Canvas(record),
            size,
            titles: live.titles,
            onlyAssigned: true,
            drawCurrentTree: live.drawCurrentTree,
            growthProgress: live.progress,
          );
          record.endRecording().dispose();
          final assigned = tester
              .widget<FidelityReadingProbe>(find.byType(FidelityReadingProbe))
              .labelIds[slot];
          await tester.tapAt(seats[slot]!.paper.center);
          await tester.pump(const Duration(milliseconds: 350));
          await tester.pumpAndSettle();
          final page = tester.widget<SectionPage>(find.byType(SectionPage));
          expect('section:${page.sectionId}', assigned);
          Navigator.of(tester.element(find.byType(SectionPage))).pop();
        }
        await tester.pumpAndSettle();
        expect(current().progress[slot], 1);
        await tester.tap(find.text('返回生长'));
      } else {
        expect(find.text('树龄 ${i * 10 - 5}%'), findsOneWidget);
      }
      await tester.pumpAndSettle();
      expect(find.text('树龄 ${i * 10}%'), findsOneWidget);
      capture(i);
      if (i == 1 || i == 2 || i == 3 || i == 4 || i == 7 || i == 8 || i == 9) {
        await tester.tap(find.text('进入阅读'));
        await tester.pumpAndSettle();
        expect(current().titles['chapter-b'], '第${(i + 1) ~/ 2}章');
        expect(current().titles['section-b'], i.isEven ? '第一节' : null);
        final frame = current();
        expect(frame.drawCurrentTree, isNotNull);
        final record = PictureRecorder();
        final canvas = Canvas(record)
          ..drawColor(const Color(0xfff5ead0), BlendMode.src);
        double? groundY;
        final paper = frame.asset.drawReading(
          canvas,
          drawBranches: frame.drawBranches,
          drawBehindTree: (c) {
            final m = c.getTransform();
            groundY = m[13] + 1347 * m[5];
          },
          size,
          titles: frame.titles,
          onlyAssigned: true,
          drawCurrentTree: frame.drawCurrentTree,
        );
        expect(paper.keys, unorderedEquals(frame.titles.keys));
        if (wide && i <= 2) {
          expect(groundY, lessThanOrEqualTo(size.height - 16));
          expect(
            paper['chapter-b']!.frame.top,
            inInclusiveRange(64, size.height / 3),
          );
        }
        final shot = record.endRecording();
        await tester.runAsync(() async {
          final img = await shot.toImage(430, 839);
          if (i == 1) {
            // 同一镜头重绘四倍图作面积采样基准，不能放大已选过纹理的录制结果。
            Future<ByteData> render(
              int scale, {
              double density = 1,
              bool matureSupport = false,
            }) async {
              final tree = frame.drawCurrentTree!;
              final rec = PictureRecorder();
              final ref = Canvas(rec)
                ..scale(scale.toDouble())
                ..drawColor(const Color(0xfff5ead0), BlendMode.src);
              final seats = frame.asset.drawReading(
                ref,
                size,
                titles: frame.titles,
                onlyAssigned: true,
                drawCurrentTree: matureSupport
                    ? (age: .42, draw: tree.draw, ports: tree.ports)
                    : tree,
                devicePixelRatio: density,
              );
              expect(seats, paper);
              final pic = rec.endRecording();
              final large = await pic.toImage(430 * scale, 839 * scale);
              pic.dispose();
              if (scale == 3) {
                final png = await large.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                await File(
                  matureSupport
                      ? '$output/old-reading-dpr3.png'
                      : '$output/young-reading-dpr3.png',
                ).writeAsBytes(png!.buffer.asUint8List());
              }
              final data = (await large.toByteData())!;
              large.dispose();
              return data;
            }

            final young = await render(3);
            final old = await render(3, matureSupport: true);
            final lift = wide
                ? (587.581524 - paper['chapter-b']!.paper.center.dy).round()
                : 0;
            // 托枝下沿应顺木轴下行，旧粗网格在这里反向折回了 6 像素。
            var lowest = 0;
            for (var x = 465; x < 535; x++) {
              var y = wide ? 2280 - 3 * lift : 1610;
              final minY = wide ? 2150 - 3 * lift : 1490;
              while (y > minY && young.getUint8((y * 1290 + x) * 4) > 220) {
                y--;
              }
              expect(y, greaterThan(minY));
              if (y > lowest) lowest = y;
              expect(lowest - y, lessThanOrEqualTo(2));
            }
            // 同一幼苗和镜头，仅切换托枝。比较接头两侧各 15×15 像素的平均亮度。
            double luma(ByteData pixels, int x, int y) {
              var value = 0.0;
              for (var j = y * 3 - 6; j < y * 3 + 9; j++) {
                for (var k = x * 3 - 6; k < x * 3 + 9; k++) {
                  final at = (j * 1290 + k) * 4;
                  value +=
                      .2126 * pixels.getUint8(at) +
                      .7152 * pixels.getUint8(at + 1) +
                      .0722 * pixels.getUint8(at + 2);
                }
              }
              return value / 225;
            }

            double gap(ByteData pixels) => wide
                ? (luma(pixels, 179, 742 - lift) -
                          luma(pixels, 184, 772 - lift))
                      .abs()
                : (luma(pixels, 203, 531) - luma(pixels, 211, 562)).abs();
            expect(gap(young), lessThan(gap(old) * .7));
            if (wide) {
              expect(
                gap(young),
                lessThan(52.24),
                reason: '高清首章接头应至少恢复换框前的明暗衔接',
              );
              expect(
                luma(young, 212, 548),
                greaterThan(230),
                reason: '幼干右侧不应残留方形托枝末端',
              );
            }
            final hi = await render(4);
            final lo = (await img.toByteData())!;
            final full = await render(1, density: 3);
            final native = await render(1, density: 8);
            expect(full.buffer.asUint8List(), native.buffer.asUint8List());
            double error(ByteData data) {
              var total = 0.0;
              for (
                var y = wide ? 530 - lift : 345;
                y < (wide ? 735 - lift : 550);
                y++
              ) {
                for (var x = 65; x < 219; x++) {
                  for (var c = 0; c < 3; c++) {
                    var sum = 0;
                    for (var j = 0; j < 4; j++) {
                      for (var k = 0; k < 4; k++) {
                        sum += hi.getUint8(
                          ((y * 4 + j) * 1720 + x * 4 + k) * 4 + c,
                        );
                      }
                    }
                    total += (data.getUint8((y * 430 + x) * 4 + c) - sum / 16)
                        .abs();
                  }
                }
              }
              return total / (205 * 154 * 3);
            }

            final filtered = error(lo), raw = error(full);
            expect(filtered, lessThan(raw * .65));
            if (wide) {
              expect(
                filtered,
                lessThanOrEqualTo(3.392),
                reason: '首章缩图误差不可超过 V24',
              );
              // 接头左侧木纹带，测相邻像素绿通道差以防高光抹平纹理。
              var detail = 0;
              for (var y = 1575; y < 1615; y++) {
                for (var x = 465; x < 550; x++) {
                  final p = (y * 1290 + x) * 4 + 1;
                  detail += (young.getUint8(p) - young.getUint8(p + 4)).abs();
                }
              }
              expect(detail / (40 * 85), greaterThanOrEqualTo(11.327 * .95));
            }
            await File('$output/reading-sampling.json').writeAsString(
              jsonEncode({
                'raw': raw,
                'filtered': filtered,
                'oldGap': gap(old),
                'youngGap': gap(young),
              }),
            );
          }

          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          await File(
            '$output/early-read-$i.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          img.dispose();
        });
        shot.dispose();
        expect(paper['chapter-b']!.paper.height, greaterThanOrEqualTo(120));
        if (i == 2) {
          final assigned = tester
              .widget<FidelityReadingProbe>(find.byType(FidelityReadingProbe))
              .labelIds['section-b'];
          await tester.tapAt(paper['section-b']!.paper.center);
          await tester.pump(const Duration(milliseconds: 350));
          await tester.pumpAndSettle();
          expect(find.byType(SectionPage), findsOneWidget);
          final page = tester.widget<SectionPage>(find.byType(SectionPage));
          expect('section:${page.sectionId}', assigned);
          expect(page.initialTitle, '第一节');
          Navigator.of(tester.element(find.byType(SectionPage))).pop();
          await tester.pumpAndSettle();
        }
        if (i == 4) {
          await tester.dragFrom(const Offset(80, 420), const Offset(0, 110));
          await tester.pumpAndSettle();
          expect(current().titles['chapter-a'], '第1章');
          expect(current().activePlaques, contains('chapter-a'));
        }
        await tester.tap(find.text('返回生长'));
        await tester.pumpAndSettle();
        capture(i);
      }
    }
    final picture = film.endRecording();
    await tester.runAsync(() async {
      final image = await picture.toImage(1032, 1044);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '$output/book-growth.png',
      ).writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
    picture.dispose();
    await tester.tap(find.text('进入阅读'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '第5章');
    expect(current().titles['section-b'], '第一节');
    await tester.tap(find.text('示例书'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '第31章');
    for (final image in [
      pages.seed,
      pages.middle,
      pages.branch,
      pages.shadow,
      pages.atlas!,
      pages.bare!,
    ]) {
      expect(image.debugDisposed, isTrue);
    }
    expect(pages.master.debugDisposed, isFalse);
    await tester.tap(find.text('生长书'));
    for (var i = 0; i < 300 && find.text('进入阅读').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(find.text('树龄 100%'), findsOneWidget);
    await tester.tap(find.text('进入阅读'));
    await tester.pumpAndSettle();
    expect(current().titles['chapter-b'], '第5章');
    expect(current().titles['section-b'], '第一节');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
