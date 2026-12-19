import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsProperties;
import 'package:flutter/services.dart';

import 'illustrated_art_asset.dart';

/// 魔树静态场景，按当前视口选取阅读纹理并管理解码资源。
class IllustratedArtTree extends StatelessWidget {
  const IllustratedArtTree({
    super.key,
    required this.manifest,
    this.readingView,
    this.backgroundColor = const Color(0xFFF5EAD0),
    this.compareTree = false,
    this.showRootGlow = false,
    this.activePlaques = const {},
    this.debugOverlay = false,
    this.referenceAsset,
    this.onOpen,
  });

  final String manifest;
  final FidelityReadingView? readingView;
  final Color backgroundColor;
  final bool compareTree;
  final bool showRootGlow;
  final Set<String> activePlaques;
  final bool debugOverlay;
  final String? referenceAsset;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (!size.isFinite || size.isEmpty) return const SizedBox.shrink();
        final viewport = readingView == null ? null : size;
        final wide = viewport != null && viewport.width * dpr > 1290;
        return ColoredBox(
          color: backgroundColor,
          child: _StaticArtScene(
            key: ValueKey((manifest, readingView, compareTree, referenceAsset)),
            manifest: manifest,
            readingView: readingView,
            wide: wide,
            readingViewport: viewport,
            compareTree: compareTree,
            showRootGlow: showRootGlow,
            activePlaques: activePlaques,
            debugOverlay: debugOverlay,
            referenceAsset: referenceAsset,
            onOpen: onOpen,
          ),
        );
      },
    );
  }
}

class _StaticArtScene extends StatefulWidget {
  const _StaticArtScene({
    super.key,
    required this.manifest,
    required this.readingView,
    required this.wide,
    required this.readingViewport,
    required this.compareTree,
    required this.showRootGlow,
    required this.activePlaques,
    required this.debugOverlay,
    required this.referenceAsset,
    required this.onOpen,
  });

  final String manifest;
  final FidelityReadingView? readingView;
  final bool wide;
  final Size? readingViewport;
  final bool compareTree;
  final bool showRootGlow;
  final Set<String> activePlaques;
  final bool debugOverlay;
  final String? referenceAsset;
  final ValueChanged<String>? onOpen;

  @override
  State<_StaticArtScene> createState() => _StaticArtSceneState();
}

class _StaticArtSceneState extends State<_StaticArtScene> {
  IllustratedArtAsset? _asset;
  ui.Image? _reference;
  bool _failed = false;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(covariant _StaticArtScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.readingViewport != widget.readingViewport ||
        oldWidget.wide != widget.wide) {
      _open();
    }
  }

  Future<void> _open() async {
    final generation = ++_loadGeneration;
    IllustratedArtAsset? asset;
    ui.Image? reference;
    try {
      asset = await IllustratedArtAsset.load(
        widget.manifest,
        loadReadingDetail: widget.readingView != null && !widget.compareTree,
        wideReadingDetail: widget.wide,
        readingViewport: widget.readingViewport,
        readingView: widget.readingView ?? FidelityReadingView.lowerPair,
        reuse: _asset,
        keepLoading: () => mounted && generation == _loadGeneration,
      );
      final referenceAsset = widget.referenceAsset;
      if (referenceAsset != null) {
        final bytes = await rootBundle.load(referenceAsset);
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        try {
          reference = (await codec.getNextFrame()).image;
          if (reference.width != asset.canvas.width ||
              reference.height != asset.canvas.height) {
            throw const FormatException('母稿尺寸与候选画布不一致');
          }
        } finally {
          codec.dispose();
        }
      }
      if (!mounted || generation != _loadGeneration) {
        asset.dispose();
        reference?.dispose();
        return;
      }
      final previousAsset = _asset;
      final previousReference = _reference;
      setState(() {
        _asset = asset;
        _reference = reference;
        _failed = false;
      });
      if (previousAsset != null) {
        // 等上一帧的画笔让出纹理，再释放旧资源。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          previousAsset.dispose();
          previousReference?.dispose();
        });
      }
    } catch (error) {
      asset?.dispose();
      reference?.dispose();
      if (!mounted || generation != _loadGeneration) return;
      debugPrint('魔树候选资产加载失败：$error');
      if (_asset == null) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  void dispose() {
    _asset?.dispose();
    _reference?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asset = _asset;
    if (asset != null &&
        widget.readingView != null &&
        !widget.compareTree &&
        _reference == null &&
        widget.onOpen != null) {
      return RepaintBoundary(
        child: IllustratedReadingSurface(
          asset: asset,
          view: widget.readingView!,
          onOpen: widget.onOpen!,
          showRootGlow: widget.showRootGlow,
          activePlaques: widget.activePlaques,
          debugOverlay: widget.debugOverlay,
        ),
      );
    }
    return RepaintBoundary(
      child: asset != null
          ? CustomPaint(
              painter: _StaticArtPainter(
                asset,
                readingView: widget.readingView,
                compareTree: widget.compareTree,
                showRootGlow: widget.showRootGlow,
                activePlaques: widget.activePlaques,
                debugOverlay: widget.debugOverlay,
                reference: _reference,
              ),
              child: const SizedBox.expand(),
            )
          : Center(
              child: _failed
                  ? const Text('魔树候选资产加载失败')
                  : const CircularProgressIndicator(),
            ),
    );
  }
}

class _StaticArtPainter extends CustomPainter {
  const _StaticArtPainter(
    this.asset, {
    required this.readingView,
    required this.compareTree,
    required this.showRootGlow,
    required this.activePlaques,
    required this.debugOverlay,
    this.reference,
  });

  final IllustratedArtAsset asset;
  final FidelityReadingView? readingView;
  final bool compareTree;
  final bool showRootGlow;
  final Set<String> activePlaques;
  final bool debugOverlay;
  final ui.Image? reference;

  @override
  void paint(Canvas canvas, Size size) {
    final view = readingView;
    if (compareTree || reference != null) {
      asset.drawComparison(canvas, size, view: view, master: reference);
      return;
    }
    if (view != null) {
      asset.drawReading(
        canvas,
        size,
        view: view,
        showRootGlow: showRootGlow,
        activePlaques: activePlaques,
        debugOverlay: debugOverlay,
      );
      return;
    }
    final fitted = applyBoxFit(BoxFit.contain, asset.canvas, size).destination;
    final bounds = Alignment.center.inscribe(fitted, Offset.zero & size);
    canvas.save();
    final scale = fitted.width / asset.canvas.width;
    canvas.translate(bounds.left, asset.overviewTop(size, scale));
    canvas.scale(scale);
    asset.draw(
      canvas,
      showRootGlow: showRootGlow,
      activePlaques: activePlaques,
      debugOverlay: debugOverlay,
      titles: const {
        'chapter-a': '第一章',
        'chapter-b': '第二章',
        'section-a': '第一节',
        'section-b': '第二节',
      },
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StaticArtPainter oldDelegate) =>
      asset != oldDelegate.asset ||
      readingView != oldDelegate.readingView ||
      compareTree != oldDelegate.compareTree ||
      showRootGlow != oldDelegate.showRootGlow ||
      activePlaques != oldDelegate.activePlaques ||
      debugOverlay != oldDelegate.debugOverlay ||
      reference != oldDelegate.reference;
}

/// 独立复验在同一阅读帧切换树体来源，不替换焦点、枝牌或相机。
class ReadingArtComparison extends InheritedWidget {
  const ReadingArtComparison({
    super.key,
    required this.showDetail,
    required this.master,
    this.matureCloseup,
    this.supportStudy = false,
    required super.child,
  });
  final bool showDetail;
  final bool supportStudy;
  final ui.Image? master;
  final void Function(Canvas, Rect?)? matureCloseup;
  @override
  bool updateShouldNotify(ReadingArtComparison oldWidget) =>
      oldWidget.supportStudy != supportStudy ||
      oldWidget.showDetail != showDetail ||
      oldWidget.master != master ||
      oldWidget.matureCloseup != matureCloseup;
}

/// 直接用当帧绘制的纸窗做命中判断，避免转屏或生长时沿用旧矩形。
class IllustratedReadingSurface extends StatefulWidget {
  const IllustratedReadingSurface({
    super.key,
    required this.asset,
    required this.view,
    required this.onOpen,
    this.onSelect,
    this.onHold,
    this.paperTarget,
    this.progress = const {},
    this.firstPair = false,
    this.onlyAssigned = false,
    this.chapterPort,
    this.cameraPort,
    this.gestureKey,
    this.treeOrigin,
    this.drawCurrentTree,
    this.overview = 0,
    this.drawBranches,
    this.titles = const {},
    this.showRootGlow = false,
    this.activePlaques = const {},
    this.debugOverlay = false,
  });
  final IllustratedArtAsset asset;
  final FidelityReadingView view;
  final ValueChanged<String> onOpen;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onHold;
  final Widget Function(String, Widget)? paperTarget;
  final Map<String, double> progress;
  final bool firstPair;
  final bool onlyAssigned;
  final Key? gestureKey;
  final Offset? chapterPort, cameraPort, treeOrigin;
  final CurrentReadingTree? drawCurrentTree;
  final double overview;
  final ReadingBranches? drawBranches;
  final Map<String, String> titles;
  final bool showRootGlow, debugOverlay;
  final Set<String> activePlaques;
  @override
  State<IllustratedReadingSurface> createState() => _ReadingSurfaceState();
}

class _ReadingSurfaceState extends State<IllustratedReadingSurface>
    with SingleTickerProviderStateMixin {
  late final turn = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 320),
  )..addListener(() => setState(() {}));
  late _ReadingPainter painter;
  Map<String, Offset> from = const {};
  ({Rect frame, String title})? previousUpper;

  @override
  void didUpdateWidget(IllustratedReadingSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gestureKey != widget.gestureKey) pressed = second = null;
    if (widget.treeOrigin == null ||
        oldWidget.treeOrigin == null ||
        widget.overview != 0 ||
        oldWidget.overview != 0 ||
        widget.asset != oldWidget.asset) {
      if (turn.isAnimating) turn.value = 1;
    } else if (oldWidget.titles.containsKey('chapter-a') !=
        widget.titles.containsKey('chapter-a')) {
      // 折返取最近实绘位置，不能取尚未到达的目标章框。
      from = painter.centers;
      previousUpper = painter.upper;
      turn.forward(from: 0);
    }
  }

  @override
  void dispose() {
    turn.dispose();
    super.dispose();
  }

  String? pressed, second;
  @override
  Widget build(BuildContext context) {
    painter = _ReadingPainter(
      widget,
      View.of(context).devicePixelRatio,
      context.dependOnInheritedWidgetOfExactType<ReadingArtComparison>(),
      turn.isCompleted ? const {} : from,
      turn.isCompleted ? null : previousUpper,
      Curves.easeInOut.transform(turn.value),
    );
    // 单击要等双击判定结束，必须保留落指那一帧的纸窗归属。
    return Listener(
      key: widget.gestureKey,
      onPointerDown: (event) => pressed = painter.paperAt(event.localPosition),
      onPointerCancel: (_) => pressed = null,
      child: GestureDetector(
        excludeFromSemantics: widget.paperTarget != null,
        onLongPress: widget.onHold == null
            ? null
            : () {
                if (pressed case final id?) widget.onHold!(id);
              },
        onTap: widget.onSelect == null
            ? null
            : () {
                if (pressed case final id?) widget.onSelect!(id);
              },
        onDoubleTapDown: (details) {
          // 内层手势先收到第二次落指，此时外层 Listener 仍保留第一帧的席位。
          final id = painter.paperAt(details.localPosition);
          second = id == pressed ? id : null;
        },
        onDoubleTap: () {
          if (second case final id?) widget.onOpen(id);
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: painter, child: const SizedBox.expand()),
            // 拖动的落点由手指命中当前纸窗决定，浮影的锚点不参与换算。
            if (widget.paperTarget case final target?)
              for (final id in widget.titles.keys)
                target(id, CustomPaint(painter: _PaperHit(painter, id))),
          ],
        ),
      ),
    );
  }
}

class _PaperHit extends CustomPainter {
  _PaperHit(this.frame, this.id);
  final _ReadingPainter frame;
  final String id;

  @override
  bool hitTest(Offset position) => frame.paperAt(position) == id;

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_PaperHit oldDelegate) => false;
}

class _ReadingPainter extends CustomPainter {
  _ReadingPainter(
    this.surface,
    this.devicePixelRatio,
    this.comparison,
    this.from,
    this.previousUpper,
    this.turn,
  );
  final Map<String, Offset> from;
  final ({Rect frame, String title})? previousUpper;
  ({Rect frame, String title})? upper;
  final double turn;
  Map<String, Offset> centers = const {};
  final ReadingArtComparison? comparison;
  final double devicePixelRatio;
  final IllustratedReadingSurface surface;
  final paths = <String, Path>{};
  String? paperAt(Offset point) {
    for (final id in paths.keys.toList().reversed) {
      if (paths[id]!.contains(point)) return id;
    }
    return null;
  }

  @override
  bool hitTest(Offset position) => paperAt(position) != null;
  @override
  void paint(Canvas canvas, Size size) {
    final boxes = surface.asset.drawReading(
      canvas,
      size,
      view: surface.view,
      referenceTree: comparison?.master,
      supportStudy:
          comparison?.supportStudy == true &&
          surface.titles.containsKey('chapter-a'),
      matureCloseup: surface.titles.containsKey('chapter-a')
          ? comparison?.matureCloseup
          : null,
      showDetail: comparison?.showDetail ?? true,
      showRootGlow: surface.showRootGlow,
      activePlaques: surface.activePlaques,
      debugOverlay: surface.debugOverlay,
      paperPaths: paths,
      onlyAssigned: surface.onlyAssigned,
      chapterPort: surface.chapterPort,
      cameraPort: surface.cameraPort,
      treeOrigin: surface.treeOrigin,
      previousCenters: from,
      previousUpper: previousUpper,
      onUpper: (frame, title) => upper = (frame: frame, title: title),
      turn: turn,
      overview: surface.overview,
      drawBranches: surface.drawBranches,
      drawCurrentTree: surface.drawCurrentTree,
      devicePixelRatio: devicePixelRatio,
      growthProgress: surface.progress,
      firstPair: surface.firstPair,
      titles: surface.titles,
    );
    centers = {for (final e in boxes.entries) e.key: e.value.paper.center};
  }

  @override
  SemanticsBuilderCallback? get semanticsBuilder => surface.paperTarget == null
      ? null
      : (size) => [
          for (final entry in paths.entries)
            if (surface.titles.containsKey(entry.key) &&
                entry.value.getBounds().overlaps(Offset.zero & size))
              CustomPainterSemantics(
                key: ValueKey(entry.key),
                rect: entry.value.getBounds().intersect(Offset.zero & size),
                properties: SemanticsProperties(
                  label: surface.titles[entry.key],
                  textDirection: TextDirection.ltr,
                  button: true,
                  onTap: () => surface.onSelect?.call(entry.key),
                  onLongPress: () => surface.onHold?.call(entry.key),
                ),
              ),
        ];

  @override
  bool shouldRepaint(_ReadingPainter oldDelegate) => true;
}
