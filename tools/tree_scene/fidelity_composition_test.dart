import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_canopy.dart';
import 'fidelity_open_trunk.dart';
import 'fidelity_twigs.dart';

void main() {
  test('批准承托与高清双章留白对照', () async {
    const root =
        'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    const fringe = bool.fromEnvironment('FRINGE_STUDY');
    const roots = bool.fromEnvironment('OPEN_ROOT_STUDY');
    const stem = roots || bool.fromEnvironment('OPEN_STEM_STUDY');
    const detailCore = stem || bool.fromEnvironment('OPEN_CORE_STUDY');
    const open = detailCore || bool.fromEnvironment('OPEN_TRUNK_STUDY');
    const out = roots
        ? 'build/qa/root107'
        : stem
        ? 'build/qa/stem105'
        : detailCore
        ? 'build/qa/core104'
        : open
        ? 'build/qa/open98'
        : fringe
        ? 'build/qa/composition-fringe'
        : 'build/qa/composition';
    Directory(out).createSync(recursive: true);
    Future<ByteData> read(String key) async =>
        ByteData.sublistView(await File(key).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    final layout = jsonDecode(File('$root/art_layout.json').readAsStringSync());
    const scene = !open && fringe
        ? 'build/qa/direct-grain/tree_fidelity_candidate/tree_fringe.json'
        : '$root/tree_soil.json';
    final art = await IllustratedArtAsset.load(
      scene,
      read: read,
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    addTearDown(art.dispose);
    expect(art.usesWideChapters, isTrue);
    await art.prepareReadingFrames();
    Future<Image> load(String id, {String dir = root}) async {
      final path = id.endsWith('.png') ? id : '$id.png';
      final codec = await instantiateImageCodec(
        await File('$dir/$path').readAsBytes(),
      );
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      if (dir == root) addTearDown(img.dispose);
      return img;
    }

    final tree = await load('master');
    final canopy = FidelityCanopy(layout['matureChapterAddress']);
    var calls = 0;
    void Function(Canvas, Rect?)? drawOpen;
    if (open) {
      const raw = 'assets/source/magic_tree/fidelity_v1/raw';
      final trunk = await FidelityOpenTrunk.load(
        art,
        (id) => load(id, dir: raw),
      );
      addTearDown(trunk.dispose);
      final spray = trunk.right;
      final bounds = FidelityOpenTrunk.rightBounds;
      expect(spray.width / bounds.width, greaterThanOrEqualTo(900 * 6 / 1088));
      expect(
        spray.height / bounds.height,
        greaterThanOrEqualTo(900 * 6 / 1088),
      );
      if (roots) {
        final recorder = PictureRecorder();
        final c = Canvas(recorder);
        for (final (i, bg) in [0xff000000, 0xffffffff, 0xfff5ead0].indexed) {
          final rect = Rect.fromLTWH(i * 360, 0, 360, 360);
          c.drawRect(rect, Paint()..color = Color(bg));
          c.drawImageRect(
            spray,
            Offset.zero & Size(spray.width.toDouble(), spray.height.toDouble()),
            rect,
            Paint()..filterQuality = FilterQuality.medium,
          );
        }
        final scene = recorder.endRecording();
        final result = await scene.toImage(1080, 360);
        await File('$out/spray.png').writeAsBytes(
          (await result.toByteData(
            format: ImageByteFormat.png,
          ))!.buffer.asUint8List(),
        );
        result.dispose();
        scene.dispose();
      }
      const density = 900 * 6 / 1088;
      if (detailCore) {
        await trunk.loadDetails((id) => load(id, dir: raw), coreOnly: !stem);
        expect(trunk.details, hasLength(stem ? 3 : 1));
        for (final (image, rect) in trunk.details) {
          expect(image.width / rect.width, greaterThanOrEqualTo(density));
          expect(image.height / rect.height, greaterThanOrEqualTo(density));
        }
      }
      if (roots) {
        await trunk.loadRoots((id) => load(id, dir: raw));
        expect(trunk.rootTiles, hasLength(6));
        for (final (image, rect) in trunk.rootTiles) {
          expect(image.width / rect.width, greaterThanOrEqualTo(density));
          expect(image.height / rect.height, greaterThanOrEqualTo(density));
        }
      }
      drawOpen = (c, space) {
        calls++;
        if (roots) {
          trunk.drawRoots(c, space);
        } else {
          trunk.drawDetails(c, space);
        }
      };
      final rec = PictureRecorder();
      drawOpen(Canvas(rec), null);
      final pic = rec.endRecording();
      if (detailCore) {
        final region = roots
            ? const Rect.fromLTWH(190, 908, 704, 456)
            : stem
            ? const Rect.fromLTWH(325, 365, 384, 640)
            : trunk.details.single.$2;
        final height = roots
            ? 350
            : stem
            ? 900
            : 540;
        final rows = stem
            ? (region.height * density).ceil()
            : (region.width * density).ceil();
        final side = (region.width * density).ceil();
        final pair = PictureRecorder();
        final board = Canvas(pair);
        final joins = PictureRecorder();
        final closeup = Canvas(joins);
        late Uint8List baseline;
        var changes = 0;
        for (var i = 0; i < 2; i++) {
          final sample = PictureRecorder();
          final c = Canvas(sample)
            ..scale(density)
            ..translate(-region.left, -region.top);
          if (i == 0) {
            if (roots) {
              trunk.drawDetails(c);
            } else {
              trunk.draw(c);
            }
          } else {
            c.drawPicture(pic);
          }
          final shot = sample.endRecording();
          final image = await shot.toImage(side, rows);
          final bytes = (await image.toByteData())!.buffer.asUint8List();
          if (i == 0) {
            baseline = bytes;
          } else {
            if (roots) {
              final first = ((1320 - region.top) * density).ceil() * side * 4;
              for (var j = first; j < bytes.length; j++) {
                if (bytes[j] != baseline[j]) throw StateError('地线下方像素改变 $j');
              }
              for (final center in const [
                Offset(398, 1050),
                Offset(640, 1085),
                Offset(535, 1030),
                Offset(530, 1260),
                Offset(320, 1250),
                Offset(737, 1243),
              ]) {
                final pos = (center - region.topLeft) * density;
                var count = 0;
                for (
                  var y = pos.dy.floor() - 30;
                  y < pos.dy.floor() + 30;
                  y++
                ) {
                  for (
                    var x = pos.dx.floor() - 30;
                    x < pos.dx.floor() + 30;
                    x++
                  ) {
                    final j = (y * side + x) * 4;
                    if (bytes[j] != baseline[j]) count++;
                  }
                }
                expect(count, greaterThan(0), reason: '补绘没有覆盖 $center');
              }
            }
            for (var j = 3; j < bytes.length; j += 4) {
              if (bytes[j] != baseline[j]) throw StateError('木干轮廓改变 ${j ~/ 4}');
              if (bytes[j - 3] != baseline[j - 3]) changes++;
            }
          }
          board.drawImageRect(
            image,
            Rect.fromLTWH(0, 0, side.toDouble(), rows.toDouble()),
            Rect.fromLTWH(i * 540, 0, 540, height.toDouble()),
            Paint()..filterQuality = FilterQuality.medium,
          );
          if (stem) {
            final centers = roots
                ? [
                    for (final p in const [
                      Offset(130, 342),
                      Offset(547, 335),
                      Offset(453, 336),
                    ])
                      p * density,
                  ]
                : [
                    for (final y in [568, 1030, 1470])
                      Offset(390, y.toDouble()) *
                          (density * 384 / trunk.donor.width),
                  ];
            for (final (index, center) in centers.indexed) {
              closeup.drawImageRect(
                image,
                Rect.fromCenter(center: center, width: 480, height: 220),
                Rect.fromLTWH(i * 480, index * 220, 480, 220),
                Paint()..filterQuality = FilterQuality.none,
              );
            }
          }
          shot.dispose();
          image.dispose();
        }
        final cuts = joins.endRecording();
        if (stem) {
          final seams = await cuts.toImage(960, 660);
          await File('$out/joins.png').writeAsBytes(
            (await seams.toByteData(
              format: ImageByteFormat.png,
            ))!.buffer.asUint8List(),
          );
          seams.dispose();
        }
        cuts.dispose();
        expect(changes, greaterThan(0));
        final both = pair.endRecording();
        final sample = await both.toImage(1080, height);
        await File('$out/core.png').writeAsBytes(
          (await sample.toByteData(
            format: ImageByteFormat.png,
          ))!.buffer.asUint8List(),
        );
        sample.dispose();
        both.dispose();
      }
      if (roots) {
        final pages = [...trunk.details, ...trunk.rootTiles];
        addTearDown(() {
          trunk.clearDetails();
          expect(pages, hasLength(9));
          for (final (page, _) in pages) {
            expect(page.debugDisposed, isTrue);
          }
        });
      }
      final detail = PictureRecorder();
      final lens = Canvas(detail)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      for (final (i, region) in [
        const Rect.fromLTWH(330, 334, 320, 110),
        const Rect.fromLTWH(330, 910, 320, 110),
      ].indexed) {
        lens.save();
        lens.translate(0, i * 330);
        lens.clipRect(const Rect.fromLTWH(0, 0, 960, 330));
        lens.scale(3);
        lens.translate(-region.left, -region.top);
        lens.saveLayer(region, Paint());
        lens.drawPicture(pic);
        lens.restore();
        lens.restore();
      }
      final zoom = detail.endRecording();
      final tile = await zoom.toImage(960, 660);
      await File('$out/seams.png').writeAsBytes(
        (await tile.toByteData(
          format: ImageByteFormat.png,
        ))!.buffer.asUint8List(),
      );
      tile.dispose();
      zoom.dispose();
      final body = await pic.toImage(1088, 1446);
      pic.dispose();
      final bytes = (await body.toByteData())!;
      body.dispose();
      // 对齐前后的固定接缝区，统计实体和背景之间的半透明像素。
      final haze = <int>[];
      for (final (left, top, right, bottom) in [
        (380, 365, 610, 403),
        (330, 930, 640, 1005),
      ]) {
        int count = 0;
        for (int y = top; y < bottom; y++) {
          for (int x = left; x < right; x++) {
            final a = bytes.getUint8((y * 1088 + x) * 4 + 3);
            if (a >= 32 && a <= 224) count++;
          }
        }
        haze.add(count);
      }
      await File('$out/seams.json').writeAsString(jsonEncode(haze));
      expect(haze[0], lessThan(236), reason: '上段接缝残影未减少');
      expect(haze[1], lessThan(726), reason: '根颈接缝残影未减少');
      // 在同一母稿坐标内统计两侧留白，排除枝牌、背景和树根。
      final base = (await tree.toByteData())!;
      final report = <String, List<int>>{};
      for (final x in [260, 640]) {
        final counts = [0, 0];
        for (int y = 440; y < 900; y++) {
          for (int u = x; u < x + 160; u++) {
            final i = (y * 1088 + u) * 4 + 3;
            if (base.getUint8(i) < 128) counts[0]++;
            if (bytes.getUint8(i) < 128) counts[1]++;
          }
        }
        expect(counts.last, greaterThan(counts.first));
        report['$x'] = counts;
      }
      await File('$out/space.json').writeAsString(jsonEncode(report));
      for (final point in canopy.trunkPorts) {
        final at = 4 * (point.dy.round() * 1088 + point.dx.round());
        expect(
          bytes.getUint8(at + 3),
          greaterThanOrEqualTo(240),
          reason: '木轴挂点 $point',
        );
      }
      // 两张接片的手机三倍密度采样预算，宽屏仅作构图预览。
      for (final image in [trunk.donor, trunk.upper]) {
        expect(image.width / 384, greaterThanOrEqualTo(430 * 6 / 1088));
      }
    }
    final matched = await FidelityTwigs.branchBark(
      tree,
      await load('plaque-support-sheet-v1'),
    );
    addTearDown(matched.dispose);
    final twigs = FidelityTwigs(canopy, tree, supportSheet: matched);
    addTearDown(twigs.disposeSupports);
    await twigs.prepareSupports();
    Map<String, ({Rect frame, Rect paper, double fontSize})> draw(
      Canvas canvas,
      Size size,
      bool study,
      Map<String, Path> paths, {
      double zoom = 0,
      bool control = false,
      bool hideLower = false,
    }) => art.drawReading(
      canvas,
      size,
      overview: zoom,
      supportStudy: study,
      matureCloseup: control ? null : drawOpen,
      paperPaths: paths,
      chapterPort: canopy.port(9),
      drawBranches: (c, ports, m) => twigs.drawSupports(
        c,
        ports,
        pixel: 1 / m[0],
        progress: hideLower ? const {'section-b': 0} : const {},
        lowerRoot: canopy.port(9),
        upperRoot: canopy.port(8),
        active: const {'chapter-b', 'section-b'},
      ),
      titles: const {
        'chapter-a': '第九章',
        'chapter-b': '第十章',
        'section-a': '第一节',
        'section-b': '第二节',
      },
      activePlaques: const {'chapter-b', 'section-b'},
    );

    if (roots) {
      final panel = PictureRecorder();
      final pair = Canvas(panel)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      final samples = <Uint32List>[];
      for (final i in [0, 1]) {
        final rec = PictureRecorder();
        final canvas = Canvas(rec)
          ..translate(-1860, -2080)
          ..scale(3);
        draw(canvas, const Size(900, 1280), false, {}, hideLower: i == 0);
        final picture = rec.endRecording();
        final im = await picture.toImage(520, 260);
        picture.dispose();
        pair.drawImage(im, Offset(i * 520, 0), Paint());
        samples.add((await im.toByteData())!.buffer.asUint32List());
        im.dispose();
      }
      final shot = panel.endRecording();
      final cut = await shot.toImage(1040, 260);
      await File('$out/lower.png').writeAsBytes(
        (await cut.toByteData(
          format: ImageByteFormat.png,
        ))!.buffer.asUint8List(),
      );
      cut.dispose();
      shot.dispose();
      // 母稿树缘保留微量透明像素，木干第 1005 行不得比上下邻行更不透明。
      for (var x = 116; x <= 132; x++) {
        int opacity(int y) => samples[0][y * 520 + x] >>> 24;
        expect(
          opacity(14),
          inInclusiveRange(opacity(13), opacity(15)),
          reason: '木干底边残留 $x',
        );
      }
      // 900 宽第十章，下节托枝应进入框底，不能从金纹上方穿出。
      for (var y = 118; y < 140; y++) {
        for (var x = 224; x < 268; x++) {
          final at = y * 520 + x;
          if (samples[0][at] != samples[1][at]) fail('下节木梢穿框 $x,$y');
        }
      }
      for (var x = 163; x < 227; x++) {
        expect(
          [
            for (var y = 152; y < 180; y++) samples[1][y * 520 + x] >>> 24,
          ].reduce((a, b) => a > b ? a : b),
          greaterThanOrEqualTo(200),
          reason: '框底断开 $x',
        );
      }
    }
    if (drawOpen != null) {
      // 同一株树的疏枝不能在双章移镜时沿木干滑动或改变大小。
      for (final size in const [
        Size(360, 800),
        Size(430, 839),
        Size(430, 932),
        Size(900, 1280),
      ]) {
        const titles = {
          'chapter-a': '上章',
          'chapter-b': '下章',
          'section-a': '上节',
          'section-b': '下节',
        };
        Offset pose(int i) => art.readingOrigin(
          size,
          canopy.port(i),
          titles.keys,
          supportStudy: true,
        );
        Rect? reference;
        var start = pose(9);
        for (final (to, fraction) in [
          (9, 1.0),
          (8, .45),
          (9, 1.0),
          for (var i = 8; i >= 1; i--) (i, 1.0),
          for (var i = 2; i <= 9; i++) (i, 1.0),
        ]) {
          final end = Offset.lerp(start, pose(to), fraction)!;
          for (final t in [0.0, .5, 1.0]) {
            final rec = PictureRecorder();
            Rect? space;
            art.drawReading(
              Canvas(rec),
              size,
              supportStudy: true,
              titles: titles,
              chapterPort: canopy.port(to),
              treeOrigin: Offset.lerp(start, end, t),
              drawBranches: (_, _, _) {},
              matureCloseup: (_, area) => space = area,
            );
            rec.endRecording().dispose();
            expect(space, isNotNull);
            reference ??= space!;
            expect(
              space!.top,
              closeTo(reference.top, .001),
              reason: '$size $to $t',
            );
            expect(space!.height, closeTo(reference.height, .001));
          }
          start = end;
        }
      }
      final film = PictureRecorder();
      final panels = Canvas(film)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      const phone = Size(430, 839);
      Future<Uint32List> render(
        double zoom, {
        bool control = false,
        Size size = phone,
        bool study = true,
      }) async {
        final rec = PictureRecorder();
        final paths = <String, Path>{};
        final before = calls;
        final boxes = draw(
          Canvas(rec),
          size,
          study,
          paths,
          zoom: zoom,
          control: control,
        );
        expect(boxes.length, 4);
        expect(calls - before, !control && zoom < .65 ? 1 : 0);
        for (final entry in boxes.entries) {
          expect(paths[entry.key]!.contains(entry.value.paper.center), isTrue);
        }
        final frame = rec.endRecording();
        final im = await frame.toImage(size.width.toInt(), size.height.toInt());
        frame.dispose();
        final i = (zoom * 20).round();
        if (film.isRecording && !control && size == phone && i % 4 == 0) {
          panels.drawImageRect(
            im,
            const Rect.fromLTWH(0, 0, 430, 839),
            Rect.fromLTWH(i ~/ 4 * 215, study ? 420 : 0, 215, 419.5),
            Paint()..filterQuality = FilterQuality.medium,
          );
        }
        final pixels = (await im.toByteData())!.buffer.asUint32List();
        im.dispose();
        return pixels;
      }

      final report = <String, int>{};
      late Uint32List last;
      for (final study in [false, true]) {
        var translucent = 0;
        for (int i = 0; i <= 20; i++) {
          last = await render(i / 20, study: study);
          if (i > 0 && i < 13) {
            final count = last.where((pixel) {
              final alpha = pixel >>> 24;
              return alpha >= 40 && alpha <= 210;
            }).length;
            translucent += count;
            report['$study-frame-$i'] = count;
          }
        }
        report['$study-translucent'] = translucent;
      }
      final pic = film.endRecording();
      final image = await pic.toImage(1290, 840);
      await File('$out/zoom.png').writeAsBytes(
        (await image.toByteData(
          format: ImageByteFormat.png,
        ))!.buffer.asUint8List(),
      );
      image.dispose();
      pic.dispose();
      for (final size in const [
        Size(360, 800),
        phone,
        Size(430, 932),
        Size(900, 1280),
      ]) {
        for (final study in [false, true]) {
          final master = await render(
            1,
            control: true,
            size: size,
            study: study,
          );
          final candidate = size == phone && study
              ? last
              : await render(1, size: size, study: study);
          var delta = 0;
          for (int i = 0; i < candidate.length; i++) {
            if (candidate[i] != master[i]) delta++;
          }
          expect(delta, 0, reason: '全景应恢复原冠和四牌');
          report['$size-$study'] = delta;
        }
      }
      // V102 窄框过渡十二帧累计 229773，限制整行叶片重新淡入。
      expect(report['true-translucent'], lessThan(190000));
      await File('$out/zoom.json').writeAsString(jsonEncode(report));
    }
    final board = PictureRecorder();
    final panels = Canvas(board)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final codec = await instantiateImageCodec(
      await File(
        'assets/source/magic_tree/references/章节目枝直接承托效果图.png',
      ).readAsBytes(),
    );
    final ref = (await codec.getNextFrame()).image;
    codec.dispose();
    addTearDown(ref.dispose);
    void panel(Image im, double x) {
      final width = 360.0;
      final h = width * im.height / im.width;
      panels.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromLTWH(x, (710 - h) / 2, width, h),
        Paint()..filterQuality = FilterQuality.medium,
      );
    }

    panel(ref, 0);
    final rows = <String, Object>{};
    final manifest = jsonDecode(await File(scene).readAsString());
    for (final size in const [
      Size(360, 800),
      Size(430, 839),
      Size(430, 932),
      Size(900, 1280),
    ]) {
      for (final study in [false, true]) {
        final rec = PictureRecorder();
        final paths = <String, Path>{};
        final boxes = draw(Canvas(rec)..scale(3), size, study, paths);
        expect(boxes.length, 4);
        if (study) {
          final upper = boxes['chapter-a']!.frame;
          final lower = boxes['chapter-b']!.frame;
          final section = boxes['section-b']!.frame;
          expect(
            section.center.dy - lower.center.dy,
            closeTo(size.height * .13, .01),
          );
          expect(
            lower.center.dy - upper.center.dy,
            closeTo(size.height * .30, .01),
          );
        }
        for (final e in boxes.entries) {
          final b = e.value;
          if (e.key.startsWith('chapter')) {
            final plaque = (manifest['plaques'] as List).singleWhere(
              (p) => p['id'] == e.key,
            );
            final width =
                b.frame.width *
                plaque['readingRingWidth'] /
                plaque['readingBounds'][2];
            expect(
              width,
              closeTo(
                study ? 108.0 : (size.width * .42).clamp(0.0, 180.0),
                .01,
              ),
            );
            expect(
              plaque['readingRingWidth'] * 5,
              greaterThanOrEqualTo(width * 3),
            );
          }
          rows['$size-$study-${e.key}'] = [
            b.frame.left,
            b.frame.top,
            b.frame.width,
            b.frame.height,
            b.paper.height,
            b.fontSize,
          ];
          expect(b.paper.height, greaterThanOrEqualTo(120));
          expect(b.fontSize, e.key.startsWith('chapter') ? 28 : 19);
          expect(paths[e.key]!.contains(b.paper.center), isTrue);
          expect(b.frame.top, greaterThanOrEqualTo(63.99));
          expect(b.frame.bottom, lessThanOrEqualTo(size.height - 63.99));
          expect(b.frame.left, greaterThanOrEqualTo(0));
          expect(b.frame.right, lessThanOrEqualTo(size.width));
          for (final other in boxes.entries) {
            if (other.key != e.key) {
              expect(other.value.frame.overlaps(b.frame), isFalse);
            }
          }
        }
        final pic = rec.endRecording();
        {
          final im = await pic.toImage(
            (size.width * 3).round(),
            (size.height * 3).round(),
          );
          if (study && roots) {
            // 框右侧的上段应透空，底部仍须有实体托枝穿过。
            final frame = boxes['chapter-a']!.frame;
            final rgba = (await im.toByteData())!;
            final x = ((frame.right + 4) * 3).round();
            final top = (frame.top * 3).round();
            final bottom = (frame.bottom * 3).round();
            final split = top + ((bottom - top) * .7).round();
            bool solid(int y, [int? column]) =>
                rgba.getUint8((y * im.width + (column ?? x)) * 4 + 3) > 128;
            // 左上枝叶应落入章框上方的留白，不在画面顶边只剩断梢。
            var crown = 0, clipped = 0;
            for (var y = 0; y < top; y++) {
              for (var u = 0; u < x - 12; u++) {
                if (!solid(y, u)) continue;
                if (y < 6) clipped++;
                if (y >= 64 * 3) crown++;
              }
            }
            rows['$size-upper-leaves'] = [clipped, crown];
            expect(clipped, 0, reason: '$size 左上枝梢被顶边截断');
            expect(crown, greaterThan(1000), reason: '$size 章框上方未见枝叶');
            if (size.height == 839) {
              // 第九章框底右梢下方应透空，不能留下第二个木桩。
              for (var y = bottom - 25; y < bottom - 15; y++) {
                for (var u = x - 68; u < x - 43; u++) {
                  expect(
                    rgba.getUint8((y * im.width + u) * 4 + 3),
                    lessThanOrEqualTo(1),
                    reason: '框底余梢 x=$u y=$y',
                  );
                }
              }
            }
            // 宽屏托枝斜向上接入主干，只跟随和前一列相连的实体。
            var previous = List<bool>.generate(bottom, (y) => y >= split);
            int thicknessAt(int column) {
              final next = List<bool>.filled(bottom, false);
              var run = 0, longest = 0;
              var connected = false;
              for (var y = top; y <= bottom; y++) {
                if (y < bottom && solid(y, column)) {
                  run++;
                  connected |= previous[y];
                  continue;
                }
                // 分叉时保留所有达标的路径，不能只追踪最宽的旁枝。
                if (connected && run >= 24) {
                  next.fillRange(y - run, y, true);
                  if (run > longest) longest = run;
                }
                run = 0;
                connected = false;
              }
              previous = next;
              return longest;
            }

            // 从框内 20 逻辑像素扫至画面中轴，防止单条测线漏掉细颈。
            var minimum = bottom - top, thickness = 0;
            for (var column = x - 72; column < im.width ~/ 2; column++) {
              final width = thicknessAt(column);
              if (column == x) thickness = width;
              if (width < minimum) minimum = width;
            }
            rows['$size-upper-min-px'] = minimum;
            expect(minimum, greaterThanOrEqualTo(24), reason: '$size 上章接枝细颈');
            expect(thickness, greaterThanOrEqualTo(21), reason: '$size 上章托枝过细');
            rows['$size-upper-support-px'] = thickness;
            expect(
              [
                for (var y = top; y < split; y++)
                  if (solid(y)) y,
              ],
              isEmpty,
              reason: '$size 上章框侧被疏枝围合',
            );
            expect(
              [
                for (var y = split; y < bottom; y++)
                  if (solid(y)) y,
              ],
              isNotEmpty,
              reason: '$size 上章缺少托枝',
            );
          }
          if (size.height == 839) {
            panel(im, study ? 728 : 364);
            if (study) {
              final crop = PictureRecorder();
              Canvas(crop)
                ..drawColor(const Color(0xfff5ead0), BlendMode.src)
                ..drawImage(im, const Offset(-720, -1510), Paint());
              final view = crop.endRecording();
              final image = await view.toImage(570, 580);
              await File('$out/joint.png').writeAsBytes(
                (await image.toByteData(
                  format: ImageByteFormat.png,
                ))!.buffer.asUint8List(),
              );
              image.dispose();
              view.dispose();
              final paper = boxes['section-b']!.paper;
              final data = (await im.toByteData())!;
              int wood = 0;
              for (int y = -90; y <= 90; y++) {
                for (int x = -45; x < 0; x++) {
                  final i =
                      4 *
                      ((paper.center.dy * 3).round() * im.width +
                          y * im.width +
                          (paper.left * 3).round() +
                          x);
                  if (data.getUint8(i + 3) >= 240 &&
                      data.getUint8(i + 1) < 100) {
                    wood++;
                  }
                }
              }
              expect(wood, greaterThan(2000), reason: '下节框左缘被接枝遮罩擦除');
            }
          }
          im.dispose();
        }
        pic.dispose();
      }
    }
    await File('$out/rows.json').writeAsString(jsonEncode(rows));
    final pic = board.endRecording();
    final im = await pic.toImage(1088, 710);
    await File('$out/board.png').writeAsBytes(
      (await im.toByteData(format: ImageByteFormat.png))!.buffer.asUint8List(),
    );
    pic.dispose();
    im.dispose();
  });
}
