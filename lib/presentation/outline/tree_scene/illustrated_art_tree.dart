import 'dart:ui' as ui;

import 'package:flutter/material.dart';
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
  });

  final String manifest;
  final FidelityReadingView? readingView;
  final Color backgroundColor;
  final bool compareTree;
  final bool showRootGlow;
  final Set<String> activePlaques;
  final bool debugOverlay;
  final String? referenceAsset;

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
