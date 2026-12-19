import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_canopy.dart';
import 'fidelity_growth.dart';
import 'fidelity_twigs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('隔离实绘全部深层挂点，验证父链、实体纹理及阅读窗口提交', () async {
    const root = 'assets/source/magic_tree/fidelity_v1';
    final layout = jsonDecode(
      await File('$root/art_layout.json').readAsString(),
    );
    final tree = FidelityCanopy(layout['matureChapterAddress']);
    final source = layout['matureReferenceVisibleLayers']['sourceId'];
    final codec = await instantiateImageCodec(
      await File('$root/raw/$source.png').readAsBytes(),
    );
    final page = (await codec.getNextFrame()).image;
    codec.dispose();
    addTearDown(page.dispose);
    final supportCodec = await instantiateImageCodec(
      await File('$root/raw/plaque-support-sheet-v1.png').readAsBytes(),
    );
    final support = (await supportCodec.getNextFrame()).image;
    supportCodec.dispose();
    addTearDown(support.dispose);
    final matched = await FidelityTwigs.branchBark(page, support);
    addTearDown(matched.dispose);
    final original = (await support.toByteData())!.buffer.asUint8List();
    final current = (await matched.toByteData())!.buffer.asUint8List();
    expect((matched.width, matched.height), (support.width, support.height));
    var changes = 0;
    for (var k = 0; k < original.length; k += 4) {
      if (original[k + 3] != current[k + 3]) fail('托枝透明度变化 ${k ~/ 4}');
      final r = original[k], g = original[k + 1], b = original[k + 2];
      if (r == current[k] && g == current[k + 1] && b == current[k + 2]) {
        continue;
      }
      final x = k ~/ 4 % support.width, y = k ~/ 4 ~/ support.width;
      if (x < 1450 || x >= 2070 || y >= 386 || original[k + 3] < 248) {
        fail('木纹越界 $x,$y');
      }
      if (r >= 180 && g >= 105 && r - b >= 85 && g - b >= 40) {
        fail('金纹变化 $x,$y');
      }
      changes++;
    }
    expect(changes, greaterThan(5000));
    final joined = FidelityTwigs(tree, page, supportSheet: support);
    addTearDown(joined.disposeSupports);
    await joined.prepareSupports();
    final candidate = FidelityTwigs(tree, page, supportSheet: matched);
    addTearDown(candidate.disposeSupports);
    await candidate.prepareSupports();
    Future<List<int>> renderSupport(
      Set<String> active,
      double growth,
      double pixel, {
      bool upper = false,
      bool paired = false,
    }) async {
      final rec = PictureRecorder();
      candidate.drawSupports(
        Canvas(rec),
        upper
            ? const {'chapter-b': Offset(25, 171), 'section-a': Offset(244, 30)}
            : const {
                'chapter-b': Offset(25, 70),
                'section-b': Offset(244, 171),
              },
        upperRoot: paired ? const Offset(25, 30) : null,
        active: active,
        pixel: pixel,
        progress: {upper ? 'section-a' : 'section-b': growth},
      );
      final pic = rec.endRecording();
      final img = await pic.toImage(280, 210);
      pic.dispose();
      final bytes = (await img.toByteData())!.buffer.asUint8List();
      img.dispose();
      return bytes;
    }

    // 枝长投影约 521 像素，展宽后的横截面需要原图采样。
    expect(
      await renderSupport({}, 1, .5, upper: true),
      await renderSupport({}, 1, .1, upper: true),
    );
    for (final (growth, pixel) in [
      (.35, 1.0),
      (1.0, 1.0),
      (1.0, .5),
      (1.0, .25),
      (1.0, .15),
      (1.0, .1),
    ]) {
      final single = await renderSupport({}, growth, pixel, upper: true);
      final pair = await renderSupport(
        {},
        growth,
        pixel,
        upper: true,
        paired: true,
      );
      expect(single.length, pair.length);
      var solid = 0;
      for (var i = 3; i < single.length; i += 4) {
        if (single[i] != pair[i]) fail('上节托枝轮廓随章数改变 ${i ~/ 4}');
        if (single[i] >= 200) solid++;
      }
      expect(solid, greaterThan(100));
      final before = await renderSupport({}, growth, pixel);
      final after = await renderSupport({'section-b'}, growth, pixel);
      expect(await renderSupport({'section-a'}, growth, pixel), before);
      var warm = 0;
      for (var i = 0; i < before.length; i += 4) {
        if (before[i + 3] != after[i + 3]) {
          fail('光纹改变托枝透明度 $i ${before[i + 3]} ${after[i + 3]}');
        }
        if (after[i] - before[i] > 20 && after[i + 1] > before[i + 1]) warm++;
      }
      expect(warm, greaterThan(100));
    }
    Future<void> compareSampling(FidelityTwigs branch, Image texture) async {
      // 同一托枝八倍实绘后对每格取面积均值，排除透明边，只量木纹缩小误差。
      // 第十章下节按 430 宽三倍密度的实测投影，分别截取梢端、根部和中段。
      for (final (start, endPoint, zoom, origin) in const [
        (Offset(25, 70), Offset(244, 171), 1.0, Offset.zero),
        (Offset.zero, Offset(146.7, 577.3), 2.371323585510254, Offset(48, 505)),
        (Offset.zero, Offset(146.7, 577.3), 2.371323585510254, Offset(-40, 5)),
        (Offset.zero, Offset(146.7, 577.3), 2.371323585510254, Offset(0, 310)),
      ]) {
        final long = zoom > 1;
        Future<List<int>> pixelsAt(int scale) async {
          final recorder = PictureRecorder();
          final canvas = Canvas(recorder)..scale(scale * zoom);
          canvas.translate(-origin.dx, -origin.dy);
          if (scale == 1) {
            branch.drawSupports(canvas, {
              'chapter-b': start,
              'section-b': endPoint,
            }, pixel: 1 / zoom);
          } else {
            branch
                .supportMesh(start, endPoint, 1, left: false)
                .draw(canvas, texture);
          }
          final pic = recorder.endRecording();
          final img = await pic.toImage(280 * scale, 210 * scale);
          pic.dispose();
          final bytes = (await img.toByteData())!.buffer.asUint8List();
          img.dispose();
          return bytes;
        }

        final direct = await pixelsAt(1), reference = await pixelsAt(8);
        var samples = 0, error = 0.0;
        for (var i = 0; i < 280 * 210; i++) {
          if (direct[i * 4 + 3] < 248) continue;
          final sum = [0, 0, 0];
          var opaque = true;
          for (var y = 0; y < 8; y++) {
            for (var x = 0; x < 8; x++) {
              final k = 4 * ((i ~/ 280 * 8 + y) * 280 * 8 + i % 280 * 8 + x);
              if (reference[k + 3] < 248) opaque = false;
              for (var c = 0; c < 3; c++) {
                sum[c] += reference[k + c];
              }
            }
          }
          if (!opaque) continue;
          for (var c = 0; c < 3; c++) {
            error += (direct[4 * i + c] - sum[c] / 64).abs();
          }
          samples++;
        }
        expect(samples, greaterThan(500));
        expect(
          error / (3 * samples),
          lessThan(long ? 2 : 6),
          reason: '托枝 $origin 缩小后木纹偏离面积均值，共 $samples 点',
        );
      }
    }

    await compareSampling(joined, support);
    await compareSampling(candidate, matched);
    // 实绘第十章的下节牌向右下落，接框末段应沿木框底缘向右上扬。
    for (final end in [
      const Offset(127.7, 566.3),
      const Offset(186.6, 567),
      const Offset(151, 491),
    ]) {
      final mesh = joined.supportMesh(
        Offset.zero,
        end,
        1,
        left: false,
        lowerSection: true,
      );
      final rows = mesh.uv.indexWhere((point) => point.dx > 0);
      Offset axis(int i) => Offset.lerp(
        mesh.positions[(i + 1) * rows],
        mesh.positions[(i + 2) * rows - 1],
        (287 - 199 * i / 32) / 386,
      )!;
      expect((axis(0) - Offset.zero).distance, lessThan(.001));
      expect((axis(32) - end).distance, lessThan(.001));
      final heart = mesh.uv.indexOf(const Offset(2080, 88));
      expect(heart, greaterThanOrEqualTo(0));
      expect((mesh.positions[heart] - end).distance, lessThan(.001));
      expect(axis(31).dy, greaterThan(end.dy));
      expect(axis(31).dx, lessThan(end.dx));
    }
    for (var i = 1; i < 100; i++) {
      final end = Offset(i.toDouble(), 100.0 - i);
      final mesh = joined.supportMesh(
        Offset.zero,
        end,
        1,
        left: false,
        lowerSection: true,
      );
      expect(minArea(mesh, mesh), greaterThan(0), reason: '下节托枝 $end');
    }
    // 对比同一水平枝轴的实体截面，两端仍按原稿接入，承重段展宽。
    for (final upper in [false, true]) {
      final mesh = joined.supportMesh(
        Offset.zero,
        const Offset(240, 0),
        1,
        left: false,
        upperSection: upper,
        lowerSection: !upper,
      );
      final rows = mesh.uv.indexWhere((point) => point.dx > 0);
      for (final cut in [0, 12, 32]) {
        final start = (cut + 1) * rows;
        final span =
            (mesh.positions[start + rows - 1] - mesh.positions[start]).distance;
        final ratio = span / (240 * 386 / 1995);
        expect(ratio, cut == 12 ? greaterThanOrEqualTo(1.5) : closeTo(1, .001));
      }
    }
    // 中龄双章使用原来的木轴；向粗框尾逐段展宽，不能再以细线接入框底。
    for (final lower in [false, true]) {
      const end = Offset(-200, -40);
      final original = joined.supportMesh(
        Offset.zero,
        end,
        1,
        left: true,
        lowerChapter: lower,
      );
      final growing = joined.supportMesh(
        Offset.zero,
        end,
        1,
        left: true,
        lowerChapter: lower,
        growingChapter: 1,
      );
      for (final cut in [0, 16, 32]) {
        final i = 2 * (cut + 1);
        final axis = (287 - 199 * cut / 32) / 386;
        final before = original.positions, after = growing.positions;
        final center = Offset.lerp(before[i], before[i + 1], axis)!;
        expect(
          (Offset.lerp(after[i], after[i + 1], axis)! - center).distance,
          lessThan(.001),
        );
        final ratio =
            (after[i + 1] - after[i]).distance /
            (before[i + 1] - before[i]).distance;
        expect(ratio, closeTo(1 + cut / 32, .001));
      }
    }
    // 在每个网格单元中点，对角线插值应接近相邻截面的中点，避免木纹被扯出锯齿。
    final upper = joined.supportMesh(
      Offset.zero,
      const Offset(120, 420),
      1,
      left: false,
      upperSection: true,
    );
    var skew = 0.0;
    final xy = upper.positions, triangles = upper.indices;
    for (var i = 0; i < triangles.length; i += 6) {
      final a = xy[triangles[i]], b = xy[triangles[i + 1]];
      final c = xy[triangles[i + 2]], d = xy[triangles[i + 5]];
      final error = (a + c - b - d).distance / 4;
      if (error > skew) skew = error;
    }
    expect(skew, lessThan(.5), reason: '上节接枝对角线偏移');
    // 第十章实测地址。原稿 x=2080 的木心截面有 47 个实体像素。
    double tipWidth(bool lower) {
      final xy = joined
          .supportMesh(
            const Offset(456, 558),
            const Offset(385, 1031.7),
            1,
            left: true,
            chapterBend: 1,
            lowerChapter: lower,
          )
          .positions;
      if (lower) {
        // 渐隐区结束截面的木心不得远离接点。
        final joint = Offset.lerp(xy[66], xy[67], 88 / 386)!;
        final tail = Offset.lerp(xy[68], xy[69], (88 - 199 * 12 / 1995) / 386)!;
        expect((tail - joint).distance, lessThan(6));
      }
      return (xy[67] - xy[66]).distance * 47 / 386;
    }

    expect(tipWidth(true), greaterThanOrEqualTo(tipWidth(false) * 1.5));
    // 揭开余梢时不能先到终点再原地换纹理。
    var previous = 0.0;
    for (final growth in [.96, .97, .98, .99, 1.0]) {
      const end = Offset(385, 1031.7);
      final mesh = joined.supportMesh(
        const Offset(456, 558),
        end,
        growth,
        left: true,
        chapterBend: 1,
        lowerChapter: true,
      );
      final axis = 88 - 199 * (mesh.uv.last.dx - 2080) / 1995;
      final tail = Offset.lerp(
        mesh.positions[mesh.positions.length - 2],
        mesh.positions.last,
        axis / 386,
      )!;
      final distance = (tail - end).distance;
      expect(distance, greaterThan(previous));
      previous = distance;
    }
    // 高位章节补偿地线时，接枝有可能从上向下进入框尾。
    for (final end in const [
      Offset(-120, -470),
      Offset(32, -174),
      Offset(-153, 318),
      Offset(90, 100),
      Offset(-80, 0),
      Offset(-4, -346),
      Offset(0, 69),
      Offset(0, 450),
      Offset(-118, 784),
    ]) {
      for (final growth in [.01, .25, .5, .75, .96, .99, 1.0]) {
        for (final blend in [0.0, .5, 1.0]) {
          for (final lower in [false, true]) {
            final mesh = joined.supportMesh(
              Offset.zero,
              end,
              growth,
              left: true,
              lowerChapter: lower,
              chapterBend: blend,
            );
            if (growth == 1) {
              final xy = mesh.positions;
              expect(
                Offset.lerp(xy[2], xy[3], 287 / 386)!.distance,
                lessThan(.001),
              );
              final tip = Offset.lerp(xy[66], xy[67], 88 / 386)!;
              expect((tip - end).distance, lessThan(.001));
            }
            expect(
              minArea(mesh, mesh),
              greaterThan(0),
              reason: '$end $growth $blend $lower',
            );
          }
        }
      }
    }

    for (final (slot, end) in [
      ('chapter-b', const Offset(240, 149)),
      ('chapter-b', const Offset(240, 530)),
      ('chapter-b', const Offset(122, 864)),
      ('chapter-a', const Offset(214, 65)),
      ('section-a', const Offset(306, 190)),
      ('section-b', const Offset(293, 537)),
      ('section-a', const Offset(330, 620)),
      ('section-b', const Offset(242, 620)),
    ]) {
      final lower = slot == 'chapter-b';
      final neck = Offset(240, lower ? 80 : 560);
      final height = lower ? 960 : 640;
      for (final growth in [.01, .25, .5, .75, .96, .99, 1.0]) {
        final mesh = joined.supportMesh(
          neck,
          end,
          growth,
          left: slot.startsWith('chapter-'),
          lowerChapter: lower,
          chapterBend: lower ? 1 : 0,
          upperSection: slot == 'section-a',
          lowerSection: slot == 'section-b',
        );
        expect(minArea(mesh, mesh), greaterThan(0));
        expect(mesh.uv.last.dx, closeTo(2172 * growth, .001));
      }
      final rec = PictureRecorder();
      joined.drawSupports(
        Canvas(rec),
        {if (!lower) 'chapter-b': neck, slot: end},
        upperRoot: neck,
        lowerRoot: lower ? neck : null,
      );
      final pic = rec.endRecording();
      final img = await pic.toImage(520, height);
      pic.dispose();
      final pixels = (await img.toByteData())!;
      img.dispose();
      // 竖直下章 450 单位长，12 个源像素投影为 2.71，第四行开始应完全透明。
      if (lower && end == const Offset(240, 530)) {
        var peak = 0;
        for (var i = 4 * 534 * 520 + 3; i < pixels.lengthInBytes; i += 4) {
          final alpha = pixels.getUint8(i);
          if (alpha > peak) peak = alpha;
        }
        expect(peak, 0);
      }
      // 不画树干和章框，沿四邻域检查木纹实体能否从根颈走到梢端。
      int at(Offset p) => p.dy.round() * 520 + p.dx.round();
      final queue = <int>[at(neck)];
      final seen = <int>{queue.first};
      expect(pixels.getUint8(4 * queue.first + 3), greaterThanOrEqualTo(128));
      for (var i = 0; i < queue.length; i++) {
        final p = queue[i];
        for (final q in [p - 1, p + 1, p - 520, p + 520]) {
          if (q < 0 || q >= 520 * height || (q % 520 - p % 520).abs() > 1) {
            continue;
          }
          if (pixels.getUint8(4 * q + 3) >= 128 && seen.add(q)) queue.add(q);
        }
      }
      expect(seen.contains(at(end)), isTrue, reason: slot);
    }
    final twigs = FidelityTwigs(tree, page);
    expect(twigs.chain(10), isEmpty);
    expect(twigs.chain(999), hasLength(4));
    final edgeRecorder = PictureRecorder();
    final edge = Canvas(edgeRecorder)
      ..translate(80, 80)
      ..scale(2);
    final hit = tree.port(33);
    edge.translate(-hit.dx, -hit.dy);
    twigs.draw(edge, [33], extent: 34);
    final edgePicture = edgeRecorder.endRecording();
    final edgeFrame = await edgePicture.toImage(160, 160);
    edgePicture.dispose();
    final edgePixels = (await edgeFrame.toByteData())!;
    edgeFrame.dispose();
    var softened = 0;
    for (var j = 3; j < edgePixels.lengthInBytes; j += 4) {
      final a = edgePixels.getUint8(j);
      if (a > 10 && a < 230) softened++;
    }
    expect(softened, greaterThan(30), reason: '细枝应有抗锯齿边缘');
    final sheet = PictureRecorder();
    final canvas = Canvas(sheet);
    final reports = <Map<String, num>>[];
    for (var i = 15; i < 1000; i++) {
      final branch = tree.branch(i);
      expect(twigs.mesh(i, 0), isNull);
      for (final g in [.25, .5, .75, 1.0]) {
        final mesh = twigs.mesh(i, g)!;
        expect(minArea(mesh, mesh), greaterThan(0), reason: '索引 $i 生长 $g');
        final base = (mesh.positions[0] + mesh.positions[1]) / 2;
        expect((base - tree.port(branch.parent!)).distance, lessThan(.001));
        final center = (mesh.positions[16] + mesh.positions[17]) / 2;
        expect((center - branch.portAt(g)).distance, lessThan(.001));
        if (g == 1) {
          final origin = Offset((i % 32) * 32.0, (i ~/ 32) * 32.0);
          canvas.save();
          canvas.clipRect(origin & const Size.square(32));
          canvas.translate(origin.dx + 16, origin.dy + 16);
          canvas.scale(12);
          canvas.translate(-center.dx, -center.dy);
          twigs.drawBranch(canvas, mesh);
          canvas.restore();
        }
      }
    }
    final picture = sheet.endRecording();
    final image = await picture.toImage(1024, 1024);
    picture.dispose();
    final pixels = (await image.toByteData())!;
    for (var i = 15; i < 1000; i++) {
      final index = (i ~/ 32 * 32 + 16) * 1024 + i % 32 * 32 + 16;
      final alpha = pixels.getUint8(index * 4 + 3);
      reports.add({'index': i, 'alpha': alpha});
      expect(alpha, greaterThanOrEqualTo(240), reason: '独立木质点 $i');
    }
    image.dispose();
    final out = Directory('build/qa/current-assets')
      ..createSync(recursive: true);
    await File(
      '${out.path}/twig-ports.json',
    ).writeAsString(jsonEncode(reports));
    final rec = PictureRecorder();
    final compare = Canvas(rec)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    for (final dx in [0.0, 544.0]) {
      compare.save();
      compare.translate(dx, 0);
      compare.scale(.5);
      if (dx != 0) twigs.draw(compare, [24, 33, 63, 97], extent: 1000);
      compare.drawImage(
        page,
        Offset.zero,
        Paint()..filterQuality = FilterQuality.high,
      );
      compare.restore();
    }
    final detail = PictureRecorder();
    final lens = Canvas(detail)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    for (var n = 0; n <= 4; n++) {
      final g = n / 4;
      lens.save();
      lens.clipRect(Rect.fromLTWH(n * 320.0, 0, 320, 320));
      lens.translate(n * 320.0 + 160, 160);
      lens.scale(2);
      final focus = tree.port(33);
      lens.translate(-focus.dx, -focus.dy);
      final drawn = twigs.draw(lens, [33, 33, 999], extent: 33 + g);
      if (n == 0) {
        // 目标枝尚未长出时，已有母枝仍应存在，未来窗口 999 不得提前提交。
        expect(drawn.keys.toSet(), twigs.chain(33).skip(1).toSet());
        expect(drawn.containsKey(33), isFalse);
      } else {
        expect(drawn.keys.toSet(), twigs.chain(33).toSet());
        expect(drawn[33], tree.branch(33).portAt(g));
      }
      lens.drawImage(
        page,
        Offset.zero,
        Paint()..filterQuality = FilterQuality.high,
      );
      lens.restore();
    }
    final detailPic = detail.endRecording();
    final tiles = await detailPic.toImage(1600, 320);
    detailPic.dispose();
    final close = await tiles.toByteData(format: ImageByteFormat.png);
    tiles.dispose();
    await File(
      '${out.path}/twig-detail.png',
    ).writeAsBytes(close!.buffer.asUint8List());
    final pair = rec.endRecording();
    final frames = await pair.toImage(1088, 723);
    pair.dispose();
    final png = await frames.toByteData(format: ImageByteFormat.png);
    frames.dispose();
    await File(
      '${out.path}/twig-compare.png',
    ).writeAsBytes(png!.buffer.asUint8List());
  });
}
