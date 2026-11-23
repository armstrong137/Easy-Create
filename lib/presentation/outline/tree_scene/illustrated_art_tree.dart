import 'package:flutter/material.dart';

import 'illustrated_art_asset.dart';

/// 魔树静态场景，按当前视口选取阅读纹理并管理解码资源。
class IllustratedArtTree extends StatelessWidget {
  const IllustratedArtTree({
    super.key,
    required this.manifest,
    this.readingView,
    this.backgroundColor = const Color(0xFFF5EAD0),
  });

  final String manifest;
  final FidelityReadingView? readingView;
  final Color backgroundColor;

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
            key: ValueKey((manifest, readingView, viewport, wide)),
            manifest: manifest,
            readingView: readingView,
            wide: wide,
            readingViewport: viewport,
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
  });

  final String manifest;
  final FidelityReadingView? readingView;
  final bool wide;
  final Size? readingViewport;

  @override
  State<_StaticArtScene> createState() => _StaticArtSceneState();
}

class _StaticArtSceneState extends State<_StaticArtScene> {
  IllustratedArtAsset? _asset;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final asset = await IllustratedArtAsset.load(
        widget.manifest,
        loadReadingDetail: widget.readingView != null,
        wideReadingDetail: widget.wide,
        readingViewport: widget.readingViewport,
        readingView: widget.readingView ?? FidelityReadingView.lowerPair,
      );
      if (!mounted) {
        asset.dispose();
        return;
      }
      setState(() => _asset = asset);
    } catch (error) {
      debugPrint('魔树候选资产加载失败：$error');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _asset?.dispose();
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
  const _StaticArtPainter(this.asset, {required this.readingView});

  final IllustratedArtAsset asset;
  final FidelityReadingView? readingView;

  @override
  void paint(Canvas canvas, Size size) {
    final view = readingView;
    if (view != null) {
      asset.drawReading(canvas, size, view: view);
      return;
    }
    final fitted = applyBoxFit(BoxFit.contain, asset.canvas, size).destination;
    final bounds = Alignment.center.inscribe(fitted, Offset.zero & size);
    canvas.save();
    canvas.translate(bounds.left, bounds.top);
    canvas.scale(fitted.width / asset.canvas.width);
    asset.draw(
      canvas,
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
      asset != oldDelegate.asset || readingView != oldDelegate.readingView;
}
