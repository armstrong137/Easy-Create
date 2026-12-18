import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paired = bool.fromEnvironment('PAIRED_SUPPORT');
  const branches = bool.fromEnvironment('TREE_FIDELITY_BRANCH_STUDY');
  const longSupport = !paired && bool.fromEnvironment('LONG_SUPPORT');
  const root = longSupport
      ? 'build/qa/long-support'
      : paired
      ? 'build/qa/fidelity-execution-baseline/paired-review/project'
      : 'build/qa/fidelity-execution-baseline/mobile-component-review-full-uv/project';
  String manifestFor(String age) {
    final folder = longSupport
        ? (age == "candidate" ? "mature" : "middle")
        : "tree_fidelity_$age";
    return "$root/$folder/${branches ? 'tree_branches' : 'tree_art'}.json";
  }

  Future<ByteData> read(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  setUpAll(
    () => (FontLoader(
      'LXGWWenKai',
    )..addFont(read('$root/LXGWWenKaiLite-Medium.ttf'))).load(),
  );
  test('全景长标题保持四个字格，超长部分不再压缩整列字号', () async {
    final asset = await IllustratedArtAsset.load(
      manifestFor('candidate'),
      read: read,
    );
    addTearDown(asset.dispose);
    Future<ByteData> draw(String suffix) async {
      final rec = PictureRecorder();
      asset.draw(
        Canvas(rec),
        titles: {'chapter-a': '第一章$suffix', 'section-b': '第二节$suffix'},
      );
      final pic = rec.endRecording();
      final img = await pic.toImage(1088, 1446);
      pic.dispose();
      final data = (await img.toByteData())!;
      img.dispose();
      return data;
    }

    final expected = await draw('…'),
        long = await draw('树影下的故事' * 20),
        short = await draw('');
    var delta = 0, ellipsis = 0;
    for (var i = 0; i < expected.lengthInBytes; i += 4) {
      if (expected.getUint32(i) != long.getUint32(i)) delta++;
      if (expected.getUint32(i) != short.getUint32(i)) ellipsis++;
    }
    expect(ellipsis, greaterThan(0));
    expect(delta, 0);
  });
  for (final age in ['candidate', if (branches) 'middle']) {
    test('当前章暖光 $age 区分纸窗和木质，保留透明度与邻牌', () async {
      const size = Size(430, 839);
      final asset = await IllustratedArtAsset.load(
        manifestFor(age),
        read: read,
        readingViewport: size,
        readingView: FidelityReadingView.lowerPair,
        loadReadingDetail: true,
      );
      addTearDown(asset.dispose);
      final paths = <String, Path>{};
      final frames = <String, Rect>{};
      final trunkBounds = <String, Rect>{};
      final manifest = jsonDecode(await File(manifestFor(age)).readAsString());
      // 框体外接矩形含透明区，另渲染仅有托枝光的同源清单来隔离母干贡献。
      IllustratedArtAsset? frameOnly;
      if (branches) {
        final copy = jsonDecode(jsonEncode(manifest));
        for (final plaque in copy['plaques']) {
          plaque.remove('trunkVein');
        }
        frameOnly = await IllustratedArtAsset.load(
          manifestFor(age),
          read: (path) async => path == manifestFor(age)
              ? ByteData.sublistView(utf8.encode(jsonEncode(copy)))
              : read(path),
          readingViewport: size,
          loadReadingDetail: true,
        );
        addTearDown(frameOnly.dispose);
      }
      Future<ByteData> render(
        Set<String> active, {
        bool support = false,
        bool frameLightOnly = false,
      }) async {
        final rec = PictureRecorder();
        final seats = (frameLightOnly ? frameOnly! : asset).drawReading(
          Canvas(rec),
          size,
          paperPaths: paths,
          activePlaques: active,
          showSupportGlow: support,
          drawBehindTree: (canvas) {
            for (final plaque in manifest['plaques']) {
              if (plaque['trunkVein'] case final List points) {
                final path = Path()
                  ..addPolygon([
                    for (final p in points)
                      Offset(p[0].toDouble(), p[1].toDouble()),
                  ], false);
                trunkBounds[plaque['id']] = path
                    .transform(canvas.getTransform())
                    .getBounds()
                    .inflate(24);
              }
            }
          },
        );
        frames.addAll(seats.map((id, seat) => MapEntry(id, seat.frame)));
        final pic = rec.endRecording();
        final img = await pic.toImage(430, 839);
        pic.dispose();
        final data = (await img.toByteData())!;
        img.dispose();
        return data;
      }

      final plain = await render({}), lit = await render({'chapter-b'});
      final window = paths['chapter-b']!;
      final center = window.getBounds().deflate(24);
      var changed = 0, escaped = 0, interior = 0;
      for (var i = 0; i < plain.lengthInBytes; i += 4) {
        if (plain.getUint32(i) == lit.getUint32(i)) continue;
        final p = Offset((i ~/ 4) % 430 + .5, i ~/ (430 * 4) + .5);
        if (!window.contains(p)) escaped++;
        if (center.contains(p)) interior++;
        changed++;
      }
      expect(changed, greaterThan(500));
      expect(escaped, 0);
      expect(interior, 0);
      for (final id in [
        'chapter-b',
        'section-b',
        if (branches) ...['chapter-a', 'section-a'],
      ]) {
        final before = id == 'chapter-b' ? lit : await render({id});
        final joined = await render({id}, support: true);
        final frameLight = branches
            ? await render({id}, support: true, frameLightOnly: true)
            : joined;
        var wood = 0, bright = 0, trunk = 0;
        for (var i = 0; i < before.lengthInBytes; i += 4) {
          if (before.getUint32(i) == joined.getUint32(i)) continue;
          final p = Offset((i ~/ 4) % 430 + .5, i ~/ (430 * 4) + .5);
          expect(joined.getUint8(i + 3), before.getUint8(i + 3));
          expect(before.getUint8(i + 3), greaterThan(0));
          expect(paths.values.any((path) => path.contains(p)), isFalse);
          if (frameLight.getUint32(i) != before.getUint32(i)) {
            expect(frames[id]!.inflate(1).contains(p), isTrue);
          }
          if (frameLight.getUint32(i) != joined.getUint32(i)) {
            trunk++;
            expect(trunkBounds[id]!.contains(p), isTrue, reason: "$id $p");
            expect(
              frames.entries
                  .where((e) => e.key != id)
                  .any((e) => e.value.contains(p)),
              reason: "$id $p $frames",
              isFalse,
            );
          }
          expect(p.dy, id.endsWith('-b') ? greaterThan(419) : lessThan(419));
          if (joined.getUint8(i) > 225 &&
              joined.getUint8(i + 1) > 180 &&
              before.getUint8(i) < 200) {
            bright++;
          }
          wood++;
        }
        expect(wood, branches ? greaterThan(120) : 0);
        if (branches) {
          expect(bright, greaterThan(5), reason: id);
          expect(trunk, greaterThan(15), reason: id);
        }
      }
    });
  }
  if (paired) {
    test('双章双节在手机和宽屏共用阅读镜头，短横屏保留下方双牌', () async {
      for (final age in ['middle', 'candidate']) {
        for (final size in [
          const Size(900, 1280),
          const Size(852, 1204),
          const Size(430, 932),
          const Size(360, 744),
          const Size(430, 839),
          const Size(900, 600),
        ]) {
          final art = await IllustratedArtAsset.load(
            manifestFor(age),
            read: read,
            readingViewport: size,
            loadReadingDetail: true,
          );
          try {
            final paths = <String, Path>{};
            final rec = PictureRecorder();
            final seats = art.drawReading(
              Canvas(rec),
              size,
              paperPaths: paths,
              activePlaques: const {'chapter-b', 'section-b'},
            );
            final pic = rec.endRecording();
            try {
              final portrait = size.height > size.width;
              expect(seats.length, portrait ? 4 : 2, reason: '$age $size');
              expect(paths.keys, unorderedEquals(seats.keys));
              for (final entry in seats.entries) {
                final seat = entry.value;
                expect(seat.frame.left, greaterThanOrEqualTo(5.99));
                expect(seat.frame.right, lessThanOrEqualTo(size.width - 5.99));
                expect(seat.frame.top, greaterThanOrEqualTo(63.99));
                expect(
                  seat.frame.bottom,
                  lessThanOrEqualTo(size.height - 63.99),
                );
                expect(seat.fontSize, greaterThanOrEqualTo(18));
                expect(seat.paper.height, greaterThanOrEqualTo(120));
                expect(paths[entry.key]!.contains(seat.paper.center), isTrue);
                for (final other in seats.entries) {
                  if (other.key == entry.key) continue;
                  expect(
                    other.value.frame.overlaps(seat.paper.inflate(4)),
                    isFalse,
                  );
                }
              }
              if (portrait) {
                final image = await pic.toImage(
                  size.width.toInt(),
                  size.height.toInt(),
                );
                final png = await image.toByteData(format: ImageByteFormat.png);
                if (size.width <= 430) {
                  final rgba = (await image.toByteData())!;
                  var bottom = 0;
                  for (
                    var i = rgba.lengthInBytes - image.width * 4 * 8 + 3;
                    i < rgba.lengthInBytes;
                    i += 4
                  ) {
                    bottom = math.max(bottom, rgba.getUint8(i));
                  }
                  expect(bottom, lessThan(8), reason: '$age $size 四牌阅读截断根盘');
                }
                image.dispose();
                await File(
                  'build/qa/$age-${size.width.toInt()}-${branches ? "branches" : "four"}.png',
                ).writeAsBytes(png!.buffer.asUint8List());
              }
            } finally {
              pic.dispose();
            }
          } finally {
            art.dispose();
          }
        }
      }
    });
  }
  test('同帧四窗独立框、纸面、带树和文字逐像素核对', () async {
    final out = Directory(
      branches
          ? 'build/qa/branch-support-views'
          : paired
          ? 'build/qa/paired-support-views'
          : longSupport
          ? "$root-views"
          : 'build/qa/paper-pixels',
    )..createSync(recursive: true);
    final rows = <Map<String, dynamic>>[];
    final blank = <(int, int), ByteData>{};
    Future<ByteData> transparent(int w, int h) async {
      if (blank.containsKey((w, h))) return blank[(w, h)]!;
      final rec = PictureRecorder();
      Canvas(rec);
      final pic = rec.endRecording();
      final img = await pic.toImage(w, h);
      pic.dispose();
      final bytes = (await img.toByteData(format: ImageByteFormat.png))!;
      img.dispose();
      return blank[(w, h)] = bytes;
    }

    for (final age in ['middle', 'candidate']) {
      final manifest = manifestFor(age);
      final data = jsonDecode(await File(manifest).readAsString());
      if (paired && !branches) {
        final compact = data['compactReading'];
        final frames = (compact['patches'] as List)
            .where((p) => p['id'] == 'chapter-a' || p['id'] == 'chapter-b')
            .map((p) => p['pageId'])
            .toSet();
        expect(frames.length, 2, reason: '手机上下章必须使用独立造型');
        for (final p in compact['plaques']) {
          if (p['side'] == 'left') {
            expect(p['readingRingWidth'] / .2, greaterThanOrEqualTo(540));
          }
        }
        for (final plaque in data['plaques']) {
          if (plaque['side'] != 'left') continue;
          final patch = (data['patches'] as List).singleWhere(
            (p) => p['id'] == plaque['framePatchId'],
          );
          final fade = patch['supportFade'];
          final port = plaque['framePort'];
          // 收尾区不得进入纸窗，也不能完全抹掉挂点。
          final paper = (data['patches'] as List).singleWhere(
            (p) => p['id'] == plaque['paperPatchId'],
          );
          final xy = paper['restXY'];
          for (var k = 0; k < xy.length; k += 2) {
            expect(xy[k] + xy[k + 1], lessThan(fade[0][0] + fade[0][1]));
          }
          expect(port[0] + port[1], lessThan(fade[1][0] + fade[1][1]));
        }
      }
      final pages = {for (final page in data['pages']) page['path']: page};
      final papers = {
        for (final plaque in data['plaques'])
          plaque['id'] as String:
              (data['patches'] as List).singleWhere(
                    (p) => p['id'] == plaque['paperPatchId'],
                  )['restXY']
                  as List,
      };
      for (final size in [
        const Size(360, 744),
        const Size(756, 369),
        const Size(430, 839),
        if (paired) const Size(900, 1280),
      ]) {
        for (final view in [null, ...FidelityReadingView.values]) {
          if (size.width == 900 && view != FidelityReadingView.lowerPair) {
            continue;
          }
          final width = (size.width * 3).round(),
              height = (size.height * 3).round();
          double? ringWidth;
          final paths = <String, Path>{};
          Future<ByteData> capture(String mode) async {
            final art = await IllustratedArtAsset.load(
              manifest,
              readingViewport: view == null ? null : size,
              readingView: view ?? FidelityReadingView.lowerPair,
              loadReadingDetail: mode == 'tree' || mode == 'title',
              read: (path) async {
                final page = pages[path.split('/').last];
                if (page == null || mode == 'tree' || mode == 'title') {
                  return read(path);
                }
                final keep = mode == 'paper'
                    ? page['id'] == 'paper'
                    : [
                        'left',
                        'left-upper-fade',
                        'lower-left',
                        'slender-left',
                        'bud-right',
                        'flat-right',
                        'compact-left',
                        'oak-left',
                        'right',
                        'join-support',
                      ].contains(page['id']);
                return keep
                    ? read(path)
                    : transparent(page['width'], page['height']);
              },
            );
            try {
              final rec = PictureRecorder();
              final c = Canvas(rec)..scale(3);
              final labels = {
                for (final key in papers.keys)
                  key: mode == 'title'
                      ? (key.startsWith('chapter') ? '第一章' : '第一节')
                      : '',
              };
              if (view == null) {
                final scale = math.min(
                  size.width / art.canvas.width,
                  size.height / art.canvas.height,
                );
                final origin = Offset(
                  (size.width - art.canvas.width * scale) / 2,
                  art.overviewTop(size, scale),
                );
                c.translate(origin.dx, origin.dy);
                c.scale(scale);
                art.draw(c, titles: labels);
                for (final entry in papers.entries) {
                  final xy = entry.value;
                  paths[entry.key] = Path()
                    ..addPolygon([
                      for (var i = 0; i < xy.length; i += 2)
                        origin +
                            Offset(xy[i].toDouble(), xy[i + 1].toDouble()) *
                                scale,
                    ], true);
                }
              } else {
                final metrics = art.drawReading(
                  c,
                  size,
                  view: view,
                  titles: labels,
                  paperPaths: paths,
                );
                if (branches &&
                    view == FidelityReadingView.lowerPair &&
                    size.height > size.width) {
                  for (final seat in metrics.values) {
                    expect(seat.paper.height, closeTo(122, .01));
                    expect(seat.paper.width, greaterThanOrEqualTo(40));
                  }
                }
                if (paired &&
                    !branches &&
                    view == FidelityReadingView.lowerPair &&
                    size.height > size.width) {
                  final source = size.width < 900
                      ? data["compactReading"]
                      : data;
                  final chapter = (source["plaques"] as List).singleWhere(
                    (p) => p["id"] == "chapter-b",
                  );
                  final ring =
                      metrics["chapter-b"]!.frame.width *
                      chapter["readingRingWidth"] /
                      chapter["readingBounds"][2];
                  ringWidth = ring;
                  expect(
                    ring,
                    closeTo(math.min(180, size.width * .42), .01),
                    reason: "$age $size 下章有效框宽",
                  );
                }
              }
              final pic = rec.endRecording();
              final img = await pic.toImage(width, height);
              pic.dispose();
              if ((paired || longSupport) && mode == "title") {
                final png = await img.toByteData(format: ImageByteFormat.png);
                await File(
                  "${out.path}/$age-${size.width.toInt()}-${view?.name ?? "overview"}.png",
                ).writeAsBytes(png!.buffer.asUint8List());
              }
              final raw = (await img.toByteData())!;
              img.dispose();
              return raw;
            } finally {
              art.dispose();
            }
          }

          final frame = await capture('frame'),
              paper = await capture('paper'),
              tree = await capture('tree'),
              title = await capture('title');
          expect(
            paths.length,
            view == null ||
                    (paired &&
                        view == FidelityReadingView.lowerPair &&
                        size.height > size.width)
                ? 4
                : view == FidelityReadingView.lowerPair
                ? 2
                : 1,
          );
          if (view != null) {
            for (final path in paths.values) {
              expect(
                path.getBounds().height,
                greaterThanOrEqualTo(120),
                reason: "$age $size $view",
              );
            }
            for (var y = 0; y < height; y++) {
              for (final x in [0, width - 1]) {
                expect(
                  frame.getUint8((y * width + x) * 4 + 3),
                  lessThan(128),
                  reason: "框体触边 $age $size $view $x $y",
                );
              }
            }
          }
          final maskRec = PictureRecorder();
          final maskCanvas = Canvas(maskRec)..scale(3);
          var index = 0;
          for (final path in paths.values) {
            maskCanvas.drawPath(
              path,
              Paint()
                ..isAntiAlias = false
                ..color = Color(0xff000000 | (++index)),
            );
          }
          final maskPic = maskRec.endRecording();
          final maskImg = await maskPic.toImage(width, height);
          maskPic.dispose();
          final mask = (await maskImg.toByteData())!;
          maskImg.dispose();
          final ids = paths.keys.toList();
          final stats = [
            for (final _ in ids)
              {'pixels': 0, 'frame': 0, 'holes': 0, 'covered': 0, 'ink': 0},
          ];
          var escaped = 0, wood = 0;
          for (var i = 0; i < width * height; i++) {
            final j = 4 * i;
            if (frame.getUint8(j + 3) >= 128) wood++;
            final k = mask.getUint8(j + 2);
            final ink = tree.getUint32(j) != title.getUint32(j);
            if (k == 0) {
              if (ink) escaped++;
              continue;
            }
            final row = stats[k - 1];
            if (ink) row['ink'] = row['ink']! + 1;
            // 留出两物理像素的抗锯齿区，逐点核对剩余整个纸窗。
            var inside = true;
            for (var dy = -2; dy <= 2 && inside; dy++) {
              for (var dx = -2; dx <= 2; dx++) {
                if (mask.getUint8(j + 2 + 4 * (dy * width + dx)) != k) {
                  inside = false;
                  break;
                }
              }
            }
            if (!inside) continue;
            row['pixels'] = row['pixels']! + 1;
            if (frame.getUint8(j + 3) != 0) row['frame'] = row['frame']! + 1;
            if (paper.getUint8(j + 3) != 255) row['holes'] = row['holes']! + 1;
            if (paper.getUint32(j) != tree.getUint32(j)) {
              row['covered'] = row['covered']! + 1;
            }
          }
          expect(wood, greaterThan(1000));
          for (var k = 0; k < ids.length; k++) {
            rows.add({
              'age': age,
              'width': size.width,
              'view': view?.name ?? 'overview',
              'id': ids[k],
              if (ringWidth != null && ids[k] == 'chapter-b')
                'ringWidth': ringWidth,
              ...stats[k],
              'escaped': escaped,
            });
          }
        }
      }
    }
    await File(
      '${out.path}/results.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(rows));
    expect(rows, hasLength(paired ? 64 : 48));
    for (final row in rows) {
      for (final key in ['frame', 'holes', 'covered', 'escaped']) {
        expect(row[key], 0, reason: row.toString());
      }
      expect(row['pixels'], greaterThan(100), reason: row.toString());
      expect(row['ink'], greaterThan(0), reason: row.toString());
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
