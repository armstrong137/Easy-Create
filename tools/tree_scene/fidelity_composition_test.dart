import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_canopy.dart';
import 'fidelity_twigs.dart';

void main() {
  test('批准承托与高清双章留白对照', () async {
    const root =
        'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    const fringe = bool.fromEnvironment('FRINGE_STUDY');
    const open = bool.fromEnvironment('OPEN_TRUNK_STUDY');
    const out = open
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
      addTearDown(img.dispose);
      return img;
    }

    final tree = await load('master');
    final canopy = FidelityCanopy(layout['matureChapterAddress']);
    var calls = 0;
    void Function(Canvas)? drawOpen;
    if (open) {
      const raw = 'assets/source/magic_tree/fidelity_v1/raw';
      // 仅复核成熟阅读近景；不替代成长网格或整树全景。
      final donor = await load('mature-open-trunk-v1.png', dir: raw);
      final upper = await load('mature-open-upper-v1.png', dir: raw);
      final left = await load('mature-left-airy-v1.png', dir: raw);
      final right = await load('mature-right-airy-v1.png', dir: raw);
      final ground = await load('ground-contact');
      final detailPages = <(Image, Rect)>[];
      final source = jsonDecode(await File(scene).readAsString());
      for (final layer in source['readingDetail']) {
        final rect = (layer['rect'] as List).cast<num>();
        if (rect[1] + rect[3] < 962) continue;
        final page = (source['pages'] as List).singleWhere(
          (p) => p['id'] == layer['id'],
        );
        detailPages.add((
          await load(page['path']),
          Rect.fromLTWH(
            rect[0].toDouble(),
            rect[1].toDouble(),
            rect[2].toDouble(),
            rect[3].toDouble(),
          ),
        ));
      }
      drawOpen = (Canvas c) {
        calls++;
        final paint = Paint()..filterQuality = FilterQuality.high;
        c.drawImage(ground, const Offset(0, 1278), paint);
        c.drawImage(tree, Offset.zero, paint);
        // 与阅读组件同序补回根颈原位细节，树体透明轮廓由母稿控制。
        for (final (image, rect) in detailPages) {
          c.drawImageRect(
            image,
            Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
            rect,
            Paint()
              ..blendMode = BlendMode.srcATop
              ..filterQuality = FilterQuality.medium,
          );
        }
        const band = Rect.fromLTRB(0, 0, 1088, 1005);
        final mask = Gradient.linear(
          band.topCenter,
          band.bottomCenter,
          const [Color(0xffffffff), Color(0x00ffffff)],
          const [962 / 1005, 980 / 1005],
        );
        c.drawRect(
          band,
          Paint()
            ..shader = mask
            ..blendMode = BlendMode.dstOut,
        );
        final upperRect = Rect.fromLTWH(
          329,
          391 - 384 * upper.height / upper.width,
          384,
          384 * upper.height / upper.width,
        );
        final seam = Gradient.linear(
          const Offset(0, 378),
          const Offset(0, 384),
          const [Color(0xffffffff), Color(0x00ffffff)],
        );
        c.saveLayer(upperRect, Paint()..blendMode = BlendMode.plus);
        c.drawImageRect(
          upper,
          Offset.zero & Size(upper.width.toDouble(), upper.height.toDouble()),
          upperRect,
          paint,
        );
        c.drawRect(
          upperRect,
          Paint()
            ..shader = seam
            ..blendMode = BlendMode.dstIn,
        );
        c.restore();
        const dst = Rect.fromLTWH(325, 365, 384, 640);
        c.saveLayer(dst, Paint()..blendMode = BlendMode.plus);
        c.drawImageRect(
          donor,
          Offset.zero & Size(donor.width.toDouble(), donor.height.toDouble()),
          dst,
          paint,
        );
        c.drawRect(
          dst,
          Paint()
            ..shader = seam
            ..blendMode = BlendMode.dstOut,
        );
        seam.dispose();
        c.drawRect(
          dst,
          Paint()
            ..shader = mask
            ..blendMode = BlendMode.dstIn,
        );
        c.restore();
        mask.dispose();
        paint.blendMode = BlendMode.dstOver;
        c.drawImageRect(
          left,
          Offset.zero & Size(left.width.toDouble(), left.height.toDouble()),
          const Rect.fromLTWH(195, 383, 405, 202.5),
          paint,
        );
        c.drawImageRect(
          right,
          Offset.zero & Size(right.width.toDouble(), right.height.toDouble()),
          const Rect.fromLTWH(535, 452, 310, 310),
          paint,
        );
      };
      final rec = PictureRecorder();
      drawOpen(Canvas(rec));
      final pic = rec.endRecording();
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
      for (final image in [donor, upper]) {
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

    if (drawOpen != null) {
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
        if (!control && size == phone && study && i % 4 == 0) {
          panels.drawImageRect(
            im,
            const Rect.fromLTWH(0, 0, 430, 839),
            Rect.fromLTWH(i ~/ 4 * 215, 0, 215, 419.5),
            Paint()..filterQuality = FilterQuality.medium,
          );
        }
        final pixels = (await im.toByteData())!.buffer.asUint32List();
        im.dispose();
        return pixels;
      }

      final report = <String, int>{};
      late Uint32List last;
      for (int i = 0; i <= 20; i++) {
        last = await render(i / 20);
      }
      final pic = film.endRecording();
      final image = await pic.toImage(1290, 420);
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
