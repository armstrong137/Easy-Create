import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWasm, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Matrix4, StringCharacters;

import '../../../core/content_font.dart';

List<String> readingTitleCells(String title, int capacity) {
  if (capacity < 1) return [];
  if (capacity == 3) {
    final pair = RegExp(r'^第([0-9]{2})([章节])$').firstMatch(title);
    if (pair != null) return ['第', pair[1]!, pair[2]!];
  }
  final characters = title.characters;
  // 竖排编号不足一字一行时用纵中横排两位数字，避免相邻章节被省略成同一标题。
  final number = RegExp(r'^第([0-9]{3,4})([章节])$').firstMatch(title);
  final visible = number != null && title.length > capacity && capacity >= 4
      ? [
          '第',
          number[1]!.substring(0, number[1]!.length - 2),
          number[1]!.substring(number[1]!.length - 2),
          number[2]!,
        ]
      : characters.take(capacity + 1).toList();
  if (visible.length > capacity) {
    visible.removeLast();
    visible.last = '…';
  }
  return visible;
}

// 录制时画布处于树体坐标系，抗锯齿和像素核对使用实际设备投影。
typedef ReadingBranches =
    void Function(ui.Canvas, Map<String, ui.Offset>, Float64List);

/// 一根托枝只录一次。树后合绘全部，框前局部遮罩只重放本席，避免邻枝穿出。
class ReadingJoints extends MapView<String, ui.Offset> {
  ReadingJoints._(super.map, this._centers, this.lowerFrame);
  // 翻章中下章仍登记真实枝端，框侧接点可以随镜头移动。
  final ui.Offset? lowerFrame;
  final Map<String, ui.Offset> _centers;
  final _pictures = <String, ui.Picture>{};

  void drawSupport(
    ui.Canvas canvas,
    String slot,
    void Function(ui.Canvas) draw,
  ) {
    if (!_centers.containsKey(slot)) {
      draw(canvas);
      return;
    }
    final recorder = ui.PictureRecorder();
    draw(ui.Canvas(recorder));
    final picture = recorder.endRecording();
    _pictures[slot] = picture;
    canvas.drawPicture(picture);
  }
}

typedef CurrentReadingTree = ({
  void Function(ui.Canvas) draw,
  double age,
  Map<String, ui.Offset> ports,
});

typedef _ReadingPlacement = ({
  ui.Offset pivot,
  double scale,
  ui.Offset shift,
  double support,
  ui.Rect? reveal,
  ui.Offset? joint,
});

// 纸面与木框从接枝侧沿同一条斜线展开。临近框顶时收窄过渡，完成帧直接用原图。
({ui.Offset start, double slope, double depth})? _openingEdge(
  ui.Rect? reveal,
  Map? plaque,
) {
  if (reveal == null || reveal.isEmpty || plaque?['readingBounds'] == null) {
    return null;
  }
  final top = (plaque!['readingBounds'][1] as num).toDouble();
  final depth = math.min(
    math.min(reveal.height * .3, reveal.width * .12),
    reveal.top - top,
  );
  if (depth <= 0) return null;
  final left = plaque['side'] == 'left';
  return (
    start: left ? reveal.topRight : reveal.topLeft,
    slope: (left ? depth : -depth) / reveal.width,
    depth: depth,
  );
}

enum FidelityReadingView { lowerPair, upperChapter, upperSection }

const _allTitles = {
  'chapter-a': '第一章',
  'chapter-b': '第二章',
  'section-a': '第一节',
  'section-b': '第二节',
};

Map<String, String> _readingTitles(FidelityReadingView view) => switch (view) {
  FidelityReadingView.lowerPair => const {
    'chapter-b': '第二章',
    'section-b': '第二节',
  },
  FidelityReadingView.upperChapter => const {'chapter-a': '第一章'},
  FidelityReadingView.upperSection => const {'section-a': '第一节'},
};

ui.Rect _patchBounds(Map<String, dynamic> patch) =>
    (ui.Path()..addPolygon(
          IllustratedArtAsset._points(patch['restXY'] as List),
          true,
        ))
        .getBounds();

({
  double scale,
  ui.Offset origin,
  Map<String, _ReadingPlacement> placements,
  Map<String, ui.Rect> frameBounds,
})?
_manifestReading(
  ui.Size viewport,
  ui.Size canvas,
  FidelityReadingView view,
  List<Map<String, dynamic>> patches,
  List<Map<String, dynamic>> plaques, {
  double? groundY,
  ui.Offset? upperChapterPort,
  Map<String, ui.Offset>? currentPorts,
  bool four = false,
  bool supportStudy = false,
}) {
  // 同时容纳上下两排时优先完整构图，保留每块牌的原定阅读尺寸。
  if (!four &&
      view == FidelityReadingView.lowerPair &&
      upperChapterPort == null &&
      viewport.height >= 2 * 120 + 128 &&
      plaques.length == 4 &&
      plaques.every(
        (p) =>
            p['readingSupportPatchId'] == null &&
            p['readingFramePageId'] == null,
      )) {
    final full = _manifestReading(
      viewport,
      canvas,
      view,
      patches,
      plaques,
      groundY: groundY,
      currentPorts: currentPorts,
      four: true,
      supportStudy: supportStudy,
    );
    if (full != null) return full;
  }
  final titles = four ? _allTitles : _readingTitles(view);
  final visible = plaques.where((plaque) => titles.containsKey(plaque['id']));
  if (visible.isEmpty ||
      visible.any(
        (plaque) =>
            plaque['readingPort'] == null ||
            plaque['readingBounds'] == null ||
            plaque['readingRingWidth'] == null,
      )) {
    return null;
  }
  final base = math.min(
    viewport.width / canvas.width,
    viewport.height / canvas.height,
  );
  final bounds = <String, ui.Rect>{};
  final anchors = <String, ui.Offset>{};
  final pivots = <String, ui.Offset>{};
  final scales = <String, double>{};
  for (final plaque in visible) {
    final id = plaque['id'] as String;
    final [x, y, w, h] = (plaque['readingBounds'] as List).cast<num>();
    bounds[id] = ui.Rect.fromLTWH(
      x.toDouble(),
      y.toDouble(),
      w.toDouble(),
      h.toDouble(),
    );
    anchors[id] = id == 'chapter-a' && upperChapterPort != null
        ? upperChapterPort
        : currentPorts?[id] ??
              IllustratedArtAsset._points(plaque['readingPort'] as List).single;
    pivots[id] = IllustratedArtAsset._points(
      plaque['framePort'] as List,
    ).single;
    final ringWidth = (plaque['readingRingWidth'] as num).toDouble();
    final paper = patches.singleWhere(
      (item) => item['id'] == plaque['paperPatchId'],
    );
    final preferredScale =
        plaque['side'] == 'left' &&
            (plaque['branchStudy'] != true || plaque['wideChapter'] == true)
        ? (supportStudy && four && plaque['wideChapter'] == true
                  ? 108.0
                  : _readingFrameWidth(viewport)) /
              ringWidth
        : 122 / _patchBounds(paper).height;
    final availableHeight = viewport.height - 128;
    if (four && preferredScale * bounds[id]!.height > availableHeight) {
      return null;
    }
    // 固定宽度的章框在短横屏可能高于阅读留边内的可用空间。
    scales[id] = availableHeight > 0
        ? math.min(preferredScale, availableHeight / bounds[id]!.height)
        : preferredScale;
  }
  Iterable<ui.Rect> frames(double projection) => bounds.entries.map((entry) {
    final id = entry.key;
    final frame = entry.value;
    final topLeft =
        anchors[id]! * projection + (frame.topLeft - pivots[id]!) * scales[id]!;
    return topLeft & (frame.size * scales[id]!);
  });
  ui.Rect envelope(double projection) =>
      frames(projection).reduce((a, b) => a.expandToInclude(b));
  if (four && plaques.first['wideChapter'] == true) {
    // 独立高清四牌试件以章框实宽定标，短托枝从各自实体挂点接到框底。
    final projection = base * 2;
    final rects = Map.fromIterables(bounds.keys, frames(projection));
    final lower = rects['chapter-b']!;
    final upper = rects['chapter-a']!;
    final right = rects['section-b']!;
    final leftWidth = math.max(lower.width, upper.width);
    final rightWidth = math.max(right.width, rects['section-a']!.width);
    final gap = math.min(
      supportStudy ? 176.0 : 120.0,
      viewport.width - leftWidth - rightWidth - 12,
    );
    if (gap < 8 || lower.height + upper.height + 16 > viewport.height - 128) {
      return null;
    }
    final edge = lower.center.dx + leftWidth / 2 + gap + rightWidth / 2;
    void move(String id, double center, double bottom) {
      final r = rects[id]!;
      anchors[id] =
          anchors[id]! +
          ui.Offset(center - r.center.dx, bottom - r.bottom) / projection;
    }

    // 独立窄框对照按参考图拉开两章，短屏保留原有最小间隔。
    final chapterGap = supportStudy
        ? math.max(
            16.0,
            viewport.height * .30 - (lower.height + upper.height) / 2,
          )
        : 16.0;
    move('chapter-a', lower.center.dx, lower.top - chapterGap);
    // 参考图按两框中心定位，补偿章框和节框的高度差。
    final offsetY = supportStudy
        ? viewport.height * .13 + (right.height - lower.height) / 2
        : 0.0;
    move('section-b', edge, lower.bottom + offsetY);
    move('section-a', edge, lower.bottom + offsetY - right.height - 16);
    final frame = envelope(projection);
    if (frame.height > viewport.height - 128) return null;
    return (
      scale: projection,
      origin: viewport.center(ui.Offset.zero) - frame.center,
      placements: {
        for (final id in bounds.keys)
          id: (
            support: 1.0,
            reveal: null,
            joint: null,
            pivot: pivots[id]!,
            scale: scales[id]! / projection,
            shift: anchors[id]! - pivots[id]!,
          ),
      },
      frameBounds: bounds,
    );
  }
  if (four) {
    // 上排挂点之间的距离随倍率增大。最小倍率已超宽时直接回到双牌。
    const left = 'chapter-a', right = 'section-a';
    final gap = anchors[right]!.dx - anchors[left]!.dx;
    final reach =
        (pivots[left]!.dx - bounds[left]!.left) * scales[left]! +
        (bounds[right]!.right - pivots[right]!.dx) * scales[right]!;
    if (gap >= 0 && gap * base + reach > viewport.width - 12) return null;
  }
  // 双牌在最小投影下仍超宽时，给节牌和两个实体挂点留足空间。
  if (view == FidelityReadingView.lowerPair && bounds.length == 2) {
    const chapter = "chapter-b", section = "section-b";
    final available =
        viewport.width -
        12 -
        (anchors[section]!.dx - anchors[chapter]!.dx) * base -
        (bounds[section]!.right - pivots[section]!.dx) * scales[section]!;
    final reach = pivots[chapter]!.dx - bounds[chapter]!.left;
    if (available > 0 && reach > 0) {
      scales[chapter] = math.min(scales[chapter]!, available / reach);
    }
  }
  // 短横屏即使单牌都能放下，另一挂点下方的托枝仍可能撑高整组。
  if (!four &&
      bounds.length == 2 &&
      envelope(base).height > viewport.height - 128) {
    for (final top in bounds.keys) {
      for (final bottom in bounds.keys) {
        if (top == bottom) continue;
        final gap = (anchors[bottom]!.dy - anchors[top]!.dy) * base;
        final below =
            (bounds[bottom]!.bottom - pivots[bottom]!.dy) * scales[bottom]!;
        final above = pivots[top]!.dy - bounds[top]!.top;
        final room = viewport.height - 128 - gap - below;
        if (room > 0 && above > 0) {
          scales[top] = math.min(scales[top]!, room / above);
        }
      }
    }
  }
  var projection = base * 2;
  var frame = envelope(projection);
  // 由大到小检查整树倍率，牌面始终锚定同一母枝。
  for (
    var step = 99;
    step >= 0 &&
        (frame.width > viewport.width - 12 ||
            frame.height > viewport.height - 128);
    step--
  ) {
    projection = base * (1 + step / 100);
    frame = envelope(projection);
  }
  if (four) {
    if (frame.width > viewport.width - 12 ||
        frame.height > viewport.height - 128) {
      return null;
    }
    // 短托枝四牌还需为根盘留出底边。逐个挂点反算能容纳地线的最大倍率。
    if (groundY != null &&
        (plaques.first['branchStudy'] == true ||
            patches.any((p) => p['pageId'] == 'compact-left'))) {
      for (final id in bounds.keys) {
        final distance = groundY - anchors[id]!.dy;
        final above = (pivots[id]!.dy - bounds[id]!.top) * scales[id]!;
        if (distance > 0) {
          projection = math.min(
            projection,
            (viewport.height - 81 - above) / distance,
          );
        }
      }
      if (projection < base) return null;
      frame = envelope(projection);
    }
    final placed = frames(projection).toList();
    for (var i = 0; i < placed.length; i++) {
      for (var j = 0; j < i; j++) {
        if (!placed[i].inflate(4).overlaps(placed[j])) continue;
        // 幼干两侧的托枝根部允许在树皮内交接，框体与对侧整枝仍需留出间距。
        final a = visible.elementAt(i), b = visible.elementAt(j);
        if (currentPorts == null ||
            a['side'] == b['side'] ||
            a['branchStudy'] != true ||
            b['branchStudy'] != true) {
          return null;
        }
        ui.Rect ring(int k, Map<String, dynamic> plaque) {
          final r = placed[k];
          final width =
              (plaque['readingRingWidth'] as num) * scales[plaque['id']]!;
          return ui.Rect.fromLTWH(
            plaque['side'] == 'left' ? r.left : r.right - width,
            r.top,
            width.toDouble(),
            r.height,
          );
        }

        if (ring(i, a).inflate(4).overlaps(placed[j]) ||
            ring(j, b).inflate(4).overlaps(placed[i])) {
          return null;
        }
      }
    }
  }
  var origin = viewport.center(ui.Offset.zero) - frame.center;
  if (view == FidelityReadingView.lowerPair && groundY != null) {
    final shift = origin.dy + groundY * projection - (viewport.height - 16);
    if (shift > 0 && frame.top + origin.dy - shift >= 64) {
      origin = origin.translate(0, -shift);
    }
  }
  return (
    scale: projection,
    origin: origin,
    placements: {
      for (final id in bounds.keys)
        id: (
          support: 1,
          reveal: null,
          joint: null,
          pivot: pivots[id]!,
          scale: scales[id]! / projection,
          shift: anchors[id]! - pivots[id]!,
        ),
    },
    frameBounds: bounds,
  );
}

({double scale, ui.Offset origin}) _readingCamera(
  ui.Size viewport,
  ui.Size canvas,
  FidelityReadingView view,
  List<Map<String, dynamic>> patches,
  List<Map<String, dynamic>> plaques, {
  double? groundY,
}) {
  final scale = 2 * viewport.width / canvas.width;
  final manifest = _manifestReading(
    viewport,
    canvas,
    view,
    patches,
    plaques,
    groundY: groundY,
  );
  if (manifest != null) return (scale: manifest.scale, origin: manifest.origin);
  final center = switch (view) {
    FidelityReadingView.lowerPair => const ui.Offset(587, 912),
    FidelityReadingView.upperChapter => const ui.Offset(220, 565),
    FidelityReadingView.upperSection => const ui.Offset(1030, 670),
  };
  var origin =
      ui.Offset(viewport.width / 2, viewport.height * .58) - center * scale;
  if (viewport.width > viewport.height) {
    final titles = _readingTitles(view);
    double? top, bottom;
    for (final plaque in plaques.where(
      (item) => titles.containsKey(item['id']),
    )) {
      final patch = patches.singleWhere(
        (item) => item['id'] == plaque['framePatchId'],
      );
      final frame = _patchBounds(patch);
      final pivotY = (plaque['framePort'] as List)[1] as num;
      final ratio = _readingFrameWidth(viewport) / (frame.width * scale);
      final y0 = (pivotY + (frame.top - pivotY) * ratio) * scale;
      final y1 = y0 + frame.height * ratio * scale;
      top = top == null ? y0 : math.min(top, y0);
      bottom = bottom == null ? y1 : math.max(bottom, y1);
    }
    if (top != null && bottom != null) {
      final minimum = 64 - top;
      final maximum = viewport.height - 64 - bottom;
      // 平移整台相机，保留阅读倍率与枝牌的实体挂点。
      final y = minimum <= maximum
          ? origin.dy.clamp(minimum, maximum).toDouble()
          : (minimum + maximum) / 2;
      origin = ui.Offset(origin.dx, y);
    }
  }
  return (scale: scale, origin: origin);
}

double _readingFontSize(Map<String, dynamic> plaque) =>
    plaque['wideChapter'] == true ? 28 : 19;

double _readingFrameWidth(ui.Size viewport) =>
    math.min(viewport.width * .42, 180);

ui.Rect _detailRect(Map<String, dynamic> tile, {bool content = false}) {
  final [
    x,
    y,
    width,
    height,
  ] = ((content ? tile['contentRect'] ?? tile['rect'] : tile['rect']) as List)
      .cast<num>();
  final rect = ui.Rect.fromLTWH(
    x.toDouble(),
    y.toDouble(),
    width.toDouble(),
    height.toDouble(),
  );
  // 疏枝后绘的纹理与前景开口各有边界，任一可见都需保留此层。
  if ((content ? tile['crownCut'] : null) case final List cut) {
    return rect.expandToInclude(_crownPath(cut).getBounds());
  }
  return rect;
}

ui.Path _crownPath(List cut) {
  return ui.Path()..addPolygon([
    for (final point in cut) IllustratedArtAsset._points(point as List).single,
  ], true);
}

/// 静态候选专用加载器，复用每页解码图像。
class IllustratedArtAsset {
  IllustratedArtAsset._(
    this._manifestKey,
    this._manifestText,
    this.canvas,
    this._pages,
    this._patches,
    this._plaques,
    this._ports,
    this._readingDetail,
    this._rootGlow,
    this._overviewGround,
    this._readingGroundY,
    this._readingBottomInset,
    this._rearCrown,
  );
  final ui.Size canvas;
  final String _manifestKey;
  final String _manifestText;
  final Map<String, ui.Image> _pages;
  final List<Map<String, dynamic>> _patches;
  final List<Map<String, dynamic>> _plaques;
  final List<Map<String, dynamic>> _ports;
  late final _plaqueOwners = {
    for (final plaque in _plaques)
      for (final key in ['framePatchId', 'paperPatchId', 'supportPatchId'])
        if (plaque[key] != null) plaque[key]: plaque['id'],
  };
  final List<Map<String, dynamic>> _readingDetail;
  final ({ui.Offset center, ui.Offset radii, ui.Color color})? _rootGlow;
  final List<num>? _overviewGround;
  final double? _readingGroundY;
  final double _readingBottomInset;
  final ui.Path? _rearCrown;
  ui.Image? _restComposite;
  final _frameMips = <String, ui.Image>{};

  // 仅缩小显示时使用预滤波层，原生纹理始终保留供高清屏和近景使用。
  Future<void> prepareReadingFrames() async {
    for (final patch in _patches) {
      if (patch['supportFade'] == null) continue;
      final id = patch['pageId'] as String;
      if (_frameMips.containsKey(id)) continue;
      final page = _pages[id]!;
      final divisor =
          usesWideChapters && patch['id'].toString().startsWith('chapter-')
          ? 2
          : 4;
      final w = (page.width / divisor).ceil(),
          h = (page.height / divisor).ceil();
      final rec = ui.PictureRecorder();
      ui.Canvas(rec).drawImageRect(
        page,
        ui.Rect.fromLTWH(0, 0, page.width.toDouble(), page.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
      final picture = rec.endRecording();
      try {
        final mip = await picture.toImage(w, h);
        if (_disposed) {
          mip.dispose();
          return;
        }
        _frameMips[id] = mip;
      } finally {
        picture.dispose();
      }
    }
  }

  /// 将源稿地线对齐到成熟参考在当前画布中的等比投影。
  double overviewTop(ui.Size viewport, double scale) {
    final ground = _overviewGround;
    if (ground == null) return (viewport.height - canvas.height * scale) / 2;
    final [sourceY, width, height, referenceY] = ground;
    final referenceScale = math.min(
      viewport.width / width,
      viewport.height / height,
    );
    return (viewport.height - height * referenceScale) / 2 +
        referenceY * referenceScale -
        sourceY * scale;
  }

  bool _disposed = false;

  static Future<IllustratedArtAsset> load(
    String manifest, {
    Future<ByteData> Function(String key)? read,
    bool loadReadingDetail = false,
    bool wideReadingDetail = false,
    double readingBottomInset = 16,
    Map<String, dynamic>? matureLayers,
    ui.Size? readingViewport,
    ui.Rect? cameraBounds,
    FidelityReadingView readingView = FidelityReadingView.lowerPair,
    IllustratedArtAsset? reuse,
    bool Function()? keepLoading,
  }) async {
    void checkCurrent() {
      if (keepLoading?.call() == false) {
        throw StateError('魔树视口已更新');
      }
    }

    final loadBytes = read ?? rootBundle.load;
    final bytes = await loadBytes(manifest);
    checkCurrent();
    final manifestText = utf8.decode(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    final data = jsonDecode(manifestText) as Map<String, dynamic>;
    if (data['schemaVersion'] != 1) {
      throw const FormatException('未知的候选资产版本');
    }
    ui.Path? rearCrown;
    if (matureLayers != null) {
      if (matureLayers['masterSha256'] != data['masterSha256']) {
        throw const FormatException('后冠分区与母稿不匹配');
      }
      final polygon = matureLayers['visibleSource']['rear-crown'] as List;
      rearCrown = ui.Path()
        ..addPolygon([
          for (final xy in polygon) _points(xy as List).single,
        ], true);
    }
    final uri = Uri.file(manifest, windows: false);
    final pages = <String, ui.Image>{};
    final standard = ((data['readingDetail'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    final wide = ((data['readingDetailWide'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
    final detail = wideReadingDetail && wide.isNotEmpty ? wide : standard;
    final detailIds = [...standard, ...wide].map((tile) => tile['id']).toSet();
    final extent = (data['canvas'] as List).cast<num>();
    final canvas = ui.Size(extent[0].toDouble(), extent[1].toDouble());
    final overviewGround = (data['overviewGround'] as List?)?.cast<num>();
    if (overviewGround != null &&
        (overviewGround.length != 4 ||
            overviewGround.any((value) => !value.isFinite || value <= 0) ||
            overviewGround[0] > canvas.height ||
            overviewGround[3] > overviewGround[2])) {
      throw const FormatException('全景地线超出源稿画布');
    }
    final readingGroundY = (data['readingGroundY'] as num?)?.toDouble();
    if (readingGroundY != null &&
        (!readingGroundY.isFinite ||
            readingGroundY <= 0 ||
            readingGroundY > canvas.height)) {
      throw const FormatException('阅读地线超出源稿画布');
    }
    var patches = (data['patches'] as List).cast<Map<String, dynamic>>()
      ..sort((a, b) => (a['order'] as int).compareTo(b['order'] as int));
    var plaques = (data['plaques'] as List).cast<Map<String, dynamic>>();
    final optionalPages = <Object?>{};
    final compact = data['compactReading'] as Map?;
    if (compact != null) {
      optionalPages.addAll(['left', 'lower-left', 'compact-left', 'oak-left']);
      // 横屏长章框放不下时，沿用原挂点，换用同套橡木框的完整开孔与纸窗。
      if (readingViewport != null &&
          readingViewport.width > readingViewport.height &&
          readingView != FidelityReadingView.upperSection) {
        final id = readingView == FidelityReadingView.upperChapter
            ? 'chapter-a'
            : 'chapter-b';
        final seat = plaques.singleWhere((p) => p['id'] == id);
        final height =
            (seat['readingBounds'][3] as num) *
            _readingFrameWidth(readingViewport) /
            (seat['readingRingWidth'] as num);
        if (height > readingViewport.height - 128) {
          final oak = (compact['plaques'] as List).singleWhere(
            (p) => p['id'] == 'chapter-b',
          );
          for (final suffix in ['', '-paper']) {
            final target = patches.singleWhere((p) => p['id'] == '$id$suffix');
            final source = (compact['patches'] as List).singleWhere(
              (p) => p['id'] == 'chapter-b$suffix',
            );
            target.addAll({
              ...source as Map<String, dynamic>,
              'id': target['id'],
              'order': target['order'],
            });
          }
          for (final key in [
            'framePort',
            'readingBounds',
            'readingRingWidth',
            'textBindings',
            'paperBindings',
          ]) {
            seat[key] = oak[key];
          }
        }
      }
      if (readingView == FidelityReadingView.lowerPair &&
          readingViewport != null &&
          readingViewport.height > readingViewport.width &&
          _manifestReading(
                readingViewport,
                canvas,
                readingView,
                patches,
                plaques,
                four: true,
              ) ==
              null) {
        final replacements = {
          for (final patch
              in (compact['patches'] as List).cast<Map<String, dynamic>>())
            patch['id']: patch,
        };
        final short = [
          for (final patch in patches) replacements[patch['id']] ?? patch,
        ];
        final seats = (compact['plaques'] as List).cast<Map<String, dynamic>>();
        if (_manifestReading(
              readingViewport,
              canvas,
              readingView,
              short,
              seats,
              groundY: readingGroundY,
              four: true,
            ) !=
            null) {
          patches = short;
          plaques = seats;
        }
      }
    }
    final activeReadingPlaques =
        readingViewport == null || readingViewport.isEmpty
        ? const <String>{}
        : _readingTitles(readingView).keys.toSet();
    for (final plaque in plaques) {
      final support = plaque['readingSupportPatchId'];
      final framePage = plaque['readingFramePageId'];
      if (support == null && framePage == null) continue;
      final active = activeReadingPlaques.contains(plaque['id']);
      if (support != null) {
        final patch = patches.singleWhere((patch) => patch['id'] == support);
        optionalPages.add(patch['pageId']);
        if (active) {
          plaque['supportPatchId'] = support;
        } else {
          patches.remove(patch);
        }
      }
      if (framePage != null) {
        optionalPages.add(framePage);
        if (active) {
          patches.singleWhere(
            (patch) => patch['id'] == plaque['framePatchId'],
          )['pageId'] = framePage;
        }
      }
    }
    final patchPages = patches.map((patch) => patch['pageId']).toSet();
    ui.Rect? visible;
    if (readingViewport != null && !readingViewport.isEmpty) {
      final camera = _readingCamera(
        readingViewport,
        canvas,
        readingView,
        patches,
        plaques,
        groundY: readingGroundY,
      );
      visible =
          ((-camera.origin / camera.scale) & (readingViewport / camera.scale))
              .inflate(1);
      // 以原章牌为起点预取整个平移区间，历史切换不重新解码。
      if (cameraBounds != null) {
        final anchor = plaques
            .where((p) => p['id'] == 'chapter-b')
            .firstOrNull?['readingPort'];
        if (anchor is List) {
          final port = _points(anchor).single;
          visible = visible
              .expandToInclude(visible.shift(cameraBounds.topLeft - port))
              .expandToInclude(visible.shift(cameraBounds.bottomRight - port));
        }
      }
    }
    final selected = loadReadingDetail
        ? detail
              .where(
                (tile) =>
                    visible == null ||
                    _detailRect(tile, content: true).overlaps(visible),
              )
              .toList()
        : const <Map<String, dynamic>>[];
    final selectedIds = selected.map((tile) => tile['id']).toSet();
    final sourceLayers = data['sourceLayers'] as Map<String, dynamic>?;
    final layeredId = sourceLayers?['pageId'] as String?;
    final pageRecords = (data['pages'] as List).cast<Map<String, dynamic>>();
    final previous =
        reuse != null &&
            !reuse._disposed &&
            reuse._manifestKey == manifest &&
            reuse._manifestText == manifestText
        ? reuse
        : null;
    final composite = previous?._restComposite?.clone();
    final retained = {
      if (composite != null)
        for (final plaque in plaques)
          for (final key in ['framePatchId', 'paperPatchId', 'supportPatchId'])
            if (plaque[key] != null) plaque[key],
    };
    final retainedPages = patches
        .where((patch) => retained.contains(patch['id']))
        .map((patch) => patch['pageId'])
        .toSet();
    final shared = <String, ui.Image>{};
    try {
      // 在首次等待解码前取得独立句柄，旧画布可以随时退出。
      for (final id in {...retainedPages, ...selectedIds}) {
        if (previous?._pages[id] case final ui.Image image) {
          shared[id] = image.clone();
        }
      }
      for (final item in pageRecords) {
        checkCurrent();
        final id = item['id'] as String;
        if (id == layeredId) continue;
        if (detailIds.contains(id) && !selectedIds.contains(id)) continue;
        if (optionalPages.contains(id) && !patchPages.contains(id)) continue;
        if (composite != null &&
            !retainedPages.contains(id) &&
            !selectedIds.contains(id)) {
          continue;
        }
        if (pages.containsKey(id)) throw FormatException('纹理页重复 $id');
        if (shared.remove(id) case final ui.Image image) {
          pages[id] = image;
          continue;
        }
        final page = await loadBytes(uri.resolve(item['path'] as String).path);
        checkCurrent();
        final codec = await ui.instantiateImageCodec(
          page.buffer.asUint8List(page.offsetInBytes, page.lengthInBytes),
        );
        try {
          final image = (await codec.getNextFrame()).image;
          if (image.width != item['width'] || image.height != item['height']) {
            image.dispose();
            throw FormatException('纹理页解码尺寸不符 $id');
          }
          pages[id] = image;
        } finally {
          codec.dispose();
        }
      }
      checkCurrent();
      if (composite == null && sourceLayers != null && layeredId != null) {
        final layerIds = (sourceLayers['layers'] as List).cast<String>();
        final record = pageRecords.singleWhere(
          (page) => page['id'] == layeredId,
        );
        final width = record['width'] as int;
        final height = record['height'] as int;
        final offsets = sourceLayers['offsets'] as Map<String, dynamic>?;
        final placements = <String, ui.Offset>{};
        if (layerIds.isEmpty || layerIds.toSet().length != layerIds.length) {
          throw const FormatException('原生合层的纹理页为空或重复');
        }
        for (final id in layerIds) {
          final image = pages[id];
          final origin = offsets == null ? const [0, 0] : offsets[id];
          if (image == null ||
              origin is! List ||
              origin.length != 2 ||
              origin[0] is! int ||
              origin[1] is! int) {
            throw const FormatException('原生合层缺少纹理页或整数原点');
          }
          final x = origin[0] as int;
          final y = origin[1] as int;
          if (x < 0 ||
              y < 0 ||
              x + image.width > width ||
              y + image.height > height ||
              (offsets == null &&
                  (image.width != width || image.height != height))) {
            throw const FormatException('原生合层的纹理页超出画布或尺寸不匹配');
          }
          placements[id] = ui.Offset(x.toDouble(), y.toDouble());
        }
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        final paint = ui.Paint()..filterQuality = ui.FilterQuality.none;
        for (final id in layerIds) {
          canvas.drawImage(pages[id]!, placements[id]!, paint);
        }
        final picture = recorder.endRecording();
        try {
          pages[layeredId] = await picture.toImage(width, height);
        } finally {
          picture.dispose();
        }
        for (final id in layerIds) {
          pages.remove(id)!.dispose();
        }
      }
      if (patches.any(
        (patch) =>
            (composite == null || retained.contains(patch['id'])) &&
            !pages.containsKey(patch['pageId']),
      )) {
        throw const FormatException('网格引用了未知纹理页');
      }
      final glow = data['rootGlow'] as Map<String, dynamic>?;
      final asset = IllustratedArtAsset._(
        manifest,
        manifestText,
        canvas,
        pages,
        patches,
        plaques,
        (data['ports'] as List).cast<Map<String, dynamic>>(),
        selected,
        glow == null
            ? null
            : (
                center: _points(glow['center'] as List).single,
                radii: _points(glow['radii'] as List).single,
                color: ui.Color(
                  0xFF000000 |
                      int.parse(
                        (glow['color'] as String).substring(1),
                        radix: 16,
                      ),
                ).withValues(alpha: (glow['opacity'] as num).toDouble()),
              ),
        overviewGround,
        readingGroundY,
        readingBottomInset,
        rearCrown,
      );
      if (composite == null) {
        await asset._composeRest();
      } else {
        asset._restComposite = composite;
      }
      return asset;
    } catch (_) {
      composite?.dispose();
      for (final image in pages.values) {
        image.dispose();
      }
      rethrow;
    } finally {
      for (final image in shared.values) {
        image.dispose();
      }
    }
  }

  int get pageCount =>
      _pages.length + _frameMips.length + (_restComposite == null ? 0 : 1);
  int get patchCount => _patches.length;
  bool get usesWideChapters => _plaques.any((p) => p['wideChapter'] == true);
  int get plaqueCount => _plaques.length;

  Future<void> _composeRest() async {
    // 单页幼苗不需要合层，避免先缩到构图尺寸再由设备放大。
    if (_patches.length == 1 &&
        _patches.single['id'] == 'age-tree' &&
        _plaques.isEmpty &&
        (_patches.single['uvXY'] as List).take(2).every((n) => n == 0)) {
      return;
    }
    // 先在母稿像素网格合层，避免缩放时分别对透明分区边缘滤波。
    final recorder = ui.PictureRecorder();
    _draw(ui.Canvas(recorder), includePlaques: false, titles: const {});
    final picture = recorder.endRecording();
    try {
      _restComposite = await picture.toImage(
        canvas.width.toInt(),
        canvas.height.toInt(),
      );
    } finally {
      picture.dispose();
    }
    final retained = {
      for (final patch in _patches)
        if (_plaqueOwners.containsKey(patch['id'])) patch['pageId'],
      for (final tile in _readingDetail) tile['id'],
    };
    for (final pageId in _pages.keys.toList()) {
      if (!retained.contains(pageId)) _pages.remove(pageId)!.dispose();
    }
  }

  /// 用场景的正式镜头与采样设置比较母稿和分层树体。
  void drawComparison(
    ui.Canvas target,
    ui.Size viewport, {
    FidelityReadingView? view,
    ui.Image? master,
  }) {
    final camera = view == null
        ? (
            scale: math.min(
              viewport.width / canvas.width,
              viewport.height / canvas.height,
            ),
            origin: ui.Offset.zero,
          )
        : _readingCamera(
            viewport,
            canvas,
            view,
            _patches,
            _plaques,
            groundY: _readingGroundY,
          );
    final origin = view == null
        ? ui.Offset(
            (viewport.width - canvas.width * camera.scale) / 2,
            overviewTop(viewport, camera.scale),
          )
        : camera.origin;
    target.save();
    target.translate(origin.dx, origin.dy);
    target.scale(camera.scale);
    if (master == null) {
      _draw(
        target,
        includePlaques: false,
        titles: const {},
        reading: view == null ? null : const {},
      );
    } else {
      // 幼苗母稿尺寸与构图画布不同，按原始裁区反算整张母稿的投影。
      if (_patches.length == 1 && _patches.single['id'] == 'age-tree') {
        final xy = _points(_patches.single['restXY'] as List);
        final uv = _points(_patches.single['uvXY'] as List);
        target.translate(xy.first.dx, xy.first.dy);
        target.scale(
          (xy[2].dx - xy[0].dx) / (uv[2].dx - uv[0].dx),
          (xy[2].dy - xy[0].dy) / (uv[2].dy - uv[0].dy),
        );
        target.translate(-uv.first.dx, -uv.first.dy);
      }
      target.drawImage(
        master,
        ui.Offset.zero,
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
    }
    target.restore();
  }

  ui.Offset? get readingChapterPort {
    for (final plaque in _plaques) {
      if (plaque['id'] != 'chapter-b') continue;
      if (plaque['readingPort'] case final List point) {
        return _points(point).single;
      }
    }
    return null;
  }

  // 最后一段生长把幼树的四个席位连续交给成熟母稿。
  CurrentReadingTree matureSeats(CurrentReadingTree tree, double t) => (
    age: tree.age,
    draw: tree.draw,
    ports: {
      for (final p in _plaques)
        if (p['readingPort'] case final List point)
          p['id'] as String: ui.Offset.lerp(
            tree.ports[p['id']],
            _points(point).single,
            t,
          )!,
    },
  );

  bool hasFourReadingSeats(
    ui.Size viewport, {
    CurrentReadingTree? currentTree,
  }) =>
      _manifestReading(
        viewport,
        canvas,
        FidelityReadingView.lowerPair,
        _patches,
        _plaques,
        groundY: _readingGroundY,
        currentPorts: currentTree?.ports,
      )?.placements.length ==
      4;

  // 复用实际排版计算地线和安全区修正后的镜头终点，不创建图层。
  ui.Offset readingOrigin(
    ui.Size viewport,
    ui.Offset port,
    Iterable<String> slots, {
    bool supportStudy = false,
  }) {
    late ui.Offset result;
    drawReading(
      null,
      viewport,
      chapterPort: port,
      onlyAssigned: true,
      titles: {for (final slot in slots) slot: slot},
      supportStudy: supportStudy,
      drawBranches: (_, _, _) {},
      onLayout: (origin) => result = origin,
    );
    return result;
  }

  Map<String, ({ui.Rect frame, ui.Rect paper, double fontSize})> drawReading(
    ui.Canvas? target,
    ui.Size viewport, {
    Map<String, ui.Path>? paperPaths,
    bool onlyAssigned = false,
    Set<String> activePlaques = const {},
    Map<String, String> titles = const {},
    bool showSupportGlow = true,
    Map<String, double> growthProgress = const {},
    bool firstPair = false,
    ui.Offset? upperChapterPort,
    ui.Offset? chapterPort,
    ui.Offset? cameraPort,
    ui.Offset? treeOrigin,
    Map<String, ui.Offset> previousCenters = const {},
    ({ui.Rect frame, String title})? previousUpper,
    void Function(ui.Rect, String)? onUpper,
    double turn = 1,
    void Function(ui.Offset)? onLayout,
    double overview = 0,
    CurrentReadingTree? drawCurrentTree,
    // 仅传入画布矩阵之外的设备倍率。已按物理像素缩放的画布保持 1。
    double devicePixelRatio = 1,
    ReadingBranches? drawBranches,
    void Function(ui.Canvas)? drawBehindTree,
    bool showDetail = true,
    ui.Image? referenceTree,
    FidelityReadingView view = FidelityReadingView.lowerPair,
    bool showRootGlow = false,
    bool debugOverlay = false,
    // 独立成熟近景使用相同树体坐标，缩远后交回原位整树。
    void Function(ui.Canvas, ui.Rect?)? matureCloseup,
    // 仅供同章承托构图对照，默认保留计划规定的章框宽度。
    bool supportStudy = false,
  }) {
    paperPaths?.clear();
    final manifest = _manifestReading(
      viewport,
      canvas,
      view,
      _patches,
      _plaques,
      groundY: _readingGroundY,
      upperChapterPort: upperChapterPort,
      currentPorts: drawCurrentTree?.ports,
      supportStudy: supportStudy,
    );
    var (scale: projection, origin: cameraOrigin) = manifest != null
        ? (scale: manifest.scale, origin: manifest.origin)
        : _readingCamera(
            viewport,
            canvas,
            view,
            _patches,
            _plaques,
            groundY: _readingGroundY,
          );
    // 深层镜头沿用阅读排版，树体和各牌在同一世界坐标中重新定位。
    final seat = manifest?.placements['chapter-b'];
    final delta = chapterPort == null || seat == null
        ? ui.Offset.zero
        : chapterPort - (seat.pivot + seat.shift);
    // 镜头单独补间，实体牌和点击路径仍锚定本章的世界挂点。
    final cameraDelta = treeOrigin != null || cameraPort == null || seat == null
        ? delta
        : cameraPort - (seat.pivot + seat.shift);
    var origin = cameraOrigin - cameraDelta * projection;
    final sizes = <String, ({ui.Rect frame, ui.Rect paper, double fontSize})>{};
    final placements = <String, _ReadingPlacement>{};
    final defaults = manifest?.placements.length == 4
        ? _allTitles
        : _readingTitles(view);
    final visibleTitles = {
      for (final id in defaults.keys)
        if (!onlyAssigned || titles.containsKey(id))
          id: titles[id] ?? defaults[id]!,
    };
    // 单章先用首章将要移入的上排原画，业务席位仍为下章。
    final solo =
        usesWideChapters &&
        manifest?.placements.length == 4 &&
        drawCurrentTree != null &&
        _readingGroundY != null &&
        visibleTitles.containsKey('chapter-b') &&
        !visibleTitles.containsKey('chapter-a');
    if (solo) {
      visibleTitles['chapter-a'] = visibleTitles['chapter-b']!;
      if (activePlaques.contains('chapter-b')) {
        activePlaques = {...activePlaques, 'chapter-a'};
      }
    }
    // 高清双章翻页时牌面跟随当帧镜头，接枝仍由本章实体挂点伸出。
    final widePair =
        usesWideChapters &&
        drawBranches != null &&
        manifest?.placements.length == 4 &&
        visibleTitles.containsKey('chapter-a') &&
        visibleTitles.containsKey('chapter-b');
    final reach = ((viewport.width - 430) / 4).clamp(0.0, 120.0);
    var slide = 0.0;
    final frameDelta = widePair ? cameraDelta : delta;
    for (final plaque in _plaques) {
      final id = plaque['id'] as String;
      if (!visibleTitles.containsKey(id)) continue;
      ui.Rect bounds(String key) {
        final patch = _patches.singleWhere((item) => item['id'] == plaque[key]);
        return _patchBounds(patch);
      }

      final pivot = _points(plaque['framePort'] as List).single;
      final frame = manifest?.frameBounds[id] ?? bounds('framePatchId');
      final paper = bounds('paperPatchId');
      final candidate = manifest?.placements[id];
      final scale =
          candidate?.scale ??
          _readingFrameWidth(viewport) / (frame.width * projection);
      ui.Rect project(ui.Rect rect) {
        final offset = pivot + (rect.topLeft - pivot) * scale;
        return (origin + offset * projection) &
            (rect.size * (scale * projection));
      }

      final projected = project(frame);
      // 直接接入原枝的上方框只能围绕实体挂点缩放。
      var screenShift = candidate != null || plaque['supportPatchId'] == null
          ? ((candidate?.shift ?? ui.Offset.zero) + frameDelta) * projection
          : ui.Offset(
              projected.left.clamp(10, viewport.width - 10 - projected.width) -
                  projected.left,
              projected.top.clamp(64, viewport.height - 64 - projected.height) -
                  projected.top,
            );
      // 双章有独立接枝时，两列各取宽屏新增留白的四分之一。深层单章仍锁在母枝。
      if (widePair) {
        screenShift = screenShift.translate(
          plaque['side'] == 'left' ? -reach : reach,
          0,
        );
      }
      // 动态托枝允许上牌靠近下牌，按含托枝的框界收紧间距。
      final lowerId = id == 'chapter-a' ? 'chapter-b' : 'section-b';
      if (chapterPort != null &&
          (id == 'section-a' || id == 'chapter-a') &&
          manifest != null &&
          visibleTitles.containsKey(lowerId)) {
        final lower = manifest.placements[lowerId]!;
        final top =
            origin.dy +
            (lower.pivot.dy +
                    lower.shift.dy +
                    frameDelta.dy +
                    (manifest.frameBounds[lowerId]!.top - lower.pivot.dy) *
                        lower.scale) *
                projection;
        final gap = top - projected.bottom - screenShift.dy;
        final blend = drawCurrentTree == null
            ? 1.0
            : ((drawCurrentTree.age - .9) * 10).clamp(0.0, 1.0);
        if (gap > 16 && !(supportStudy && widePair && id == 'chapter-a')) {
          screenShift = screenShift.translate(0, (gap - 16) * blend);
        }
      }
      if (widePair &&
          id == 'section-a' &&
          visibleTitles.containsKey('section-b')) {
        // 批准图中两节中心距约为两章的七成。只用右列上方余量，保持下节接头和两章原位。
        double height(String key) =>
            manifest!.frameBounds[key]!.height *
            manifest.placements[key]!.scale *
            projection;
        final chapters = (height('chapter-a') + height('chapter-b')) / 2 + 16;
        final sections = (height('section-a') + height('section-b')) / 2 + 16;
        final spacing = supportStudy
            ? math.max(chapters, viewport.height * .30)
            : chapters;
        final lift = math.max(0.0, spacing * .7 - sections);
        final enter = firstPair
            ? ((growthProgress['chapter-b'] ?? 1) / .65).clamp(0.0, 1.0)
            : 1.0;
        screenShift = screenShift.translate(0, -lift * enter);
      }
      final progress =
          growthProgress[solo && id == 'chapter-a' ? 'chapter-b' : id] ?? 1.0;
      final fraction = ((progress - .65) / .35).clamp(0.0, 1.0);
      // 一体式框的托枝与纸窗共用纹理，从托枝接框处向上展开。
      ui.Offset? joint;
      if (progress < 1 && plaque['branchStudy'] == true) {
        final patch = _patches.singleWhere(
          (p) => p['id'] == plaque['framePatchId'],
        );
        if (patch['supportVein'] case final List vein) {
          final tip = plaque['side'] == 'left' ? vein.first : vein.last;
          joint = _points(tip as List).single;
        }
      }
      final base = joint?.dy ?? frame.bottom;
      final reveal = progress >= 1
          ? null
          : ui.Rect.fromLTRB(
              frame.left,
              base - (base - frame.top) * fraction,
              frame.right,
              base + (frame.bottom - base) * fraction,
            );
      placements[id] = (
        support: (progress / .65).clamp(0.0, 1.0),
        reveal: reveal,
        joint: joint,
        pivot: pivot,
        scale: scale,
        shift: screenShift / projection,
      );
      if (paperPaths != null && fraction > 0) {
        // 复用纸窗裁剪轮廓，外接矩形包含透明框角。
        final patch = _patches.singleWhere(
          (item) => item['id'] == plaque['paperPatchId'],
        );
        final points = _points(patch['restXY'] as List);
        // 纸窗按行取样，命中上界与当帧展开方向一致。
        final edge = usesWideChapters ? _openingEdge(reveal, plaque) : null;
        if (reveal == null || reveal.top < paper.bottom) {
          final visible = <ui.Offset>[];
          for (final point in points) {
            final local = reveal == null
                ? point
                : ui.Offset(
                    point.dx,
                    math.max(
                      point.dy,
                      edge == null
                          ? reveal.top
                          : reveal.top +
                                (edge.start.dx - point.dx) * edge.slope,
                    ),
                  );
            visible.add(
              origin +
                  (pivot + (local - pivot) * scale) * projection +
                  screenShift,
            );
          }
          paperPaths[id] = ui.Path()..addPolygon(visible, true);
        }
      }
      sizes[id] = (
        frame: projected.shift(screenShift),
        paper: project(paper).shift(screenShift),
        fontSize: _readingFontSize(plaque),
      );
    }
    final focus =
        chapterPort ??
        (usesWideChapters && seat != null ? seat.pivot + seat.shift : null);
    final studyTop = math.max(64.0, viewport.height * .16);
    var trunkShift = 0.0;
    if (focus != null && sizes.isNotEmpty) {
      final top = solo
          ? sizes['chapter-b']!.frame.top
          : sizes.values.map((item) => item.frame.top).reduce(math.min);
      var rise = math.min(
        origin.dy,
        top - math.max(64.0, viewport.height * .33),
      );
      final ground = _readingGroundY;
      final single =
          usesWideChapters &&
          drawCurrentTree != null &&
          (solo || !sizes.containsKey('chapter-a'));
      if (ground != null &&
          ground > focus.dy &&
          (single || sizes.containsKey('chapter-a')) &&
          sizes.containsKey('chapter-b')) {
        // 单章先用上排留白，短横屏没有余量时只抬升树体。
        // 正式竖屏阅读的底部纸带在画布内部，抬高地线但不裁切高位镜头。
        final groundInset = viewport.width > viewport.height
            ? 16
            : _readingBottomInset;
        final overflow =
            origin.dy + ground * projection - (viewport.height - groundInset);
        rise = math.min(
          top - (supportStudy && widePair ? studyTop : 64),
          math.max(0.0, single ? overflow.ceilToDouble() : overflow),
        );
        final growth = solo ? 0.0 : growthProgress['chapter-b'] ?? 1.0;
        if (solo ||
            (!single && firstPair && growth < .65 && drawCurrentTree != null)) {
          // 第二章纸窗展开前，第一章从原单章中心移入上排。命中路径跟随同一位置。
          const id = 'chapter-a';
          final upper = sizes[id]!, lower = sizes['chapter-b']!;
          final previousRise = math.min(
            lower.frame.top - 64,
            math.max(0.0, overflow.ceilToDouble()),
          );
          final offset =
              (lower.paper.center.translate(0, rise - previousRise) -
                  upper.paper.center) *
              (1 - growth / .65);
          final a = placements[id]!;
          placements[id] = (
            pivot: a.pivot,
            shift: a.shift + offset / projection,
            scale: a.scale,
            support: a.support,
            reveal: a.reveal,
            joint: a.joint,
          );
          sizes[id] = (
            frame: upper.frame.shift(offset),
            paper: upper.paper.shift(offset),
            fontSize: upper.fontSize,
          );
          if (paperPaths?[id] case final path?) {
            paperPaths![id] = path.shift(offset);
          }
        }
        if (solo) {
          placements.remove('chapter-b');
          visibleTitles.remove('chapter-b');
          sizes['chapter-b'] = sizes.remove('chapter-a')!;
          paperPaths?.remove('chapter-b');
          if (paperPaths?.remove('chapter-a') case final path?) {
            paperPaths!['chapter-b'] = path;
          }
        }
        // 双章近景给下章托枝至少留一个标题字宽，宽屏扣掉两列已有的外移量。
        final maturity = (((drawCurrentTree?.age ?? 1.0) - .9) * 10).clamp(
          0.0,
          1.0,
        );
        slide = widePair && !solo
            ? math.max(0.0, sizes['chapter-b']!.fontSize - reach) * maturity
            : 0.0;
        // 构图对照只平移树体，节框的接点和渐隐遮罩仍在原木纹处。
        final pan =
            slide + (supportStudy && widePair ? viewport.width * .10 : 0);
        if (usesWideChapters && (overflow > rise || pan > 0)) {
          // 高清章框以原倍率抬高树体，反向补偿牌面，接枝从原木轴延伸到新接点。
          // 继承单章的整像素地线，随换排消除舍入差，避免树体瞬移。
          final rounding = firstPair && drawCurrentTree != null && growth < .65
              ? (overflow.ceilToDouble() - overflow) * (1 - growth / .65)
              : 0.0;
          final lift = math.max(0.0, overflow - rise) + rounding;
          origin = origin.translate(pan, -lift);
          placements.updateAll(
            (_, seat) => (
              pivot: seat.pivot,
              shift: seat.shift.translate(-pan / projection, lift / projection),
              scale: seat.scale,
              support: seat.support,
              reveal: seat.reveal,
              joint: seat.joint,
            ),
          );
        } else if (overflow > rise) {
          // 高位近景最多缩小两成，超出预算后平滑恢复原镜头。
          final reduction =
              (overflow - rise) / ((ground - focus.dy) * projection);
          final weight = ((.4 - reduction) / .2).clamp(0.0, 1.0);
          rise *= weight;
          final fit = projection * (1 - reduction * weight);
          if (fit > 0 && fit < projection) {
            final ratio = projection / fit;
            origin += focus * (projection - fit);
            placements.updateAll(
              (_, seat) => (
                pivot: seat.pivot,
                shift:
                    focus -
                    seat.pivot +
                    (seat.pivot + seat.shift - focus) * ratio,
                scale: seat.scale * ratio,
                support: seat.support,
                reveal: seat.reveal,
                joint: seat.joint,
              ),
            );
            projection = fit;
          }
        }
      }
      var shift = ui.Offset(0, -math.max(0.0, rise));
      if (usesWideChapters &&
          manifest?.placements.length == 4 &&
          drawBranches != null &&
          drawCurrentTree == null &&
          chapterPort != null &&
          sizes.containsKey('chapter-b') &&
          !sizes.containsKey('chapter-a')) {
        // 冠层没有上章，按整组框界居中取景，保留上下操作区。
        final bounds = sizes.values
            .map((s) => s.frame)
            .reduce((a, b) => a.expandToInclude(b));
        shift = ui.Offset(
          bounds.width <= viewport.width
              ? shift.dx.clamp(-bounds.left, viewport.width - bounds.right)
              : shift.dx,
          bounds.height <= viewport.height - 128
              ? viewport.height / 2 - bounds.center.dy
              : shift.dy,
        );
        // 从中央分叉页中线向下保护主干。纸窗留在原位，由翻页托枝接回母枝。
        final frame = sizes['chapter-b']!.frame;
        final forkY = origin.dy + 488 * projection;
        if (forkY <= frame.bottom) {
          trunkShift = math.max(
            0.0,
            frame.right - (origin.dx + 520 * projection),
          );
        }
      }
      if (shift != ui.Offset.zero) {
        origin += shift;
        paperPaths?.updateAll((_, path) => path.shift(shift));
        sizes.updateAll(
          (_, item) => (
            frame: item.frame.shift(shift),
            paper: item.paper.shift(shift),
            fontSize: item.fontSize,
          ),
        );
      }
    }
    // 共用纸窗按屏幕坐标移动。接枝、绘制和落指轮廓共享同一偏移。
    for (final entry in previousCenters.entries) {
      final id = entry.key;
      if (id == 'chapter-a') continue;
      final box = sizes[id];
      final seat = placements[id];
      if (box == null || seat == null) continue;
      final offset = (entry.value - box.paper.center) * (1 - turn);
      placements[id] = (
        pivot: seat.pivot,
        shift: seat.shift + offset / projection,
        scale: seat.scale,
        support: seat.support,
        reveal: seat.reveal,
        joint: seat.joint,
      );
      sizes[id] = (
        frame: box.frame.shift(offset),
        paper: box.paper.shift(offset),
        fontSize: box.fontSize,
      );
      if (paperPaths?[id] case final path?) {
        paperPaths![id] = path.shift(offset);
      }
    }
    final restingOrigin = origin.translate(trunkShift, 0);
    onLayout?.call(restingOrigin);
    if (target == null) return sizes;
    if (trunkShift > 0) treeOrigin ??= restingOrigin;
    // 先按目标章节排版，再补偿镜头位移。纸窗、标题和热区沿用同一屏幕坐标。
    ui.Offset? fixedRoot;
    if (treeOrigin != null &&
        treeOrigin != origin &&
        usesWideChapters &&
        drawCurrentTree == null &&
        manifest?.placements.length == 4 &&
        drawBranches != null) {
      final offset = (origin - treeOrigin) / projection;
      origin = treeOrigin;
      placements.updateAll(
        (_, s) => (
          pivot: s.pivot,
          shift: s.shift + offset,
          scale: s.scale,
          support: s.support,
          reveal: s.reveal,
          joint: s.joint,
        ),
      );
      if (!placements.containsKey('chapter-a')) fixedRoot = chapterPort;
    }
    // 跨冠时上章朝右侧冠叶收拢。退场只保留绘制数据，不恢复旧章节的命中和接枝。
    const upperId = 'chapter-a';
    final upper = sizes[upperId];
    _ReadingPlacement? leaving;
    if (turn < 1 &&
        manifest != null &&
        (upper != null || previousUpper != null)) {
      final end = upper?.frame;
      final start = previousUpper?.frame;
      final frame = ui.Rect.lerp(
        start ?? (end!.centerRight & ui.Size.zero),
        end ?? (start!.centerRight & ui.Size.zero),
        turn,
      )!;
      final native = manifest.frameBounds[upperId]!;
      final pivot = manifest.placements[upperId]!.pivot;
      final scale = frame.width / (native.width * projection);
      final seat = (
        pivot: pivot,
        shift:
            (frame.topLeft - origin) / projection -
            pivot -
            (native.topLeft - pivot) * scale,
        scale: scale,
        support: 1.0,
        reveal: null,
        joint: null,
      );
      if (upper == null) {
        if (!frame.isEmpty) leaving = seat;
        visibleTitles[upperId] = previousUpper!.title;
      } else if (frame.isEmpty) {
        sizes.remove(upperId);
        placements.remove(upperId);
        paperPaths?.remove(upperId);
      } else {
        placements[upperId] = seat;
        final ratio = frame.width / upper.frame.width;
        final offset = frame.topLeft - upper.frame.topLeft * ratio;
        sizes[upperId] = (
          frame: frame,
          paper:
              (upper.paper.topLeft * ratio + offset) &
              (upper.paper.size * ratio),
          fontSize: upper.fontSize * ratio,
        );
        if (paperPaths?[upperId] case final path?) {
          paperPaths![upperId] = path.transform(
            (Matrix4.identity()
                  ..setEntry(0, 0, ratio)
                  ..setEntry(1, 1, ratio)
                  ..setTranslationRaw(offset.dx, offset.dy, 0))
                .storage,
          );
        }
      }
      onUpper?.call(frame, visibleTitles[upperId]!);
    } else if (upper != null) {
      onUpper?.call(upper.frame, visibleTitles[upperId]!);
    }
    // 以地线对齐的双章取景为基准，翻章只移动镜头，不让疏枝跟随纸窗滑动。
    final ground = _readingGroundY;
    final space = supportStudy && widePair && ground != null && studyTop > 64
        ? ui.Rect.fromLTWH(
            0,
            ground - (viewport.height - 16 - 64) / projection,
            canvas.width,
            (studyTop - 64) / projection,
          )
        : null;
    target.save();
    if (overview > 0) {
      // 在阅读坐标中包住母稿和实际可见框，统一变换纸窗、文字和树体。
      var bounds = origin & (canvas * projection);
      for (final item in sizes.values) {
        bounds = bounds.expandToInclude(item.frame);
      }
      final area = ui.Rect.fromLTRB(
        8,
        8,
        viewport.width - 8,
        viewport.height - 80,
      );
      if (!area.isEmpty) {
        final fit = math.min(
          area.width / bounds.width,
          area.height / bounds.height,
        );
        final scale = 1 + (fit - 1) * overview;
        final shift = (area.center - bounds.center * fit) * overview;
        target.translate(shift.dx, shift.dy);
        target.scale(scale);
        final transform = Float64List(16)
          ..[0] = scale
          ..[5] = scale
          ..[10] = 1
          ..[12] = shift.dx
          ..[13] = shift.dy
          ..[15] = 1;
        paperPaths?.updateAll((_, path) => path.transform(transform));
        ui.Rect projectRect(ui.Rect r) =>
            (r.topLeft * scale + shift) & (r.size * scale);
        sizes.updateAll(
          (_, item) => (
            frame: projectRect(item.frame),
            paper: projectRect(item.paper),
            fontSize: item.fontSize * scale,
          ),
        );
      }
    }
    target.translate(origin.dx, origin.dy);
    target.scale(projection);
    if (drawBehindTree != null) {
      target.save();
      drawBehindTree(target);
      target.restore();
    }
    _draw(
      target,
      titles: visibleTitles,
      activePlaques: activePlaques,
      showSupportGlow: showSupportGlow,
      reading: placements,
      leaving: leaving,
      upperTextScale: turn < 1 ? manifest?.placements[upperId]?.scale : null,
      drawCurrentTree: drawCurrentTree,
      devicePixelRatio: devicePixelRatio,
      drawBranches: solo && drawBranches != null
          ? (c, ports, matrix) {
              ports['chapter-b'] = ports.remove('chapter-a')!;
              drawBranches(c, ports, matrix);
            }
          : drawBranches,
      readingProjection: projection,
      fixedRoot: fixedRoot,
      slide: slide,
      referenceTree: referenceTree,
      matureCloseup: matureCloseup == null
          ? null
          : (c) => matureCloseup(c, space),
      showDetail: referenceTree == null && showDetail && overview < 1,
      overview: overview,
      showRootGlow: showRootGlow,
      debugOverlay: debugOverlay,
    );
    target.restore();
    return sizes;
  }

  void draw(
    ui.Canvas target, {
    Set<String> activePlaques = const {},
    bool includePlaques = true,
    Map<String, String> titles = const {},
    bool showRootGlow = false,
    bool debugOverlay = false,
  }) => _draw(
    target,
    includePlaques: includePlaques,
    activePlaques: activePlaques,
    titles: titles,
    showRootGlow: showRootGlow,
    debugOverlay: debugOverlay,
  );

  /// 复验页底纸固定在设备像素上，复用纸窗原页，镜头和树体不参与调色。
  void drawParchment(ui.Canvas canvas, ui.Size size, double dpr) {
    final bounds = ui.Offset.zero & size;
    final light = ui.Gradient.radial(ui.Offset.zero, size.shortestSide, const [
      ui.Color(0xfffcf8ed),
      ui.Color(0xffefddcb),
    ]);
    canvas.drawRect(bounds, ui.Paint()..shader = light);
    light.dispose();
    final paper = _pages['paper']!;
    final grain = ui.ImageShader(
      kIsWeb && !kIsWasm ? paper.clone() : paper,
      ui.TileMode.mirror,
      ui.TileMode.mirror,
      Matrix4.diagonal3Values(1 / dpr, 1 / dpr, 1).storage,
      filterQuality: ui.FilterQuality.low,
    );
    canvas.drawRect(
      bounds,
      ui.Paint()
        ..color = const ui.Color(0x40ffffff)
        ..shader = grain,
    );
    grain.dispose();
  }

  /// 在调用方记录的阅读镜头下单画高清树体，避免清空席位后镜头重算。
  void drawReadingTree(ui.Canvas target) => _draw(
    target,
    includePlaques: false,
    titles: const {},
    reading: const {},
    showDetail: true,
  );

  void _draw(
    ui.Canvas target, {
    bool includePlaques = true,
    required Map<String, String> titles,
    Set<String> activePlaques = const {},
    bool showSupportGlow = false,
    _ReadingPlacement? leaving,
    double? upperTextScale,
    Map<String, _ReadingPlacement>? reading,
    CurrentReadingTree? drawCurrentTree,
    double devicePixelRatio = 1,
    ReadingBranches? drawBranches,
    double? readingProjection,
    ui.Offset? fixedRoot,
    double slide = 0,
    void Function(ui.Canvas)? matureCloseup,
    bool showDetail = false,
    ui.Image? referenceTree,
    double overview = 0,
    bool showRootGlow = false,
    bool debugOverlay = false,
  }) {
    if (_disposed) throw StateError('候选图集已释放');
    if ((showRootGlow ? _rootGlow : null) case final glow?) {
      target.save();
      target.translate(glow.center.dx, glow.center.dy);
      target.scale(glow.radii.dx, glow.radii.dy);
      target.drawCircle(
        ui.Offset.zero,
        1,
        ui.Paint()
          ..shader = ui.Gradient.radial(ui.Offset.zero, 1, [
            glow.color,
            glow.color.withValues(alpha: 0),
          ]),
      );
      target.restore();
    }
    final plaques = {for (final item in _plaques) item['framePatchId']: item};
    final byId = {for (final patch in _patches) patch['id']: patch};
    // 沿导出时的后冠分区分两次裁剪，母稿始终只采样一次。
    final rear = drawCurrentTree == null ? _rearCrown : null;
    ui.Picture? branchPicture;
    final maturity = (((drawCurrentTree?.age ?? 1.0) - .9) * 10).clamp(
      0.0,
      1.0,
    );
    final fronts = <String, ui.Offset>{};
    ReadingJoints? recorded;
    final radius = 44 / (readingProjection ?? 1);
    var upperInset = 0.0;
    final upperBlend = (slide / 28).clamp(0.0, 1.0);
    if (drawBranches != null && reading != null) {
      // 托枝采样与框体使用相同设备投影，逻辑纸窗和命中坐标不变。
      final matrix = target.getTransform();
      if (devicePixelRatio != 1) {
        for (var i = 0; i < 16; i += 4) {
          matrix[i] *= devicePixelRatio;
          matrix[i + 1] *= devicePixelRatio;
        }
      }

      ui.Offset contact(String id, _ReadingPlacement seat) {
        final port = seat.pivot + seat.shift;
        // 幼树下章的框尾还有渐隐，托枝先伸入木纹，成熟时回到母枝原位。
        final vein = byId[id]?['supportVein'];
        if (vein is! List || vein.length < 3) return port;
        if (id == 'chapter-b') {
          if (!usesWideChapters ||
              maturity == 1 ||
              !reading.containsKey('chapter-a')) {
            return port;
          }
          final inner = _points(vein[vein.length - 2] as List).single;
          return port + (inner - seat.pivot) * (seat.scale * (1 - maturity));
        }
        // 下节牌在第三点仍处于框尾渐隐区，接到下一处完整木纹。
        final index = switch (id) {
          'chapter-a' => vein.length - 2,
          'section-b' when usesWideChapters && vein.length > 3 => 3,
          _ => usesWideChapters ? 2 : 1,
        };
        var inner = _points(vein[index] as List).single;
        // 手机双章向右让出托枝空间时，沿框底深入木纹；宽屏保留原接点。
        if (id == 'chapter-a' && usesWideChapters && slide > 0) {
          final inset = inner.dx - _points(vein[1] as List).single.dx;
          upperInset = inset * upperBlend;
          inner = inner.translate(-upperInset, 0);
        }
        final joint = port + (inner - seat.pivot) * seat.scale;
        return id == 'section-b' && slide > 0
            ? joint.translate(slide / readingProjection!, 0)
            : joint;
      }

      final joints = {
        for (final e in reading.entries) e.key: contact(e.key, e.value),
      };
      // 在节框接点和章框外侧局部露出承托，限制在树体透明度内。
      if (usesWideChapters &&
          maturity > 0 &&
          _plaqueOwners.isNotEmpty &&
          (reading.containsKey('chapter-a') ||
              (drawCurrentTree == null && reading.containsKey('chapter-b')))) {
        // 冠层单章直接连接母枝，只有节牌需要在叶冠前露出接头。
        if (joints['chapter-a'] case final upper?) {
          fronts['chapter-a'] = upper.translate(radius * .65, 0);
          if (joints['chapter-b'] case final lower?) {
            fronts['chapter-b'] = lower.translate(radius * .35, 0);
          }
        }
        for (final id in ['section-a', 'section-b']) {
          if (joints[id] case final center?) {
            // 双章下节托枝从下方接框，只在框尾露出，避免金纹盖住根颈。
            fronts[id] = id == 'section-b' && joints.containsKey('chapter-a')
                ? center.translate(radius * .35, 0)
                : center;
          }
        }
      }
      if (fronts.isNotEmpty ||
          (rear != null &&
              _plaqueOwners.isNotEmpty &&
              rear.getBounds().overlaps(target.getLocalClipBounds()))) {
        // 回调使用设备投影计算抗锯齿宽度。记录一次，在两个互补裁区复用同帧指令。
        final recorder = ui.PictureRecorder();
        if (fronts.isNotEmpty) {
          final end = fixedRoot == null ? null : joints['chapter-b'];
          if (fixedRoot != null && end != null) joints['chapter-b'] = fixedRoot;
          recorded = ReadingJoints._(joints, fronts, end);
        }
        drawBranches(ui.Canvas(recorder), recorded ?? joints, matrix);
        branchPicture = recorder.endRecording();
        target.save();
        if (rear != null) {
          target.clipPath(
            ui.Path.from(rear)
              ..fillType = ui.PathFillType.evenOdd
              ..addRect(target.getLocalClipBounds()),
            doAntiAlias: false,
          );
        }
        target.drawPicture(branchPicture);
        target.restore();
      } else {
        drawBranches(target, joints, matrix);
      }
    }
    final rest = referenceTree ?? _restComposite;
    var drawingTree =
        drawCurrentTree == null &&
        showDetail &&
        reading != null &&
        (matureCloseup == null || rest == null) &&
        _readingDetail.isNotEmpty;
    if (drawingTree || fronts.isNotEmpty) {
      target.saveLayer(ui.Offset.zero & canvas, ui.Paint());
    }
    const restoreAt = .65;
    if (matureCloseup != null &&
        showDetail &&
        drawCurrentTree == null &&
        rest != null &&
        overview < restoreAt) {
      final bounds = ui.Offset.zero & canvas;
      if (fronts.isEmpty) target.saveLayer(bounds, ui.Paint());
      target.save();
      target.clipRect(bounds);
      matureCloseup(target);
      target.restore();
      if (overview > 0) {
        // 从冠顶中轴向两侧和根盘交接，避免整排叶片同时变淡。
        const feather = 104.0;
        final radius = (bounds.bottomRight - bounds.topCenter).distance;
        final edge = (radius + feather) * overview / restoreAt;
        final sweep = ui.Gradient.radial(
          bounds.topCenter,
          edge,
          [
            ui.Color.fromRGBO(255, 255, 255, math.min(1.0, edge / feather)),
            const ui.Color(0x00ffffff),
          ],
          [math.max(0.0, 1 - feather / edge), 1],
        );
        target.drawRect(
          bounds,
          ui.Paint()
            ..shader = sweep
            ..blendMode = ui.BlendMode.dstOut,
        );
        target.saveLayer(bounds, ui.Paint()..blendMode = ui.BlendMode.plus);
        target.drawImage(
          rest,
          ui.Offset.zero,
          ui.Paint()..filterQuality = ui.FilterQuality.high,
        );
        target.drawRect(
          bounds,
          ui.Paint()
            ..shader = sweep
            ..blendMode = ui.BlendMode.dstIn,
        );
        target.restore();
        sweep.dispose();
      }
      if (fronts.isEmpty) target.restore();
    } else if (drawCurrentTree != null) {
      target.save();
      drawCurrentTree.draw(target);
      target.restore();
    } else if (rest != null) {
      // 原位像素核对时直接复制合层，双三次核即使在像素中心也会混入邻色。
      final native =
          !includePlaques &&
          reading == null &&
          Matrix4.fromFloat64List(target.getTransform()).isIdentity();
      target.drawImage(
        rest,
        ui.Offset.zero,
        ui.Paint()
          ..filterQuality = native
              ? ui.FilterQuality.none
              : ui.FilterQuality.high,
      );
    }
    for (final patch in _patches) {
      final plaque = plaques[patch['id']];
      final owner = _plaqueOwners[patch['id']];
      if ((rest != null || drawCurrentTree != null) && owner == null) continue;
      if (drawingTree && owner != null) {
        // 只在缩放过渡区混合两种采样，防止木纹在固定倍率突然跳变。
        final density = target.getTransform()[0].abs() * devicePixelRatio;
        final weight = usesWideChapters
            ? (255 * ((density - 1.7) / .25).clamp(0.0, 1.0)).round()
            : 0;
        for (final tile in _readingDetail) {
          final image = _pages[tile['id']]!;
          if (tile['soilSource'] case final List band) {
            final [x, y, w, h] = band.cast<num>();
            target.drawImageRect(
              image,
              ui.Rect.fromLTWH(
                x.toDouble(),
                y.toDouble(),
                w.toDouble(),
                h.toDouble(),
              ),
              _detailRect(tile),
              ui.Paint()..filterQuality = ui.FilterQuality.high,
            );
            continue;
          }
          final cut = tile['crownCut'] as List?;
          final behind = cut != null || tile['rearFoliage'] == true;
          if (cut != null) {
            // 在树体独立层开出枝间空隙，前方枝肩遮住新枝根部。
            final path = _crownPath(cut);
            target.drawPath(path, ui.Paint()..blendMode = ui.BlendMode.clear);
          }
          final src =
              ui.Offset.zero &
              ui.Size(image.width.toDouble(), image.height.toDouble());
          final dst = _detailRect(tile);
          if (!behind && weight > 0 && weight < 255) {
            // 先在独立层内按预乘颜色加权，再一次性套用树体遮罩。
            target.saveLayer(dst, ui.Paint()..blendMode = ui.BlendMode.srcATop);
            target.drawImageRect(
              image,
              src,
              dst,
              ui.Paint()
                ..filterQuality = ui.FilterQuality.low
                ..color = ui.Color.fromARGB(255 - weight, 255, 255, 255),
            );
            target.drawImageRect(
              image,
              src,
              dst,
              ui.Paint()
                ..filterQuality = ui.FilterQuality.medium
                ..color = ui.Color.fromARGB(weight, 255, 255, 255)
                ..blendMode = ui.BlendMode.plus,
            );
            target.restore();
            continue;
          }
          target.drawImageRect(
            image,
            src,
            dst,
            ui.Paint()
              ..blendMode = !behind
                  ? ui.BlendMode.srcATop
                  : ui.BlendMode.dstOver
              ..filterQuality = behind
                  ? ui.FilterQuality.high
                  : weight == 255
                  ? ui.FilterQuality.medium
                  : ui.FilterQuality.low,
          );
        }
        // 母干亮纹只叠在高清阅读层，原位和无补绘对照保持原样。
        if (showSupportGlow && includePlaques) {
          for (final item in _plaques) {
            final seat = reading?[item['id']];
            if (seat == null ||
                seat.reveal != null ||
                !activePlaques.contains(item['id'])) {
              continue;
            }
            if (item['trunkVein'] case final List vein) {
              // 深层阅读借用其他挂点时跳过原址光路。
              if (seat.pivot + seat.shift ==
                  _points(vein.first as List).single) {
                _drawVein(target, vein, halo: 3);
              }
            }
          }
        }
        // 缩回全景时在独立树层内按预乘颜色加权，避免两次叠画加深半透明叶缘。
        if (overview > 0 && rest != null) {
          final alpha = (255 * overview).round();
          target.drawColor(
            ui.Color.fromARGB(alpha, 0, 0, 0),
            ui.BlendMode.dstOut,
          );
          target.drawImage(
            rest,
            ui.Offset.zero,
            ui.Paint()
              ..filterQuality = ui.FilterQuality.high
              ..color = ui.Color.fromARGB(alpha, 255, 255, 255)
              ..blendMode = ui.BlendMode.plus,
          );
        }
        if (fronts.isEmpty) target.restore();
        drawingTree = false;
      }
      if (fronts.isNotEmpty && owner != null) {
        for (final entry in recorded!._pictures.entries) {
          final center = fronts[entry.key]!;
          final area = ui.Rect.fromCircle(center: center, radius: radius);
          target.save();
          target.clipRect(area);
          target.saveLayer(
            area,
            ui.Paint()
              ..color = const ui.Color(0xffffffff).withValues(alpha: maturity)
              ..blendMode = ui.BlendMode.srcATop,
          );
          target.drawPicture(entry.value);
          entry.value.dispose();
          final mask = ui.Gradient.radial(
            center,
            radius,
            const [
              ui.Color(0xffffffff),
              ui.Color(0xffffffff),
              ui.Color(0x00ffffff),
            ],
            const [0, .5, 1],
          );
          target.drawPaint(
            ui.Paint()
              ..shader = mask
              ..blendMode = ui.BlendMode.dstIn,
          );
          mask.dispose();
          target.restore();
          target.restore();
        }
        fronts.clear();
        target.restore();
      }
      if (branchPicture != null && owner != null) {
        if (rear != null) {
          target.save();
          target.clipPath(rear, doAntiAlias: false);
          target.drawPicture(branchPicture);
          target.restore();
        }
        branchPicture.dispose();
        branchPicture = null;
      }
      final placement =
          reading?[owner] ?? (owner == 'chapter-a' ? leaving : null);
      if (reading != null && owner != null && placement == null) continue;
      if (!includePlaques && owner != null) continue;
      if (placement?.support == 0) continue;
      var xy = _points(patch['restXY'] as List);
      if (patch['supportAxis'] case final List axis when placement != null) {
        final [root, tip] = _points(axis);
        final before = tip - root;
        final end = switch (patch['supportFramePoint']) {
          final List point =>
            placement.pivot +
                placement.shift +
                (_points(point).single - placement.pivot) * placement.scale,
          _ => tip + placement.shift,
        };

        final after = (end - root) * placement.support;
        final square = before.distanceSquared;
        final real = (after.dx * before.dx + after.dy * before.dy) / square;
        final imaginary =
            (after.dy * before.dx - after.dx * before.dy) / square;
        xy = xy.map((point) {
          final local = point - root;
          return root +
              ui.Offset(
                real * local.dx - imaginary * local.dy,
                imaginary * local.dx + real * local.dy,
              );
        }).toList();
      }
      final uv = _points(patch['uvXY'] as List);
      final indices = (patch['indices'] as List).cast<int>();
      final page = _pages[patch['pageId']]!;
      if (patch['id'] == 'age-tree' &&
          _patches.length == 1 &&
          xy.length == 4 &&
          _nativeRectangle(uv, uv, indices, page) &&
          xy[1] == ui.Offset(xy[2].dx, xy[0].dy) &&
          xy[3] == ui.Offset(xy[0].dx, xy[2].dy) &&
          xy[2].dx > xy[0].dx &&
          xy[2].dy > xy[0].dy) {
        target.save();
        target.translate(xy.first.dx, xy.first.dy);
        target.scale(
          (xy[2].dx - xy[0].dx) / page.width,
          (xy[2].dy - xy[0].dy) / page.height,
        );
        target.drawImage(
          page,
          ui.Offset.zero,
          ui.Paint()..filterQuality = ui.FilterQuality.high,
        );
        target.restore();
        continue;
      }
      if (plaque == null &&
          xy.length == 4 &&
          _nativeRectangle(xy, uv, indices, page)) {
        // 原位等大合层保留透明接缝，等场景合完再由外层缩放。
        target.drawImage(
          page,
          xy.first,
          ui.Paint()
            ..filterQuality = reading == null
                ? ui.FilterQuality.none
                : ui.FilterQuality.high,
        );
        continue;
      }
      if (plaque != null && plaque['paperPatchId'] == null) {
        final paper = _boundPoints(
          plaque['paperBindings'] as List,
          xy,
          indices,
        );
        target.drawPath(
          ui.Path()..addPolygon(paper, true),
          ui.Paint()..color = const ui.Color(0xFFF3DEAD),
        );
      }
      final youngWood =
          drawCurrentTree == null || plaque?['branchStudy'] != true
          ? 0.0
          : ((.42 - drawCurrentTree.age) / .24).clamp(0.0, 1.0);
      if (youngWood > 0 && patch['id'] == 'chapter-b') {
        // 同一截面的上、下缘向木心收束，保留接头、木轴与开孔。
        for (
          var i = uv.length - 2;
          i >= 2 &&
              uv[i].dx >= 620 &&
              uv[i - 2].dx == uv[i].dx &&
              uv[i - 1].dx == uv[i].dx;
          i -= 3
        ) {
          final center = xy[i - 1];
          final taper =
              .28 * youngWood * ((uv[i].dx - 620) / 120).clamp(0.0, 1.0);
          xy[i] = ui.Offset.lerp(xy[i], center, taper)!;
          xy[i - 2] = ui.Offset.lerp(xy[i - 2], center, taper)!;
        }
      }
      var meshIndices = indices;
      if (placement != null &&
          plaque?['branchStudy'] == true &&
          patch['id'] == 'chapter-b' &&
          uv[indices.first] == const ui.Offset(620, 0)) {
        // 托枝每段由上缘、木轴、下缘三对点构成。横向细分，避免大三角对角线压出尖角。
        meshIndices = <int>[];
        var k = 0;
        while (k + 12 <= indices.length &&
            uv[indices[k]].dy == 0 &&
            uv[indices[k]].dx >= 620) {
          final a = indices[k], b = indices[k + 5], c = indices[k + 8];
          final d = indices[k + 1], e = indices[k + 2], f = indices[k + 11];
          var top = a, mid = b, bottom = c;
          for (var j = 1; j <= 12; j++) {
            int between(int left, int right) {
              if (j == 12) return right;
              uv.add(ui.Offset.lerp(uv[left], uv[right], j / 12)!);
              xy.add(ui.Offset.lerp(xy[left], xy[right], j / 12)!);
              return xy.length - 1;
            }

            final x = between(a, d), y = between(b, e), z = between(c, f);
            meshIndices.addAll([
              top,
              x,
              y,
              top,
              y,
              mid,
              mid,
              y,
              bottom,
              bottom,
              y,
              z,
            ]);
            top = x;
            mid = y;
            bottom = z;
          }
          k += 12;
        }
        meshIndices.addAll(indices.skip(k));
      }
      var texture = page;
      if (_frameMips[patch['pageId']] case final ui.Image mip
          when placement != null) {
        final matrix = target.getTransform();
        final density =
            ui.Offset(matrix[0], matrix[1]).distance *
            placement.scale *
            devicePixelRatio;
        if (density * (xy[1].dx - xy.first.dx) <= mip.width &&
            density * (xy[2].dy - xy.first.dy) <= mip.height) {
          texture = mip;
        }
      }
      final mesh = ui.Vertices(
        ui.VertexMode.triangles,
        xy,
        textureCoordinates: uv,
        indices: meshIndices,
      );
      final shader = ui.ImageShader(
        // 当前 CanvasKit 会在释放着色器时释放传入的图像句柄。
        kIsWeb && !kIsWasm ? texture.clone() : texture,
        ui.TileMode.clamp,
        ui.TileMode.clamp,
        Float64List.fromList([
          page.width / texture.width,
          0,
          0,
          0,
          0,
          page.height / texture.height,
          0,
          0,
          0,
          0,
          1,
          0,
          0,
          0,
          0,
          1,
        ]),
        filterQuality: texture != page && plaque?['wideChapter'] == true
            ? ui.FilterQuality.medium
            : ui.FilterQuality.high,
      );
      target.save();
      ui.Path? exposedBranch;
      if (placement != null && patch['outsidePaperPatchId'] == null) {
        final pivot = placement.pivot;
        final moved = pivot + placement.shift;
        target.translate(moved.dx, moved.dy);
        if (placement.joint case final tip? when plaque != null) {
          // 缩放原生托枝时保持根部不动，完成后保留整枝，仅展开框身。
          target.scale(placement.scale * placement.support);
          target.translate(-pivot.dx, -pivot.dy);
          final left = plaque['side'] == 'left';
          final bounds = ui.Rect.fromPoints(xy[0], xy[2]);
          final radius = (tip - pivot).distance * (left ? .22 : .14);
          // 出生时仅露出木脉所在的枝段，避免把同列的整条框边提前画出来。
          final framePatch = byId[plaque['framePatchId']]!;
          final vein = (framePatch['supportVein'] as List).map(
            (point) => _points(point as List).single.dy,
          );
          final branch = ui.Rect.fromLTRB(
            left ? tip.dx : bounds.left,
            vein.reduce(math.min) - radius,
            left ? bounds.right : tip.dx,
            vein.reduce(math.max) + radius,
          );
          exposedBranch = ui.Path()
            ..addRect(branch)
            ..addOval(ui.Rect.fromCircle(center: tip, radius: radius));
          target.clipPath(
            ui.Path.from(exposedBranch)..addRect(placement.reveal!),
          );
        } else {
          target.scale(placement.scale);
          target.translate(-pivot.dx, -pivot.dy);
          if (placement.reveal case final clip?) target.clipRect(clip);
        }
      }
      final clip = patch['frameClip'] as Map?;
      if (clip != null) {
        final origin = (clip['origin'] as List).cast<num>();
        final scale = (clip['scale'] as num).toDouble();
        final outline = parseFidelityFrameOutline(clip['outline'] as String)
            .transform(
              Float64List.fromList([
                scale,
                0,
                0,
                0,
                0,
                scale,
                0,
                0,
                0,
                0,
                1,
                0,
                origin[0].toDouble(),
                origin[1].toDouble(),
                0,
                1,
              ]),
            );
        target.clipPath(outline);
      }
      if (patch['outsidePaperPatchId'] != null) {
        final paper = byId[patch['outsidePaperPatchId']]!;
        final points = _points(paper['restXY'] as List);
        final outside = ui.Path()
          ..fillType = ui.PathFillType.evenOdd
          ..addRect(ui.Offset.zero & canvas)
          ..addPolygon(
            placement == null
                ? points
                : [
                    for (final point in points)
                      placement.pivot +
                          placement.shift +
                          (point - placement.pivot) * placement.scale,
                  ],
            true,
          );
        target.clipPath(outside);
      }
      final fade = patch['supportFade'] as List?;
      final edge =
          usesWideChapters && (fade != null || patch['pageId'] == 'paper')
          ? _openingEdge(placement?.reveal, plaques[owner])
          : null;
      if (fade != null) {
        // 单独合成章框，避免末端遮罩擦除下方的树皮和纸面。
        target.saveLayer(ui.Rect.fromPoints(xy[0], xy[2]), ui.Paint());
      } else if (edge != null) {
        target.saveLayer(placement!.reveal!, ui.Paint());
      }
      final paperSurface =
          placement != null && patch['pageId'] == 'paper' && usesWideChapters;
      final paint = ui.Paint()..shader = shader;
      if (paperSurface) {
        // 仅校准纸窗底色，保留同页背景、木框和纸张纹理的透明度。
        paint.colorFilter = const ui.ColorFilter.mode(
          ui.Color(0xffd6c1af),
          ui.BlendMode.modulate,
        );
      }
      target.drawVertices(mesh, ui.BlendMode.srcOver, paint);
      if (paperSurface) {
        // 纸面随木框开孔内凹，阴影沿同一纸窗裁切，标题与选中光留在上层。
        final window = ui.Path()..addPolygon(xy, true);
        final width = window.getBounds().shortestSide;
        target.save();
        target.clipPath(window);
        target.drawPath(
          window,
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeJoin = ui.StrokeJoin.round
            ..strokeWidth = width * .105
            ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, width * .055)
            ..color = const ui.Color(0xB04A240B),
        );
        target.restore();
      }
      if (fade != null) {
        final youngJoin =
            plaque?['wideChapter'] == true && patch['id'] == 'chapter-a'
            ? youngWood
            : 0.0;
        if (patch['supportVein'] case final List vein when youngWood > 0) {
          final left = plaque!['side'] == 'left';
          final start = _points((left ? vein.first : vein.last) as List).single;
          final end = _points((left ? vein.last : vein.first) as List).single;
          final tint = ui.Gradient.linear(start, ui.Offset(end.dx, start.dy), [
            const ui.Color(0x00DAB58A),
            const ui.Color(0xFFDAB58A).withValues(alpha: .43 * youngWood),
          ]);
          target.drawPaint(
            ui.Paint()
              ..shader = tint
              ..blendMode = ui.BlendMode.srcATop,
          );
          tint.dispose();
          if (youngJoin > 0) {
            final highlight =
                ui.Gradient.radial(end, (end - start).distance * .60, [
                  const ui.Color(0xFFFFE8BF).withValues(alpha: .51 * youngJoin),
                  const ui.Color(0x00FFE8BF),
                ]);
            target.drawPaint(
              ui.Paint()
                ..shader = highlight
                ..blendMode = ui.BlendMode.srcATop,
            );
            highlight.dispose();
          }
        }
        if (showSupportGlow &&
            plaque?['branchStudy'] == true &&
            activePlaques.contains(plaque?['id']) &&
            placement != null &&
            placement.reveal == null) {
          // 光脉与框体共用变换，先铺窄光晕，再描亮裂隙，保留原始透明度。
          if (patch['supportVein'] case final List vein) {
            _drawVein(
              target,
              vein,
              soften: usesWideChapters && patch['id'] == 'chapter-b',
            );
          }
        }
        // 右侧接枝伸入第三个木纹点，只在该接头附近渐隐，避免框尾悬在枝下。
        final joined =
            usesWideChapters &&
            drawBranches != null &&
            plaque?['side'] == 'right' &&
            placement != null;
        // 幼干向左下倾斜，沿木轴收掉探出树干的框尾，成熟后恢复原画遮罩。
        var start = _points(fade.first as List).single;
        // 下章晶亮木纹在挂点之前保持完整，离开挂点才收尾。
        if (usesWideChapters &&
            patch['id'] == 'chapter-b' &&
            drawBranches != null &&
            placement != null) {
          start = ui.Offset.lerp(start, placement.pivot, maturity)!;
          if (maturity > 0) {
            // 原稿末端有斜切木桩。只在挂点之后沿木轴收掉截面，保留原横向遮罩。
            final tip = ui.Gradient.linear(
              placement.pivot,
              placement.pivot + const ui.Offset(6, 2.7),
              [
                const ui.Color(0xffffffff),
                const ui.Color(0xffffffff).withValues(alpha: 1 - maturity),
              ],
            );
            target.drawPaint(
              ui.Paint()
                ..blendMode = ui.BlendMode.dstIn
                ..shader = tip,
            );
            tip.dispose();
          }
        }
        // 上章接点内移时沿木纹斜收下缘，保留上缘与托枝的重叠。
        if (patch['id'] == 'chapter-a' && upperInset > 0) {
          final trim = ui.Gradient.linear(
            start + const ui.Offset(-.55, -.01) * upperInset,
            _points(fade.last as List).single +
                const ui.Offset(-.75, .265) * upperInset,
            [
              const ui.Color(0xFFFFFFFF),
              const ui.Color(0xFFFFFFFF).withValues(alpha: 1 - upperBlend),
            ],
          );
          target.drawPaint(
            ui.Paint()
              ..blendMode = ui.BlendMode.dstIn
              ..shader = trim,
          );
          trim.dispose();
        }
        final mask = ui.Gradient.linear(
          joined
              ? start + const ui.Offset(1, -2)
              : start + const ui.Offset(-16, -4) * youngJoin,
          joined
              ? start + const ui.Offset(-5, 3)
              : _points(fade.last as List).single +
                    const ui.Offset(-8, 2) * youngJoin,
          const [ui.Color(0xFFFFFFFF), ui.Color(0x00FFFFFF)],
        );
        target.drawPaint(
          ui.Paint()
            ..blendMode = ui.BlendMode.dstIn
            ..shader = mask,
        );
        mask.dispose();

        // 冠层上节从下方接入，在第三个木纹点之前收住向左伸出的框尾。
        final crown = reading?['chapter-a'] == null && drawCurrentTree == null;
        final crownUpper = crown && patch['id'] == 'section-a';
        if (joined &&
            (crownUpper || patch['id'] == 'section-b') &&
            maturity > 0) {
          // 下节牌的斜向遮罩只收下缘，沿木轴再将亮纹逐渐接入树皮。
          // 固定节框的接头与遮罩同移，沿用原来的母干交接位置。
          final inset = slide / (placement.scale * readingProjection!);
          final (from, to) = switch ((crownUpper, crown)) {
            (true, _) => (1.0, 5.0),
            (_, true) => (6.0, 11.0),
            _ => (inset - 4, inset + 12),
          };
          final seam = ui.Gradient.linear(
            start + ui.Offset(from, 0),
            start + ui.Offset(to, 0),
            [
              const ui.Color(0xFFFFFFFF).withValues(alpha: 1 - maturity),
              const ui.Color(0xFFFFFFFF),
            ],
          );
          target.drawPaint(
            ui.Paint()
              ..blendMode = ui.BlendMode.dstIn
              ..shader = seam,
          );
          seam.dispose();
        }
      }
      if (edge != null) {
        // 已经伸到位的原生木枝保持实体，渐变只作用在新长出的框和纸上。
        target.save();
        if (exposedBranch != null &&
            edge.start.dy + 2 * edge.depth >= exposedBranch.getBounds().top) {
          // 外框用整页边界，避免在同一条展开线上重复抗锯齿，残留孤立横线。
          target.clipPath(
            ui.Path.combine(
              ui.PathOperation.difference,
              ui.Path()..addRect(ui.Rect.fromPoints(xy[0], xy[2])),
              exposedBranch,
            ),
          );
        }
        final mask = ui.Gradient.linear(
          edge.start,
          edge.start + ui.Offset(edge.slope, 1) * edge.depth,
          const [ui.Color(0x00ffffff), ui.Color(0xffffffff)],
        );
        target.drawPaint(
          ui.Paint()
            ..shader = mask
            ..blendMode = ui.BlendMode.dstIn,
        );
        mask.dispose();
        target.restore();
      }
      if (fade != null || edge != null) target.restore();
      mesh.dispose();
      shader.dispose();
      if (plaque != null) {
        final title = titles[plaque['id']];
        if (placement?.reveal == null && title != null && title.isNotEmpty) {
          final paper = byId[plaque['paperPatchId']];
          final window = paper == null
              ? _boundPoints(plaque['paperBindings'] as List, xy, indices)
              : _points(paper['restXY'] as List);
          if (activePlaques.contains(plaque['id'])) {
            final path = ui.Path()..addPolygon(window, true);
            final bounds = path.getBounds();
            final radius = bounds.shortestSide * .035;
            // 章牌仅在两侧渐亮，节牌保持环形选中光。
            ui.Gradient? edge(ui.Color color) {
              if (plaque['wideChapter'] != true) return null;
              final clear = color.withAlpha(0);
              return ui.Gradient.linear(
                bounds.topCenter,
                bounds.bottomCenter,
                [clear, color, color, clear],
                const [.1, .29, .71, .9],
              );
            }

            final halo = edge(const ui.Color(0xdfff990e));
            final line = edge(const ui.Color(0xffffef92));
            target.save();
            target.clipPath(path, doAntiAlias: false);
            // 不规则纸窗的内凹角不能把亮边带入正文。
            target.clipRect(
              bounds.deflate(bounds.shortestSide * .14),
              clipOp: ui.ClipOp.difference,
            );
            target.drawPath(
              path,
              ui.Paint()
                ..style = ui.PaintingStyle.stroke
                ..strokeWidth = radius * 2
                ..maskFilter = ui.MaskFilter.blur(
                  ui.BlurStyle.normal,
                  radius * .5,
                )
                ..color = const ui.Color(0xdfff990e)
                ..shader = halo,
            );
            target.drawPath(
              path,
              ui.Paint()
                ..style = ui.PaintingStyle.stroke
                ..strokeWidth = radius * .65
                ..color = const ui.Color(0xffffef92)
                ..shader = line,
            );
            target.restore();
            halo?.dispose();
            line?.dispose();
          }
          _drawLabel(
            target,
            title,
            _boundPoints(plaque['textBindings'] as List, xy, indices),
            window,
            readingProjection == null || placement == null
                ? null
                : _readingFontSize(plaque) /
                      readingProjection /
                      (owner == 'chapter-a'
                          ? upperTextScale ?? placement.scale
                          : placement.scale),
          );
        }
      }
      target.restore();
    }
    if (drawingTree) target.restore();
    if (includePlaques && debugOverlay) {
      _drawDebugOverlay(target, byId, reading);
    }
  }

  static void _drawVein(
    ui.Canvas target,
    List vein, {
    double halo = 6,
    bool soften = false,
  }) {
    final points = [for (final point in vein) _points(point as List).single];
    final line = ui.Path();
    ui.Gradient? core;
    if (soften) {
      // 用相邻木纹点的中点衔接曲线，让亮芯在框根和树皮处融入光晕。
      final first = points.first, last = points.last;
      line.moveTo(first.dx, first.dy);
      for (var i = 1; i < points.length - 1; i++) {
        final p = points[i];
        final end = i == points.length - 2 ? last : (p + points[i + 1]) / 2;
        line.quadraticBezierTo(p.dx, p.dy, end.dx, end.dy);
      }
      const gold = ui.Color(0xffffed79);
      final clear = gold.withAlpha(0);
      core = ui.Gradient.linear(
        first,
        last,
        [clear, gold, gold, clear],
        const [0, .20, .66, 1],
      );
    } else {
      line.addPolygon(points, false);
    }
    final paint = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round
      ..blendMode = ui.BlendMode.srcATop;
    target.drawPath(
      line,
      paint
        ..strokeWidth = halo * 2
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, halo)
        ..color = const ui.Color(0xbaff9d00),
    );
    target.drawPath(
      line,
      paint
        ..strokeWidth = 1.7
        ..maskFilter = null
        ..shader = core
        ..color = const ui.Color(0xffffed79),
    );
    core?.dispose();
  }

  void _drawDebugOverlay(
    ui.Canvas target,
    Map<dynamic, Map<String, dynamic>> patches,
    Map<String, _ReadingPlacement>? reading,
  ) {
    final line = ui.Paint()
      ..color = const ui.Color(0xFFFFBE52)
      ..strokeWidth = 2
      ..style = ui.PaintingStyle.stroke;
    final marker = ui.Paint()..color = const ui.Color(0xFF27E3BD);
    for (final plaque in _plaques) {
      final placement = reading?[plaque['id']];
      if (reading != null && placement == null) continue;
      final port = _ports.singleWhere(
        (item) => item['id'] == plaque['supportPortId'],
      );
      final wood = patches[port['patchId']]!;
      final mother = _boundPoints(
        [port],
        _points(wood['restXY'] as List),
        (wood['indices'] as List).cast<int>(),
      ).single;
      ui.Offset project(ui.Offset point) => placement == null
          ? point
          : placement.pivot +
                (point - placement.pivot) * placement.scale +
                placement.shift;
      final frame = project(_points(plaque['framePort'] as List).single);
      final paper = patches[plaque['paperPatchId']];
      if (paper != null) {
        target.drawPath(
          ui.Path()..addPolygon(
            _points(paper['restXY'] as List).map(project).toList(),
            true,
          ),
          line,
        );
      }
      target.drawLine(mother, frame, line);
      target.drawCircle(frame, 5, line);
      target.drawCircle(mother, 3.5, marker);
    }
  }

  List<ui.Offset> _boundPoints(
    List bindings,
    List<ui.Offset> xy,
    List<int> indices,
  ) {
    return bindings.cast<Map>().map((binding) {
      final start = (binding['triangle'] as int) * 3;
      final weights = (binding['barycentric'] as List).cast<num>();
      return xy[indices[start]] * weights[0].toDouble() +
          xy[indices[start + 1]] * weights[1].toDouble() +
          xy[indices[start + 2]] * weights[2].toDouble();
    }).toList();
  }

  void _drawLabel(
    ui.Canvas target,
    String title,
    List<ui.Offset> bounds,
    List<ui.Offset> window,
    double? fixedFont,
  ) {
    final region = (ui.Path()..addPolygon(bounds, true)).getBounds();
    // 全景固定四个字格，长标题保留前三个字素与省略号。
    const overviewCells = 4;
    final font =
        fixedFont ??
        math.min(
          region.width * .42,
          region.height * .8 / (overviewCells * 1.2),
        );
    if (font <= 0) return;
    final capacity = fixedFont == null
        ? overviewCells
        : (region.height * .82 / (font * 1.2)).floor();
    if (capacity < 1) return;
    final visible = readingTitleCells(title, capacity);
    var y = region.center.dy - visible.length * font * .6;
    target.save();
    target.clipPath(ui.Path()..addPolygon(window, true));
    for (final character in visible) {
      final line =
          (ui.ParagraphBuilder(
                  ui.ParagraphStyle(
                    textAlign: ui.TextAlign.center,
                    fontFamily: appFontFamily,
                  ),
                )
                ..pushStyle(
                  ui.TextStyle(
                    fontFamilyFallback: brandFallback,
                    color: usesWideChapters
                        ? const ui.Color(0xff271b11)
                        : const ui.Color(0xFF503522),
                    fontSize: font,
                  ),
                )
                ..addText(character))
              .build();
      line.layout(ui.ParagraphConstraints(width: region.width));
      target.drawParagraph(line, ui.Offset(region.left, y));
      line.dispose();
      y += font * 1.2;
    }
    target.restore();
  }

  bool _nativeRectangle(
    List<ui.Offset> xy,
    List<ui.Offset> uv,
    List<int> indices,
    ui.Image page,
  ) {
    const expected = [0, 1, 2, 0, 2, 3];
    if (uv.length != 4 ||
        indices.length != expected.length ||
        xy.first.dx != xy.first.dx.roundToDouble() ||
        xy.first.dy != xy.first.dy.roundToDouble()) {
      return false;
    }
    for (var i = 0; i < indices.length; i++) {
      if (indices[i] != expected[i]) return false;
    }
    final bounds = [
      ui.Offset.zero,
      ui.Offset(page.width.toDouble(), 0),
      ui.Offset(page.width.toDouble(), page.height.toDouble()),
      ui.Offset(0, page.height.toDouble()),
    ];
    return List.generate(
      4,
      (i) => xy[i] - xy.first == bounds[i] && uv[i] == bounds[i],
    ).every((match) => match);
  }

  static List<ui.Offset> _points(List coords) => [
    for (var i = 0; i < coords.length; i += 2)
      ui.Offset(
        (coords[i] as num).toDouble(),
        (coords[i + 1] as num).toDouble(),
      ),
  ];

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _restComposite?.dispose();
    _restComposite = null;
    for (final image in _pages.values) {
      image.dispose();
    }
    _pages.clear();
    for (final mip in _frameMips.values) {
      mip.dispose();
    }
    _frameMips.clear();
  }
}

ui.Path parseFidelityFrameOutline(String source) {
  final tokens = RegExp(
    r'[A-Z]|-?\d+(?:\.\d+)?',
  ).allMatches(source).map((match) => match.group(0)!).iterator;
  double read() {
    if (!tokens.moveNext()) throw const FormatException('框角路径缺少坐标');
    return double.parse(tokens.current);
  }

  final path = ui.Path();
  var position = ui.Offset.zero;
  while (tokens.moveNext()) {
    switch (tokens.current) {
      case 'M':
        position = ui.Offset(read(), read());
        path.moveTo(position.dx, position.dy);
      case 'L':
        position = ui.Offset(read(), read());
        path.lineTo(position.dx, position.dy);
      case 'H':
        position = ui.Offset(read(), position.dy);
        path.lineTo(position.dx, position.dy);
      case 'V':
        position = ui.Offset(position.dx, read());
        path.lineTo(position.dx, position.dy);
      case 'C':
        final first = ui.Offset(read(), read());
        final second = ui.Offset(read(), read());
        position = ui.Offset(read(), read());
        path.cubicTo(
          first.dx,
          first.dy,
          second.dx,
          second.dy,
          position.dx,
          position.dy,
        );
      case 'Z':
        path.close();
      default:
        throw FormatException('未知框角路径指令 ${tokens.current}');
    }
  }
  return path;
}
