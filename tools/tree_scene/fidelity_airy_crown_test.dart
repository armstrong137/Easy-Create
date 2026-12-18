import 'dart:io';
import 'dart:convert';
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const root =
      'build/qa/fidelity-execution-baseline/paired-review/project/tree_fidelity_candidate';
  test('疏枝纹理在屏外而遮挡仍可见时保留该层', () async {
    const file = '$root/tree_airy.json';
    final scene = jsonDecode(await File(file).readAsString());
    final right = (scene['readingDetail'] as List).singleWhere(
      (p) => p['id'] == 'mature-right-airy-v1',
    );
    right['rect'] = [820, 335, 266, 266];
    final loaded = <String>[];
    final asset = await IllustratedArtAsset.load(
      file,
      readingViewport: const Size(360, 744),
      loadReadingDetail: true,
      read: (path) async {
        if (path == file) {
          return ByteData.sublistView(utf8.encode(jsonEncode(scene)));
        }
        loaded.add(path);
        return ByteData.sublistView(await File(path).readAsBytes());
      },
    );
    addTearDown(asset.dispose);
    expect(loaded, contains('$root/mature-right-airy-v1.png'));
  });
  test('横屏移向冠层时预载沿途高清纹理', () async {
    Future<Set<String>> pages(Rect? bounds) async {
      final loaded = <String>{};
      final art = await IllustratedArtAsset.load(
        '$root/tree_soil.json',
        readingViewport: const Size(756, 369),
        loadReadingDetail: true,
        cameraBounds: bounds,
        read: (path) async {
          // 把肩部纹理移到冠顶，构造初始横屏完全看不到的补绘区。
          if (path.endsWith('tree_soil.json')) {
            final scene = jsonDecode(await File(path).readAsString());
            final tile = (scene['readingDetail'] as List).singleWhere(
              (t) => t['id'] == 'left-shoulder-detail',
            );
            tile['rect'] = [260, 0, 220, 220];
            tile.remove('contentRect');
            return ByteData.sublistView(utf8.encode(jsonEncode(scene)));
          }
          loaded.add(path.split('/').last);
          return ByteData.sublistView(await File(path).readAsBytes());
        },
      );
      art.dispose();
      return loaded;
    }

    final fixed = await pages(null);
    final moving = await pages(const Rect.fromLTRB(134, 218, 886, 810));
    expect(moving, containsAll(fixed));
    expect(moving.difference(fixed), contains('left-shoulder-detail.png'));
    expect(moving, contains('mature-left-airy-v1.png'));
  });
  test('成熟双冠原位疏枝搭接', () async {
    Future<Image> load(String path) async {
      final codec = await instantiateImageCodec(await File(path).readAsBytes());
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(image.dispose);
      return image;
    }

    final airy = await load(
      'assets/source/magic_tree/fidelity_v1/raw/mature-left-airy-v1.png',
    );
    // 在相同姿态和遮挡下，单独比较缩到母稿密度和原图直采。
    final lowRecorder = PictureRecorder();
    Canvas(lowRecorder).drawImageRect(
      airy,
      Offset.zero & Size(airy.width.toDouble(), airy.height.toDouble()),
      const Rect.fromLTWH(0, 0, 426, 213),
      Paint()..filterQuality = FilterQuality.high,
    );
    final lowPicture = lowRecorder.endRecording();
    final low = await lowPicture.toImage(426, 213);
    lowPicture.dispose();
    addTearDown(low.dispose);
    final lowBytes = await low.toByteData(format: ImageByteFormat.png);
    Future<ByteData> read(String path) async =>
        ByteData.sublistView(await File(path).readAsBytes());
    await (FontLoader(
      'LXGWWenKai',
    )..addFont(read('$root/../LXGWWenKaiLite-Medium.ttf'))).load();
    const file = '$root/tree_airy.json';
    final scene = jsonDecode(await File(file).readAsString());
    final rightPage = (scene['pages'] as List).singleWhere(
      (p) => p['id'] == 'mature-right-airy-v1',
    );
    final rightTile = (scene['readingDetail'] as List).singleWhere(
      (t) => t['id'] == rightPage['id'],
    );
    final rightWidth = (rightTile['rect'][2] as num).toDouble();
    expect(
      rightTile['rect'][3],
      rightWidth * rightPage['height'] / rightPage['width'],
    );
    final page = (scene['pages'] as List).singleWhere(
      (p) => p['id'] == 'mature-left-airy-v1',
    );
    page['width'] = low.width;
    page['height'] = low.height;
    for (final size in [
      const Size(360, 744),
      const Size(430, 839),
      const Size(900, 1280),
      const Size(756, 369),
    ]) {
      late Rect region, rightRegion, ground;
      late List<Offset> join;
      final windows = <String, Path>{};
      Future<ByteData> render(
        bool replace, {
        bool reduced = false,
        bool soil = false,
      }) async {
        final art = await IllustratedArtAsset.load(
          soil
              ? '$root/tree_soil.json'
              : replace
              ? file
              : '$root/tree_branches.json',
          readingViewport: size,
          loadReadingDetail: true,
          read: (path) async {
            if (reduced && path == file) {
              return ByteData.sublistView(utf8.encode(jsonEncode(scene)));
            }
            if (reduced && path.endsWith('/mature-left-airy-v1.png')) {
              return lowBytes!;
            }
            return read(path);
          },
        );
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder)..scale(3);
        final seats = art.drawReading(
          canvas,
          size,
          paperPaths: windows,
          drawBehindTree: (c) {
            final matrix = c.getTransform();
            ground =
                (Path()..addRect(const Rect.fromLTRB(178, 1280, 758, 1336)))
                    .transform(matrix)
                    .getBounds()
                    .inflate(3);
            expect(matrix[0] * 580, lessThanOrEqualTo(2172));
            join = [
              for (final point in const [
                Offset(666, 570),
                Offset(670, 561),
                Offset(675, 554),
                Offset(680, 548),
                Offset(690, 542),
                Offset(700, 535),
                Offset(706, 532),
              ])
                point * matrix[0] + Offset(matrix[12], matrix[13]),
            ];
            expect(c.getTransform()[0] * 425, lessThanOrEqualTo(airy.width));
            expect(
              c.getTransform()[0] * rightWidth,
              lessThanOrEqualTo(rightPage['width']),
            );
            final patch = Path()
              ..addRect(const Rect.fromLTRB(3, 497, 437, 766));
            region = patch.transform(c.getTransform()).getBounds().inflate(6);
            final right = Path()
              ..addRect(const Rect.fromLTRB(575, 250, 910, 606));
            rightRegion = right
                .transform(c.getTransform())
                .getBounds()
                .inflate(6);
          },
          activePlaques: const {'chapter-b', 'section-b'},
        );
        expect(seats.length, size.width > size.height ? 2 : 4);
        final picture = recorder.endRecording();
        final shot = await picture.toImage(
          (size.width * 3).round(),
          (size.height * 3).round(),
        );
        picture.dispose();
        art.dispose();
        if (!reduced) {
          final bytes = await shot.toByteData(format: ImageByteFormat.png);
          await File(
            'build/qa/airy-${size.width.toInt()}-${soil ? "soil" : replace}.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
        }
        final pixels = await shot.toByteData();
        shot.dispose();
        return pixels!;
      }

      final before = await render(false), after = await render(true);
      final earthy = await render(true, soil: true);
      var changed = 0;
      final width = (size.width * 3).round();
      for (var i = 0; i < after.lengthInBytes; i += 4) {
        if (after.getUint32(i) == earthy.getUint32(i)) continue;
        final point = Offset((i ~/ 4) % width + .5, (i ~/ 4) ~/ width + .5);
        if (!ground.contains(point) ||
            point.dy >= (size.height - 8) * 3 ||
            windows.values.any((w) => w.contains(point / 3))) {
          fail('地表越界 $point');
        }
        changed++;
      }
      stdout.writeln('$size 碎土变化 $changed');
      expect(changed, size.width > size.height ? equals(0) : greaterThan(0));
      // 宽屏完整露出接头，沿木肩到新枝的中心线检查连续实体。
      if (size.width == 900) {
        final stride = (size.width * 3).round();
        for (var j = 1; j < join.length; j++) {
          final steps = (join[j] - join[j - 1]).distance.ceil();
          for (var k = 0; k <= steps; k++) {
            final p = Offset.lerp(join[j - 1], join[j], k / steps)!;
            expect(windows.values.any((w) => w.contains(p / 3)), isFalse);
            final alpha = after.getUint8(
              (p.dy.floor() * stride + p.dx.floor()) * 4 + 3,
            );
            expect(alpha, greaterThanOrEqualTo(230), reason: '木肩接缝 $p');
          }
        }
      }
      final reduced = await render(true, reduced: true);
      var samples = 0, directEnergy = 0, reducedEnergy = 0;
      for (var i = 4; i < after.lengthInBytes; i += 4) {
        if ((i ~/ 4) % (size.width * 3).round() == 0) continue;
        if (after.getUint32(i) == reduced.getUint32(i)) continue;
        if (after.getUint8(i + 3) < 250 ||
            reduced.getUint8(i + 3) < 250 ||
            after.getUint8(i - 1) < 250 ||
            reduced.getUint8(i - 1) < 250) {
          continue;
        }
        // 统计两图均为实体的相邻像素亮度变化，排除轮廓和透明背景。
        int energy(ByteData data) {
          int luma(int j) =>
              (data.getUint8(j) * 54 +
                  data.getUint8(j + 1) * 183 +
                  data.getUint8(j + 2) * 19) ~/
              256;
          final delta = luma(i) - luma(i - 4);
          return delta * delta;
        }

        samples++;
        directEnergy += energy(after);
        reducedEnergy += energy(reduced);
      }
      stdout.writeln('$size 实体样本 $samples 原图 $directEnergy 预缩 $reducedEnergy');
      expect(samples, greaterThan(0));
      expect(directEnergy, greaterThan(reducedEnergy));
      var clear = 0, added = 0, rightClear = 0, rightAdded = 0;
      for (var i = 3; i < before.lengthInBytes; i += 4) {
        if (before.getUint32(i - 3) == after.getUint32(i - 3)) continue;
        final stride = (size.width * 3).round();
        final p = Offset((i ~/ 4) % stride + .5, (i ~/ 4) ~/ stride + .5);
        if ((!region.contains(p) && !rightRegion.contains(p)) ||
            windows.values.any((w) => w.contains(p / 3))) {
          fail('疏枝越过局部区域或改动纸窗 $p $region');
        }
        if (rightRegion.contains(p)) {
          if (before.getUint8(i) > 230 && after.getUint8(i) < 10) rightClear++;
          if (after.getUint8(i) > 230 && before.getUint8(i) < 10) rightAdded++;
          continue;
        }
        if (before.getUint8(i) > 230 && after.getUint8(i) < 10) clear++;
        if (after.getUint8(i) > 230 && before.getUint8(i) < 10) added++;
      }
      stdout.writeln('$size 露出 $clear 新增 $added');
      stdout.writeln('$size 右冠露出 $rightClear 新增 $rightAdded');
      expect(clear, greaterThan(added));
      expect(rightClear, greaterThan(rightAdded));
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
