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
  TestWidgetsFlutterBinding.ensureInitialized();
  test('高清复验包按四牌实际镜头核对原位树体与补绘', () async {
    const root =
        'build/qa/fidelity-execution-baseline/wide-rest-review/project/tree_fidelity_candidate';
    const out = 'build/qa/wide-rest';
    Directory(out).createSync(recursive: true);
    Future<ByteData> read(String key) async =>
        ByteData.sublistView(await File(key).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('assets/fonts/LXGWWenKaiLite-Medium.ttf'))).load();
    final layout = jsonDecode(File('$root/art_layout.json').readAsStringSync());
    final art = await IllustratedArtAsset.load(
      '$root/tree_soil.json',
      read: read,
      loadReadingDetail: true,
      matureLayers: layout['matureReferenceVisibleLayers'],
    );
    addTearDown(art.dispose);
    expect(art.usesWideChapters, isTrue);
    await art.prepareReadingFrames();
    Future<Image> load(String id) async {
      final path = id.endsWith('.png') ? id : '$id.png';
      final codec = await instantiateImageCodec(
        await File('$root/$path').readAsBytes(),
      );
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(img.dispose);
      return img;
    }

    final tree = await load('master'), shadow = await load('ground-contact');
    final canopy = FidelityCanopy(layout['matureChapterAddress']);
    final matched = await FidelityTwigs.branchBark(
      tree,
      await load('plaque-support-sheet-v1'),
    );
    addTearDown(matched.dispose);
    final twigs = FidelityTwigs(canopy, tree, supportSheet: matched);
    addTearDown(twigs.disposeSupports);
    await twigs.prepareSupports();
    // 逻辑画布交给设备放大，与直接在物理画布绘制应有同一托枝投影。
    for (final zoom in [0.0, .5, 1.0]) {
      Float64List? expected;
      for (final physical in [true, false]) {
        final rec = PictureRecorder();
        var calls = 0;
        final canvas = Canvas(rec)
          ..scale(physical ? 3 : 1)
          ..translate(7, 9);
        art.drawReading(
          canvas,
          const Size(430, 932),
          overview: zoom,
          chapterPort: canopy.port(9),
          devicePixelRatio: physical ? 1 : 3,
          drawBranches: (_, ports, matrix) {
            calls++;
            expect(ports, hasLength(4));
            expected ??= matrix;
            for (var i = 0; i < 16; i++) {
              expect(
                matrix[i],
                closeTo(expected![i], .001),
                reason: '缩放 $zoom 投影分量 $i',
              );
            }
          },
        );
        rec.endRecording().dispose();
        expect(calls, 1);
      }
    }
    final base = PictureRecorder();
    Canvas(base)
      ..drawImage(shadow, const Offset(0, 1278), Paint())
      ..drawImage(tree, Offset.zero, Paint());
    final ground = base.endRecording();
    final master = await ground.toImage(tree.width, tree.height);
    ground.dispose();
    addTearDown(master.dispose);
    // 独立解码原页，按母稿坐标直接合成，避免把高清纹理本身算成重建误差。
    final manifest = jsonDecode(
      File('$root/tree_soil.json').readAsStringSync(),
    );
    final tiles = <(Image, Rect)>[];
    for (final tile in manifest['readingDetail']) {
      final [x, y, w, h] = (tile['rect'] as List).cast<num>();
      tiles.add((
        await load(
          (manifest['pages'] as List).singleWhere(
            (p) => p['id'] == tile['id'],
          )['path'],
        ),
        Rect.fromLTWH(x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble()),
      ));
    }
    expect(tiles, hasLength(10));
    final forkIndex = (manifest['readingDetail'] as List).indexWhere(
      (p) => p['id'] == 'central-fork',
    );
    expect(forkIndex, greaterThanOrEqualTo(0));
    final (fork, rect) = tiles[forkIndex];
    expect(rect, const Rect.fromLTWH(448, 392, 192, 192));
    expect(fork.width / rect.width, greaterThanOrEqualTo(4.97));
    expect(fork.height / rect.height, greaterThanOrEqualTo(4.97));
    final rgba = (await fork.toByteData())!.buffer.asUint8List();
    var covered = 0;
    for (var y = 0; y < fork.height; y++) {
      final v = rect.top + (y + .5) * rect.height / fork.height;
      for (var x = 0; x < fork.width; x++) {
        final u = rect.left + (x + .5) * rect.width / fork.width;
        final a = rgba[(y * fork.width + x) * 4 + 3];
        if ((u < 510 || u > 580 || v < 510) && a != 0) fail('补纹越入枝间叶片');
        if ((u - 538).abs() < 4 && (v - 549).abs() < 4 && a > 200) covered++;
      }
    }
    expect(covered, greaterThan(1200));
    // 分离高清页二次采样与供体纹理。按原页尺寸重采母稿，只沿用原页的覆盖遮罩。
    const isolateSampling = bool.fromEnvironment('TREE_ISOLATE_SAMPLING');
    final controls = <(Image, Rect)>[];
    if (isolateSampling) {
      for (final (tile, rect) in tiles) {
        final rec = PictureRecorder();
        final canvas = Canvas(rec);
        final bounds = Rect.fromLTWH(
          0,
          0,
          tile.width.toDouble(),
          tile.height.toDouble(),
        );
        canvas.drawImageRect(
          master,
          rect,
          bounds,
          Paint()..filterQuality = FilterQuality.high,
        );
        canvas.drawImage(
          tile,
          Offset.zero,
          Paint()..blendMode = BlendMode.dstIn,
        );
        final picture = rec.endRecording();
        final control = await picture.toImage(tile.width, tile.height);
        picture.dispose();
        addTearDown(control.dispose);
        controls.add((control, rect));
      }
    }
    // 直接读取原图与十张高清页，裸树和四牌共用该对照。调用方已隔离树层。
    void drawSource(Canvas c, [FilterQuality? quality, bool control = false]) {
      // 静态直绘只对照两个稳定区间。过渡区另以同投影原始采样核对透明轮廓。
      final density = c.getTransform()[0];
      if (quality == null) expect(density <= 1.7 || density >= 1.95, isTrue);
      final filter =
          quality ??
          (density >= 1.95 ? FilterQuality.medium : FilterQuality.low);
      c.drawImage(
        master,
        Offset.zero,
        Paint()..filterQuality = FilterQuality.high,
      );
      for (final (image, rect) in control ? controls : tiles) {
        c.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          rect,
          Paint()
            ..blendMode = BlendMode.srcATop
            ..filterQuality = filter,
        );
      }
    }

    // 独立四倍实绘逐格求均值，验证原始双线性采样与产品组件的缩小误差。
    const side = 112;
    final jumps = <String, int>{};
    final samples = <String, List<double>>{};

    for (final (x, y) in const [
      (543, 547),
      (540, 672),
      (376, 496),
      (736, 547),
      (535, 795),
      (655, 811),
      (541, 913),
      (517, 1127),
      (350, 1200),
      (715, 1185),
    ]) {
      Future<Uint8List> draw(double z, int scale, FilterQuality? q) async {
        final rec = PictureRecorder();
        final c = Canvas(rec)
          ..scale(scale.toDouble())
          ..translate(side / 2 + .3, side / 2 + .7)
          ..scale(z)
          ..translate(-x.toDouble(), -y.toDouble());
        if (q == null) {
          art.drawReadingTree(c);
        } else {
          c.saveLayer(Offset.zero & art.canvas, Paint());
          drawSource(c, q);
          c.restore();
        }
        final pic = rec.endRecording();
        final result = await pic.toImage(side * scale, side * scale);
        final bytes = (await result.toByteData())!.buffer.asUint8List();
        result.dispose();
        pic.dispose();
        return bytes;
      }

      // 在相同木纹位置逼近两端和旧切换点，排除镜头自身平移。
      for (final z in [1.7, 1.8, 1.9, 1.95]) {
        final a = await draw(z - .00001, 1, null),
            b = await draw(z + .00001, 1, null);
        final control = await draw(z - .00001, 1, FilterQuality.low);
        var peak = 0;
        for (var k = 0; k < a.length; k++) {
          if (k % 4 == 3) {
            if ((a[k] - control[k]).abs() > 1) fail('过渡改变透明度 $x,$y@$z');
            continue;
          }
          final d = (a[k] - b[k]).abs();
          if (d > peak) peak = d;
        }
        jumps['$x,$y@$z'] = peak;
      }
      for (final z in [1.985294, 2.371324, 4.963235]) {
        final ref = await draw(z, 4, FilterQuality.low);
        final low = await draw(z, 1, FilterQuality.low);
        final actual = await draw(z, 1, null);
        final errors = [0.0, 0.0];
        for (var y = 0; y < side; y++) {
          for (var x = 0; x < side; x++) {
            final k = 4 * (y * side + x);
            for (var c = 0; c < 3; c++) {
              var total = 0;
              for (var j = 0; j < 4; j++) {
                for (var i = 0; i < 4; i++) {
                  total += ref[((4 * y + j) * 4 * side + 4 * x + i) * 4 + c];
                }
              }
              errors[0] += (low[k + c] - total / 16).abs();
              errors[1] += (actual[k + c] - total / 16).abs();
            }
          }
        }
        samples['$x,$y@$z'] = [for (final e in errors) e / (side * side * 3)];
        if (z < 3) {
          expect(errors.last, lessThan(errors.first), reason: '$x,$y@$z');
        } else {
          expect(
            errors.last,
            lessThanOrEqualTo(errors.first),
            reason: '$x,$y@$z',
          );
        }
      }
    }

    File('$out/jumps.json').writeAsStringSync(jsonEncode(jumps));
    for (final entry in jumps.entries) {
      expect(entry.value, lessThanOrEqualTo(2), reason: entry.key);
    }
    File('$out/sampling.json').writeAsStringSync(jsonEncode(samples));
    final report = <String, Object>{};
    Future<void> check(String key, Size size, int dpr, double? zoom) async {
      final w = (size.width * dpr).round(), h = (size.height * dpr).round();
      Float64List? camera;
      final windows = <String, Rect>{};
      late Map<String, Offset> joints;
      Future<Uint32List> render(String mode) async {
        final rec = PictureRecorder();
        final c = Canvas(rec);
        if (mode == 'runtime-detail') {
          if (camera != null) c.transform(camera!);
          art.drawReadingTree(c);
        } else if (mode == 'source-detail') {
          if (camera != null) c.transform(camera!);
          c.saveLayer(Offset.zero & art.canvas, Paint());
          drawSource(c);
          c.restore();
        } else if (mode != 'master' && mode != 'layers') {
          c.scale(dpr.toDouble());
          if (mode == 'parchment') {
            art.drawParchment(c, size, dpr.toDouble());
          } else if (!mode.startsWith('transparent')) {
            c.drawColor(const Color(0xfff5ead0), BlendMode.src);
          }
          final paths = <String, Path>{};
          final seats = art.drawReading(
            c,
            size,
            drawCurrentTree: switch (mode) {
              'transparent-support' => (
                age: 1.0,
                ports: const <String, Offset>{},
                draw: (Canvas _) {},
              ),
              'control' || 'transparent-control' => (
                age: 1.0,
                ports: const <String, Offset>{},
                draw: (Canvas c) => drawSource(c, null, true),
              ),
              'direct' || 'transparent-direct' => (
                age: 1.0,
                ports: const <String, Offset>{},
                draw: drawSource,
              ),
              _ => null,
            },
            overview: zoom!,
            chapterPort: canopy.port(9),
            showDetail:
                mode == 'scene' ||
                mode == 'transparent-scene' ||
                mode == 'parchment',
            paperPaths: paths,
            activePlaques: {'chapter-b', 'section-b'},
            titles: {
              'chapter-a': '第九章',
              'chapter-b': '第十章',
              'section-a': '第一节',
              'section-b': '第二节',
            },
            drawBehindTree: (c) {
              camera ??= c.getTransform();
              expect(c.getTransform(), camera);
            },
            drawBranches: (c, ports, matrix) => twigs.drawSupports(
              c,
              joints = ports,
              active: const {'chapter-b', 'section-b'},
              pixel: 1 / matrix[0],
              upperRoot: canopy.port(8),
              lowerRoot: canopy.port(9),
            ),
          );
          if (mode == 'parchment' || mode == 'transparent-support') {
            for (final entry in paths.entries) {
              windows[entry.key] = entry.value.getBounds();
            }
          }
          expect(seats, hasLength(4));
          if (zoom == 0 && size.width == 900) {
            final gap =
                seats['section-b']!.frame.left -
                seats['chapter-b']!.frame.right;
            expect(gap, greaterThan(300), reason: '宽屏托枝应利用两侧留白');
          }
          if (mode == 'scene' && zoom == 0 && dpr == 3) {
            // 独立导出真实命中区域，供纸面变化越界检查使用。
            final mask = PictureRecorder();
            final surface = Canvas(mask)..scale(dpr.toDouble());
            for (final path in paths.values) {
              surface.drawPath(path, Paint()..color = const Color(0xffffffff));
            }
            final picture = mask.endRecording();
            final image = await picture.toImage(w, h);
            picture.dispose();
            final bytes = await image.toByteData(format: ImageByteFormat.png);
            image.dispose();
            await File(
              '$out/$key-paper.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
          }
          for (final e in seats.entries) {
            expect(paths[e.key]!.contains(e.value.paper.center), isTrue);
            for (final other in seats.entries) {
              if (other.key != e.key) {
                expect(other.value.frame.overlaps(e.value.paper), isFalse);
              }
            }
            if (zoom == 0) {
              expect(e.value.frame.left, greaterThanOrEqualTo(-.01));
              expect(e.value.frame.right, lessThanOrEqualTo(size.width + .01));
              expect(e.value.paper.height, greaterThanOrEqualTo(120));
              expect(e.value.fontSize, greaterThanOrEqualTo(18));
              expect(e.value.frame.top, greaterThanOrEqualTo(63.99));
              expect(
                e.value.frame.bottom,
                lessThanOrEqualTo(size.height - 63.99),
              );
            }
          }
        } else {
          if (camera != null) c.transform(camera!);
          if (mode == 'master') {
            c.drawImage(
              master,
              Offset.zero,
              Paint()
                ..filterQuality = camera == null
                    ? FilterQuality.none
                    : FilterQuality.high,
            );
          } else {
            art.draw(c, includePlaques: false);
          }
        }
        final pic = rec.endRecording();
        final img = await pic.toImage(w, h);
        pic.dispose();
        final data = (await img.toByteData())!.buffer.asUint32List();
        if (dpr == 3 || zoom == null) {
          final png = await img.toByteData(format: ImageByteFormat.png);
          await File(
            '$out/$key-$mode.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        }
        if (mode == 'transparent-scene' && key == '900-3x-near') {
          // 同投影单画托枝，区分素材本身的低透明度边缘和框尾额外残留。
          final branch = PictureRecorder();
          twigs.drawSupports(
            Canvas(branch)..transform(camera!),
            joints,
            active: const {'chapter-b', 'section-b'},
            pixel: 1 / camera![0],
            upperRoot: canopy.port(8),
            lowerRoot: canopy.port(9),
          );
          final picture = branch.endRecording();
          final wood = await picture.toImage(w, h);
          picture.dispose();
          final pixels = (await wood.toByteData())!.buffer.asUint32List();
          wood.dispose();
          // 上节抬升后框尾与树肩重叠。隔离树体，保留同帧四牌与托枝，沿纸窗中心移动检测区。
          final upper = await render('transparent-support');
          final topA = (windows['section-a']!.center.dy * dpr + 231).round();
          for (final (left, top, layer) in [
            (2000, topA, upper),
            (2025, 2256, data),
          ]) {
            for (var x = left; x < left + 12; x++) {
              expect(data[(top - 18) * w + x] >> 24, greaterThanOrEqualTo(200));
              expect(
                layer[(top - 18) * w + x] >> 24,
                greaterThanOrEqualTo(200),
                reason: '$x,$top',
              );
              for (var y = top; y < top + 5; y++) {
                expect(
                  layer[y * w + x] >> 24,
                  pixels[y * w + x] >> 24,
                  reason: '托枝下方残留 $x,$y',
                );
              }
            }
          }
        }
        img.dispose();
        return data;
      }

      var alphaChanges = 0, maxAlpha = 0, crossings = 0, maxColor = 0;
      Future<int> differences(String a, String b) async {
        final first = await render(a), second = await render(b);
        // 对照同一帧关闭补绘后的主干，逐行排查高清页之间的空带。
        if (a == 'scene' && zoom == 0 && dpr == 3) {
          final m = camera!;
          final left = (m[0] * 470 + m[12]).ceil();
          final right = (m[0] * 545 + m[12]).floor();
          final bottom = (m[5] * 818 + m[13]).floor();
          for (var y = (m[5] * 790 + m[13]).ceil(); y < bottom; y++) {
            var textured = 0;
            for (var x = left; x < right; x++) {
              final i = y * w + x;
              final green = (first[i] >> 8) & 255;
              if ((green - ((second[i] >> 8) & 255)).abs() > 2) textured++;
            }
            expect(textured, greaterThan(0), reason: '$key 主干缺纹行 $y');
          }
        }
        var count = 0;
        for (var i = 0; i < first.length; i++) {
          if (first[i] == second[i]) continue;
          count++;
          if (a == 'scene') {
            for (var shift = 0; shift < 24; shift += 8) {
              final error =
                  (((first[i] >> shift) & 255) - ((second[i] >> shift) & 255))
                      .abs();
              if (error > maxColor) maxColor = error;
            }
          }
          if (a == 'transparent-scene' &&
              (first[i] >> 24) != (second[i] >> 24)) {
            final a8 = first[i] >> 24, b8 = second[i] >> 24;
            final error = (a8 - b8).abs();
            if (error > maxAlpha) maxAlpha = error;
            if ((a8 >= 128) != (b8 >= 128)) crossings++;
            alphaChanges++;
          }
        }
        return count;
      }

      final detail = zoom == null ? 0 : await differences('scene', 'base');
      if (zoom != null) {
        await differences('transparent-scene', 'transparent-base');
      }
      if (zoom != null && dpr == 3) {
        final pixels = await render('parchment');
        if (key == '430-3x-near') {
          // 批准图下章纸面 (120,900)、(173,900) 的 9×9 均值，避开字和亮边。
          final paper = windows['chapter-b']!;
          for (final side in [.18, .82]) {
            final x = ((paper.left + paper.width * side) * dpr).round();
            final y = (paper.center.dy * dpr).round();
            for (var channel = 0; channel < 3; channel++) {
              var total = 0;
              for (var j = y - 4; j <= y + 4; j++) {
                for (var i = x - 4; i <= x + 4; i++) {
                  total += (pixels[j * w + i] >> (channel * 8)) & 255;
                }
              }
              expect(
                total / 81,
                closeTo([203, 163, 113][channel], 12),
                reason: '下章纸窗 $side 通道 $channel',
              );
            }
          }
        }
        for (var y = 0; y < h; y++) {
          for (var x = w - 3; x < w; x++) {
            expect(pixels[y * w + x] >> 24, 255);
          }
        }
        if (zoom == 1) {
          expect(pixels[0], isNot(pixels[w - 1]));
          expect(pixels[w - 1], isNot(0xffd0eaf5));
        }
      }
      final rest = await differences('master', 'layers');
      if (key == '430-3x-near') {
        final frame = await render('base'), wood = await render('master');
        final m = camera!;
        int peak(int x) {
          var value = 0;
          for (var y = 1120; y <= 1136; y++) {
            final i =
                (y * m[5] + m[13]).round() * w + (x * m[0] + m[12]).round();
            expect(wood[i] >> 24, greaterThanOrEqualTo(248));
            final red = (frame[i] & 255) - (wood[i] & 255);
            if (red > value) value = red;
          }
          return value;
        }

        // 根颈实木处接头渐入，往框身方向保留原画金纹。
        expect(peak(588), lessThan(64));
        expect(peak(610), greaterThan(160));
      }
      // 第十章四牌使用相同挂点、托枝和纸窗，只有树体改由原页直绘。
      if (zoom == 0 && dpr == 3) {
        await render('direct');
        await render('transparent-direct');
        if (isolateSampling) {
          await render('control');
          await render('transparent-control');
        }
      }
      final sameSource = zoom == null || zoom == 0 && dpr == 3
          ? await differences('source-detail', 'runtime-detail')
          : null;
      report[key] = {
        'sameSource': ?sameSource,
        'size': [w, h],
        'matrix': camera,
        'rest': rest,
        'detail': detail,
        'alphaChanges': alphaChanges,
        'maxAlpha': maxAlpha,
        'maxColor': maxColor,
        'crossings': crossings,
      };
      File('$out/report.json').writeAsStringSync(jsonEncode(report));
      if (sameSource != null) expect(sameSource, 0, reason: key);
      expect(rest, 0, reason: key);
      // 原位逐像素零差；另查近景开关补绘后的量化差与明显改色。
      expect(maxAlpha, lessThanOrEqualTo(1), reason: key);
      expect(maxColor, lessThanOrEqualTo(32), reason: key);
      expect(detail, zoom == 0 ? greaterThan(0) : equals(0), reason: key);
    }

    await check('native', art.canvas, 1, null);
    for (final size in [
      const Size(360, 800),
      const Size(430, 932),
      const Size(900, 1280),
    ]) {
      for (final dpr in [1, 3]) {
        for (final zoom in [0.0, 1.0]) {
          await check(
            '${size.width.toInt()}-${dpr}x-${zoom == 0 ? "near" : "overview"}',
            size,
            dpr,
            zoom,
          );
        }
      }
    }
    // 上三行保留四牌画面。下四行用同镜头裸树核对被章框遮住的高清纹理。
    final recorder = PictureRecorder();
    final detailBoard = Canvas(recorder);
    final matrix = (report['430-3x-near'] as Map)['matrix'] as Float64List;
    var rows = 0;
    for (final (modes, centers) in const [
      (
        ['base', 'scene'],
        [Offset(544, 665), Offset(540, 1130), Offset(353, 1200)],
      ),
      (
        ['master', 'source-detail'],
        [
          Offset(380, 520),
          Offset(640, 530),
          Offset(505, 802),
          Offset(650, 786),
        ],
      ),
    ]) {
      for (final (col, mode) in modes.indexed) {
        final codec = await instantiateImageCodec(
          await File('$out/430-3x-near-$mode.png').readAsBytes(),
        );
        final frame = (await codec.getNextFrame()).image;
        codec.dispose();
        for (final (row, point) in centers.indexed) {
          final x = (point.dx * matrix[0] + matrix[12]).roundToDouble();
          final y = (point.dy * matrix[5] + matrix[13]).roundToDouble();
          final crop = Rect.fromLTWH(x - 160, y - 120, 320, 240);
          final bounds = Rect.fromLTWH(
            0,
            0,
            frame.width.toDouble(),
            frame.height.toDouble(),
          );
          expect(crop.intersect(bounds), crop, reason: point.toString());
          detailBoard.drawImageRect(
            frame,
            crop,
            Rect.fromLTWH(col * 320.0, (rows + row) * 240.0, 320, 240),
            Paint()..filterQuality = FilterQuality.none,
          );
        }
        frame.dispose();
      }
      rows += centers.length;
    }
    final crops = recorder.endRecording();
    final proof = await crops.toImage(640, rows * 240);
    crops.dispose();
    final png = await proof.toByteData(format: ImageByteFormat.png);
    proof.dispose();
    File('$out/wood-review.png').writeAsBytesSync(png!.buffer.asUint8List());
    // 同一块画布核对批准参考与本次实绘。仅供观察，像素验收使用前面的原尺寸数据。
    const refs = 'assets/source/magic_tree/references';
    final review = PictureRecorder();
    final board = Canvas(review)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    Future<void> panel(String path, Rect target) async {
      final codec = await instantiateImageCodec(await File(path).readAsBytes());
      final img = (await codec.getNextFrame()).image;
      codec.dispose();
      final size = Size(img.width.toDouble(), img.height.toDouble());
      final scale = (target.width / size.width).clamp(
        0.0,
        target.height / size.height,
      );
      board.drawImageRect(
        img,
        Offset.zero & size,
        Rect.fromCenter(
          center: target.center,
          width: size.width * scale,
          height: size.height * scale,
        ),
        Paint()..filterQuality = FilterQuality.high,
      );
      img.dispose();
    }

    await panel('$refs/树形正视图.png', const Rect.fromLTWH(0, 0, 470, 630));
    await panel(
      '$out/native-layers.png',
      const Rect.fromLTWH(0, 640, 470, 630),
    );
    await panel('$refs/章节目枝直接承托效果图.png', const Rect.fromLTWH(480, 0, 620, 630));
    await panel(
      '$out/430-3x-overview-parchment.png',
      const Rect.fromLTWH(480, 640, 620, 630),
    );
    await panel(
      '$out/430-3x-near-parchment.png',
      const Rect.fromLTWH(1110, 0, 590, 1270),
    );
    final picture = review.endRecording();
    final image = await picture.toImage(1700, 1270);
    picture.dispose();
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    File(
      '$out/reference-review.png',
    ).writeAsBytesSync(bytes!.buffer.asUint8List());
  }, timeout: const Timeout(Duration(minutes: 3)));
}
