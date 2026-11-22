import 'package:flutter/material.dart';

import 'fidelity_static_asset.dart';

void main() => runApp(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    home: Builder(
      builder: (context) {
        final readingView = switch (Uri.base.queryParameters['view']) {
          'reading' => FidelityReadingView.lowerPair,
          'upper-chapter' => FidelityReadingView.upperChapter,
          'upper-section' => FidelityReadingView.upperSection,
          _ => null,
        };
        final viewport = readingView != null
            ? MediaQuery.sizeOf(context)
            : null;
        final wide =
            viewport != null &&
            viewport.width * MediaQuery.devicePixelRatioOf(context) > 1290;
        return FidelityCandidatePreview(
          key: ValueKey((wide, viewport, readingView)),
          readingView: readingView,
          wideReadingDetail: wide,
          readingViewport: viewport,
        );
      },
    ),
  ),
);

/// 独立预览从资源包解码静态候选，绘制与窗口尺寸共用同一等比变换。
class FidelityCandidatePreview extends StatefulWidget {
  const FidelityCandidatePreview({
    super.key,
    this.readingView,
    this.wideReadingDetail = false,
    this.readingViewport,
  });
  final FidelityReadingView? readingView;
  final bool wideReadingDetail;
  final Size? readingViewport;

  @override
  State<FidelityCandidatePreview> createState() =>
      _FidelityCandidatePreviewState();
}

class _FidelityCandidatePreviewState extends State<FidelityCandidatePreview> {
  FidelityStaticAsset? _asset;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final asset = await FidelityStaticAsset.load(
        'tree_fidelity_candidate/tree_art.json',
        loadReadingDetail: widget.readingView != null,
        wideReadingDetail: widget.wideReadingDetail,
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
      if (mounted) setState(() => _error = error);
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
    return Scaffold(
      backgroundColor: const Color(0xFFF5EAD0),
      body: RepaintBoundary(
        child: asset != null
            ? CustomPaint(
                painter: _CandidatePainter(
                  asset,
                  readingView: widget.readingView,
                ),
                child: const SizedBox.expand(),
              )
            : Center(
                child: _error != null
                    ? const Text('魔树候选资产加载失败')
                    : const CircularProgressIndicator(),
              ),
      ),
    );
  }
}

class _CandidatePainter extends CustomPainter {
  const _CandidatePainter(this.asset, {required this.readingView});
  final FidelityStaticAsset asset;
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
  bool shouldRepaint(_CandidatePainter oldDelegate) =>
      asset != oldDelegate.asset || readingView != oldDelegate.readingView;
}
