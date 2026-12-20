import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('三格保留双位章节编号，宽窗和自定义标题维持原排法', () {
    expect(readingTitleCells('第10章', 3), ['第', '10', '章']);
    expect(readingTitleCells('第99节', 3), ['第', '99', '节']);
    expect(readingTitleCells('第10章', 4), ['第', '1', '0', '章']);
    expect(readingTitleCells('第10章外传', 3), ['第', '1', '…']);
  });
  const run = bool.fromEnvironment('TREE_FIDELITY_EXPORTED_CANDIDATE');
  const directory = 'build/qa/fidelity-execution-baseline/static-art-candidate';
  test('阅读承托只为所属章牌加载并可回到全景原位', () async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFF503318), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(1, 1);
    final pixel = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    picture.dispose();
    image.dispose();
    const rectangle = [0, 0, 1, 0, 1, 1, 0, 1];
    final config = {
      'schemaVersion': 1,
      'canvas': [1, 1],
      'ports': [],
      'pages': [
        for (final id in ['wood', 'frame', 'reading-frame', 'support'])
          {'id': id, 'path': '$id.png', 'width': 1, 'height': 1},
      ],
      'patches': [
        for (final (order, id) in ['wood', 'frame', 'support'].indexed)
          {
            'id': id,
            'order': order,
            'pageId': id,
            'restXY': rectangle,
            'uvXY': rectangle,
            'indices': [0, 1, 2, 0, 2, 3],
          },
      ],
      'plaques': [
        {
          'id': 'chapter-b',
          'framePatchId': 'frame',
          'readingFramePageId': 'reading-frame',
          'readingSupportPatchId': 'support',
        },
      ],
    };
    final requests = <String>[];
    Future<IllustratedArtAsset> load(
      FidelityReadingView? view, {
      IllustratedArtAsset? reuse,
    }) => IllustratedArtAsset.load(
      'tree.json',
      readingView: view ?? FidelityReadingView.lowerPair,
      readingViewport: view == null ? null : const ui.Size(430, 932),
      reuse: reuse,
      read: (path) async {
        requests.add(path);
        return path == 'tree.json'
            ? ByteData.sublistView(
                Uint8List.fromList(utf8.encode(jsonEncode(config))),
              )
            : pixel;
      },
    );
    final overview = await load(null);
    addTearDown(overview.dispose);
    expect(requests, ['tree.json', 'wood.png', 'frame.png']);
    expect(overview.patchCount, 2);
    requests.clear();
    final lower = await load(FidelityReadingView.lowerPair, reuse: overview);
    addTearDown(lower.dispose);
    expect(requests, ['tree.json', 'reading-frame.png', 'support.png']);
    expect(lower.patchCount, 3);
    requests.clear();
    final resized = await load(FidelityReadingView.lowerPair, reuse: lower);
    addTearDown(resized.dispose);
    expect(requests, ['tree.json']);
    expect(resized.patchCount, 3);
    requests.clear();
    final upper = await load(FidelityReadingView.upperChapter, reuse: lower);
    addTearDown(upper.dispose);
    expect(requests, ['tree.json', 'frame.png']);
    expect(upper.patchCount, 2);
  });
  test('静态诊断标记从母枝真实端口取点', () async {
    final asset = await IllustratedArtAsset.load(
      '$directory/tree_art.json',
      read: (path) async =>
          ByteData.sublistView(await File(path).readAsBytes()),
    );
    addTearDown(asset.dispose);
    final recorder = ui.PictureRecorder();
    asset.draw(ui.Canvas(recorder), debugOverlay: true);
    final picture = recorder.endRecording();
    final image = await picture.toImage(1254, 1254);
    picture.dispose();
    final actual = (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!;
    image.dispose();
    for (final (x, y) in [(297, 622), (500, 900), (947, 737), (674, 926)]) {
      final i = (y * 1254 + x) * 4;
      expect(actual.getUint32(i), 0x27e3bdff);
    }
  }, skip: !run);
  test('上方节牌收圆旧枝端并保留母枝接口', () async {
    final data =
        jsonDecode(await File('$directory/tree_art.json').readAsString())
            as Map;
    final patches = (data['patches'] as List).cast<Map>();
    final frame = patches.singleWhere((patch) => patch['id'] == 'section-a');
    final clip = frame['frameClip'] as Map;
    final outline = parseFidelityFrameOutline(clip['outline'] as String);
    expect(outline.contains(const ui.Offset(18, 1140)), isFalse);
    expect(outline.contains(const ui.Offset(92, 1140)), isTrue);
    final paper = patches.singleWhere(
      (patch) => patch['id'] == 'section-a-paper',
    );
    final [left, top] = (clip['origin'] as List).cast<num>();
    final scale = (clip['scale'] as num).toDouble();
    final xy = (paper['restXY'] as List).cast<num>();
    for (var i = 0; i < xy.length; i += 2) {
      expect(
        outline.contains(
          ui.Offset((xy[i] - left) / scale, (xy[i + 1] - top) / scale),
        ),
        isTrue,
      );
    }
  }, skip: !run);
  test('根盘微光仅改变椭圆内可见背景', () async {
    final asset = await IllustratedArtAsset.load(
      '$directory/tree_art.json',
      read: (path) async =>
          ByteData.sublistView(await File(path).readAsBytes()),
    );
    addTearDown(asset.dispose);
    Future<Uint8List> render({bool glow = false, bool backdrop = true}) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      if (backdrop) {
        canvas.drawColor(const ui.Color(0xFFF5EAD0), ui.BlendMode.src);
      }
      asset.draw(canvas, includePlaques: false, showRootGlow: glow);
      final picture = recorder.endRecording();
      final image = await picture.toImage(1254, 1254);
      picture.dispose();
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      image.dispose();
      return bytes.buffer.asUint8List();
    }

    final off = await render();
    final on = await render(glow: true);
    final tree = await render(backdrop: false);
    var changed = 0;
    var protectedChanges = 0;
    for (var i = 0; i < on.length; i += 4) {
      if (off[i] == on[i] &&
          off[i + 1] == on[i + 1] &&
          off[i + 2] == on[i + 2] &&
          off[i + 3] == on[i + 3]) {
        continue;
      }
      changed++;
      final x = i ~/ 4 % 1254;
      final y = i ~/ 4 ~/ 1254;
      if (x < 366 || x >= 886 || y < 1028 || y >= 1200 || tree[i + 3] == 255) {
        protectedChanges++;
      }
    }
    expect(changed, greaterThan(0));
    expect(protectedChanges, 0);
  }, skip: !run);
  test('上方章牌修剪方形尾端并保留母枝接点与纸窗', () async {
    final data =
        jsonDecode(await File('$directory/tree_art.json').readAsString())
            as Map;
    final patches = (data['patches'] as List).cast<Map>();
    final frame = patches.singleWhere((patch) => patch['id'] == 'chapter-a');
    final clip = frame['frameClip'] as Map?;
    expect(clip, isNotNull);
    final outline = parseFidelityFrameOutline(clip!['outline'] as String);
    expect(outline.contains(const ui.Offset(1050, 1155)), isTrue);
    expect(outline.contains(const ui.Offset(1060, 760)), isFalse);
    expect(outline.contains(const ui.Offset(810, 760)), isTrue);
    expect(outline.contains(const ui.Offset(1080, 1430)), isFalse);
    expect(outline.contains(const ui.Offset(-10, -10)), isTrue);
    expect(outline.contains(const ui.Offset(1095, 500)), isTrue);
    expect(outline.contains(const ui.Offset(10, 1455)), isTrue);
    final paper = patches.singleWhere(
      (patch) => patch['id'] == 'chapter-a-paper',
    );
    final [left, top] = (clip['origin'] as List).cast<num>();
    final scale = (clip['scale'] as num).toDouble();
    final xy = (paper['restXY'] as List).cast<num>();
    for (var i = 0; i < xy.length; i += 2) {
      expect(
        outline.contains(
          ui.Offset((xy[i] - left) / scale, (xy[i + 1] - top) / scale),
        ),
        isTrue,
      );
    }
  }, skip: !run);
  test('上方两席在各自阅读镜头中满足纸窗与留白', () async {
    final asset = await IllustratedArtAsset.load(
      '$directory/tree_art.json',
      read: (path) async =>
          ByteData.sublistView(await File(path).readAsBytes()),
    );
    addTearDown(asset.dispose);
    for (final (view, id) in [
      (FidelityReadingView.upperChapter, 'chapter-a'),
      (FidelityReadingView.upperSection, 'section-a'),
    ]) {
      for (final (width, height) in [(360, 800), (430, 932), (900, 1280)]) {
        final recorder = ui.PictureRecorder();
        final seats = asset.drawReading(
          ui.Canvas(recorder),
          ui.Size(width.toDouble(), height.toDouble()),
          view: view,
        );
        recorder.endRecording().dispose();
        expect(seats.keys, [id]);
        final seat = seats[id]!;
        expect(seat.frame.width, closeTo(width == 360 ? 151.2 : 180, .001));
        expect(seat.frame.left, greaterThanOrEqualTo(10));
        expect(seat.frame.right, lessThanOrEqualTo(width - 10));
        expect(seat.frame.top, greaterThanOrEqualTo(64));
        expect(seat.frame.bottom, lessThanOrEqualTo(height - 64));
        expect(seat.paper.height, greaterThanOrEqualTo(120));
        expect(seat.fontSize, greaterThanOrEqualTo(18));
      }
    }
  }, skip: !run);
  test('左章牌承托的裁口在接入母枝前完全退隐', () async {
    final file = File('$directory/chapter-b-support.png');
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    int opaqueRows(int x) => [
      for (var y = 0; y < image.height; y++)
        if (bytes.getUint8((y * image.width + x) * 4 + 3) >= 128) y,
    ].length;
    try {
      expect(opaqueRows(0), 0);
      expect(opaqueRows(64), greaterThan(100));
      for (var y = 0; y < image.height; y++) {
        expect(bytes.getUint8(y * image.width * 4 + 3), 0);
      }
    } finally {
      image.dispose();
    }
  }, skip: !run);
  Future<void>? fontReady;
  Future<void> loadReadingFont() => fontReady ??=
      (FontLoader('EasyCreateChapter')..addFont(
            File(
              'assets/fonts/EasyCreateChapter-Semibold.ttf',
            ).readAsBytes().then(ByteData.sublistView),
          ))
          .load();
  test('阅读态按同帧纸窗验收 360、430、900 宽的两席', () async {
    await loadReadingFont();
    for (final (width, height) in [(360, 800), (430, 932), (900, 1280)]) {
      final requests = <String>[];
      final asset = await IllustratedArtAsset.load(
        '$directory/tree_art.json',
        loadReadingDetail: true,
        wideReadingDetail: width == 900,
        read: (path) async {
          requests.add(path);
          return ByteData.sublistView(await File(path).readAsBytes());
        },
      );
      addTearDown(asset.dispose);
      final detailRequests = requests.where(
        (path) => path.contains('reading-detail-'),
      );
      expect(detailRequests, isNotEmpty);
      expect(
        detailRequests.every(
          (path) => path.contains('reading-detail-wide-') == (width == 900),
        ),
        isTrue,
      );
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(3);
      final sizes = asset.drawReading(
        canvas,
        ui.Size(width.toDouble(), height.toDouble()),
      );
      expect(sizes.keys, unorderedEquals(['chapter-b', 'section-b']));
      expect(
        sizes['chapter-b']!.frame.overlaps(sizes['section-b']!.frame),
        isFalse,
      );
      for (final seat in sizes.values) {
        expect(seat.frame.width, closeTo(width == 360 ? 151.2 : 180, .001));
        expect(seat.paper.height, greaterThanOrEqualTo(120));
        expect(seat.frame.top, greaterThanOrEqualTo(64));
        expect(seat.frame.bottom, lessThanOrEqualTo(height - 64));
        expect(seat.frame.left, greaterThanOrEqualTo(0));
        expect(seat.frame.right, lessThanOrEqualTo(width));
        expect(seat.fontSize, greaterThanOrEqualTo(18));
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(width * 3, height * 3);
      picture.dispose();
      final detailPixels = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint8List();
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      image.dispose();
      await File(
        '$directory/实渲阅读-$width.png',
      ).writeAsBytes(png.buffer.asUint8List());
      final plainRecorder = ui.PictureRecorder();
      asset.drawReading(
        ui.Canvas(plainRecorder)..scale(3),
        ui.Size(width.toDouble(), height.toDouble()),
        showDetail: false,
      );
      final plainPicture = plainRecorder.endRecording();
      final plain = await plainPicture.toImage(width * 3, height * 3);
      plainPicture.dispose();
      final plainPixels = (await plain.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!.buffer.asUint8List();
      final plainPng = (await plain.toByteData(
        format: ui.ImageByteFormat.png,
      ))!;
      plain.dispose();
      var changed = 0;
      var alphaChanged = 0;
      for (var i = 0; i < detailPixels.length; i += 4) {
        if (detailPixels[i + 3] != plainPixels[i + 3]) alphaChanged++;
        if (detailPixels[i] != plainPixels[i] ||
            detailPixels[i + 1] != plainPixels[i + 1] ||
            detailPixels[i + 2] != plainPixels[i + 2]) {
          changed++;
        }
      }
      expect(changed, greaterThan(0));
      expect(alphaChanged, 0);
      await File(
        '$directory/实渲阅读未补绘-$width.png',
      ).writeAsBytes(plainPng.buffer.asUint8List());
      asset.dispose();
    }
  }, skip: !run);
  test('宽屏只读视口相交页且与全量解码逐像素一致', () async {
    const viewport = ui.Size(900, 1280);
    Future<IllustratedArtAsset> open(ui.Size? clip) async {
      final asset = await IllustratedArtAsset.load(
        '$directory/tree_art.json',
        loadReadingDetail: true,
        wideReadingDetail: true,
        readingViewport: clip,
        read: (path) async =>
            ByteData.sublistView(await File(path).readAsBytes()),
      );
      addTearDown(asset.dispose);
      return asset;
    }

    await loadReadingFont();
    final visible = await open(viewport);
    final full = await open(null);
    expect(visible.pageCount, lessThan(full.pageCount));
    Future<Uint32List> pixels(IllustratedArtAsset asset) async {
      final recorder = ui.PictureRecorder();
      asset.drawReading(ui.Canvas(recorder)..scale(3), viewport);
      final picture = recorder.endRecording();
      final image = await picture.toImage(2700, 3840);
      picture.dispose();
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      image.dispose();
      return data.buffer.asUint32List();
    }

    final a = await pixels(visible);
    final b = await pixels(full);
    var changed = 0;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) changed++;
    }
    expect(changed, 0);
  }, skip: !run);
  test('导出的G1候选资产可直接解码、绘制和释放', () async {
    const directory =
        'build/qa/fidelity-execution-baseline/static-art-candidate';
    final asset = await IllustratedArtAsset.load(
      '$directory/tree_art.json',
      read: (path) async =>
          ByteData.sublistView(await File(path).readAsBytes()),
    );
    addTearDown(asset.dispose);
    expect((asset.pageCount, asset.patchCount, asset.plaqueCount), (6, 14, 4));

    Future<ui.Image> render(
      bool plaques, {
      Map<String, String> titles = const {},
    }) async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      if (plaques) {
        canvas.drawColor(const ui.Color(0xFFF5EAD0), ui.BlendMode.src);
      }
      asset.draw(canvas, includePlaques: plaques, titles: titles);
      final picture = recorder.endRecording();
      final image = await picture.toImage(
        asset.canvas.width.toInt(),
        asset.canvas.height.toInt(),
      );
      picture.dispose();
      addTearDown(image.dispose);
      return image;
    }

    final masterBytes = await File(
      'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png',
    ).readAsBytes();
    final codec = await ui.instantiateImageCodec(masterBytes);
    final master = (await codec.getNextFrame()).image;
    addTearDown(() {
      master.dispose();
      codec.dispose();
    });
    final assembled = await render(false);
    Future<Uint32List> pixels(ui.Image image) async => (await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    ))!.buffer.asUint32List();
    final reference = await pixels(master);
    final actual = await pixels(assembled);
    var differences = 0;
    for (var i = 0; i < reference.length; i++) {
      if (reference[i] != actual[i]) differences++;
    }
    expect(differences, 0);
    final comparisonDir = await Directory('$directory/同镜头差分').create();
    for (final width in [360, 430, 900]) {
      final height = {360: 800, 430: 932, 900: 1280}[width]!;
      for (final zoom in [1, 2]) {
        for (final isMaster in [true, false]) {
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder);
          final scale = width * 3 * zoom / asset.canvas.width;
          // 固定中心和变换，透明背景用于测量轮廓。
          canvas.translate(width * 1.5, height * 1.5);
          canvas.scale(scale);
          canvas.translate(-asset.canvas.width / 2, -asset.canvas.height / 2);
          if (isMaster) {
            canvas.drawImage(master, ui.Offset.zero, ui.Paint());
          } else {
            asset.draw(canvas, includePlaques: false);
          }
          final picture = recorder.endRecording();
          final image = await picture.toImage(width * 3, height * 3);
          picture.dispose();
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          image.dispose();
          final mode = isMaster ? '母稿' : '候选';
          await File(
            '${comparisonDir.path}/$width-$zoom-$mode.png',
          ).writeAsBytes(png.buffer.asUint8List());
        }
      }
    }
    final whole = await render(true);
    final renderedPixels = await pixels(whole);
    final plan =
        jsonDecode(
              await File(
                'assets/source/magic_tree/fidelity_v1/art_layout.json',
              ).readAsString(),
            )
            as Map;
    final sources = (plan['plaques'] as List).cast<Map>();
    for (final placement
        in (plan['plaqueRootClearanceDraft']['placements'] as List)
            .cast<Map>()) {
      final frame = sources.singleWhere(
        (item) => item['id'] == placement['source'],
      );
      final [left, top, right, bottom] =
          (frame['textSafeRectInclusive'] as List).cast<int>();
      final [joinX, joinY] = (frame['sourceJoinPoint'] as List).cast<int>();
      final [anchorX, anchorY] = (placement['anchor'] as List).cast<int>();
      final scale = placement['scale'] as num;
      final y = (anchorY + ((top + bottom) / 2 - joinY) * scale).round();
      final start = (anchorX + ((3 * left + right) / 4 - joinX) * scale)
          .round();
      final end = (anchorX + ((left + 3 * right) / 4 - joinX) * scale).round();
      final paperColors = <int>{};
      for (var x = start; x <= end; x++) {
        final value = renderedPixels[y * whole.width + x];
        if ((value & 255) >= 190 && ((value >> 8) & 255) >= 160) {
          paperColors.add(value);
        }
      }
      expect(
        paperColors.length,
        greaterThan(8),
        reason: '${placement['id']} 中部应显示纸纹',
      );
    }
    await loadReadingFont();
    final labels = <String, String>{
      for (final p
          in (plan['plaqueRootClearanceDraft']['placements'] as List)
              .cast<Map>())
        p['id'] as String: p['title'] as String,
    };
    final labeled = await render(true, titles: labels);
    final withLabels = await pixels(labeled);
    final decodedManifest =
        jsonDecode(await File('$directory/tree_art.json').readAsString())
            as Map;
    final patches = (decodedManifest['patches'] as List).cast<Map>();
    final windows = <String, ui.Path>{};
    for (final plaque in (decodedManifest['plaques'] as List).cast<Map>()) {
      final paper = patches.singleWhere(
        (patch) => patch['id'] == plaque['paperPatchId'],
      );
      final xy = (paper['restXY'] as List).cast<num>();
      windows[plaque['id'] as String] = ui.Path()
        ..addPolygon([
          for (var i = 0; i < xy.length; i += 2)
            ui.Offset(xy[i].toDouble(), xy[i + 1].toDouble()),
        ], true);
    }
    final changed = {for (final id in labels.keys) id: 0};
    for (var i = 0; i < withLabels.length; i++) {
      if (withLabels[i] == renderedPixels[i]) continue;
      final point = ui.Offset(i % labeled.width + .5, i ~/ labeled.width + .5);
      final owner = windows.entries.singleWhere(
        (pair) => pair.value.contains(point),
        orElse: () => throw StateError('文字超出纸窗 $point'),
      );
      final id = owner.key;
      changed[id] = changed[id]! + 1;
    }
    expect(changed.values.every((count) => count > 30), isTrue);
    await File('$directory/文字像素审计.json').writeAsString(jsonEncode(changed));
    final png = (await labeled.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
    await File('$directory/Flutter候选静态全景.png').writeAsBytes(png);
    asset.dispose();
    expect(asset.pageCount, 0);
    expect(() => asset.draw(ui.Canvas(ui.PictureRecorder())), throwsStateError);
  }, skip: !run);
  test('真实纹理页的尺寸声明错误会停止加载', () async {
    final manifest = '$directory/tree_art.json';
    final data = jsonDecode(await File(manifest).readAsString()) as Map;
    final pages = (data['pages'] as List).cast<Map>();
    pages[1]['width'] = (pages[1]['width'] as int) + 1;
    await expectLater(
      IllustratedArtAsset.load(
        manifest,
        read: (path) async {
          if (path == manifest) {
            return ByteData.sublistView(
              Uint8List.fromList(utf8.encode(jsonEncode(data))),
            );
          }
          return ByteData.sublistView(await File(path).readAsBytes());
        },
      ),
      throwsFormatException,
    );
  }, skip: !run);
}
