import 'package:flutter/material.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

/// 无数据库阅读样件，使用当前绘制帧的纸窗响应双击。
class FidelityReadingProbe extends StatefulWidget {
  const FidelityReadingProbe({
    super.key,
    required this.asset,
    required this.view,
    required this.onOpen,
    this.labelIds = const {},
    this.titlesById = const {},
    this.allIds = const {},
  });
  final IllustratedArtAsset asset;
  final FidelityReadingView view;
  final ValueChanged<String> onOpen;
  final Map<String, String> labelIds;
  final Map<String, String> titlesById;
  final Set<String> allIds;
  @override
  State<FidelityReadingProbe> createState() => _ProbeState();
}

class _ProbeState extends State<FidelityReadingProbe>
    with TickerProviderStateMixin {
  final active = <String, AnimationController>{};
  @override
  void didUpdateWidget(FidelityReadingProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final id in active.keys.toList()) {
      if (!widget.allIds.contains(id)) active.remove(id)!.dispose();
    }
    // 全集新增才播放，切换历史窗口不会重播。
    for (final id in widget.allIds.difference(oldWidget.allIds)) {
      final controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      );
      active[id] = controller;
      controller.addListener(() => setState(() {}));
      controller.forward().whenCompleteOrCancel(() {
        if (active[id] == controller && controller.isCompleted) {
          active.remove(id);
          controller.dispose();
        }
      });
    }
  }

  @override
  void dispose() {
    for (final c in active.values) {
      c.dispose();
    }
    active.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final painter = _ReadingPainter(
      widget.asset,
      widget.view,
      {
        for (final entry in widget.labelIds.entries)
          entry.key: active[entry.value]?.value ?? 1.0,
      },
      {
        for (final entry in widget.labelIds.entries)
          entry.key: ?widget.titlesById[entry.value],
      },
    );
    String? pending;
    return GestureDetector(
      onDoubleTapDown: (details) =>
          pending = painter.paperAt(details.localPosition),
      onDoubleTap: () {
        if (pending case final id?) widget.onOpen(widget.labelIds[id] ?? id);
      },
      child: CustomPaint(painter: painter, child: const SizedBox.expand()),
    );
  }
}

class _ReadingPainter extends CustomPainter {
  _ReadingPainter(this.asset, this.view, this.progress, this.titles);
  final Map<String, String> titles;
  final Map<String, double> progress;
  final IllustratedArtAsset asset;
  final FidelityReadingView view;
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
    asset.drawReading(
      canvas,
      size,
      view: view,
      paperPaths: paths,
      growthProgress: progress,
      titles: titles,
    );
  }

  @override
  bool shouldRepaint(_ReadingPainter oldDelegate) => true;
}
