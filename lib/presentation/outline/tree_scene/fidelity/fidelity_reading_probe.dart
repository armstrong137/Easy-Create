import 'package:flutter/material.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

/// 无数据库阅读样件，使用当前绘制帧的纸窗响应双击。
class FidelityReadingProbe extends StatefulWidget {
  const FidelityReadingProbe({
    super.key,
    required this.asset,
    required this.view,
    required this.onOpen,
    this.onSelect,
    this.onHold,
    this.paperTarget,
    this.labelIds = const {},
    this.titlesById = const {},
    this.allIds = const {},
    this.onlyAssigned = false,
    this.chapterPort,
    this.cameraPort,
    this.treeOrigin,
    this.drawCurrentTree,
    this.overview = false,
    this.firstPair = false,
    this.drawBranches,
    this.activePlaques = const {},
  });
  final IllustratedArtAsset asset;
  final FidelityReadingView view;
  final ValueChanged<String> onOpen;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onHold;
  final Widget Function(String, Widget)? paperTarget;
  final Map<String, String> labelIds;
  final Map<String, String> titlesById;
  final Set<String> allIds;
  final bool onlyAssigned;
  final Offset? chapterPort, cameraPort, treeOrigin;
  final CurrentReadingTree? drawCurrentTree;
  final bool overview, firstPair;
  final void Function(Canvas, Map<String, Offset>, Map<String, double>, double)?
  drawBranches;
  final Set<String> activePlaques;
  @override
  State<FidelityReadingProbe> createState() => _ProbeState();
}

class _ProbeState extends State<FidelityReadingProbe>
    with TickerProviderStateMixin {
  final active = <AnimationController, Set<String>>{};
  @override
  void didUpdateWidget(FidelityReadingProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(widget.allIds, oldWidget.allIds)) return;
    active.removeWhere((controller, ids) {
      ids.retainAll(widget.allIds);
      if (ids.isNotEmpty) return false;
      controller.dispose();
      return true;
    });
    // 同一快照新增的牌同帧出生。后续批次独立计时，历史切换不重播。
    final added = widget.allIds.difference(oldWidget.allIds);
    if (added.isEmpty) return;
    final controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    active[controller] = added;
    controller.addListener(() => setState(() {}));
    controller.forward().whenComplete(() {
      if (active.remove(controller) != null) controller.dispose();
    });
  }

  @override
  void dispose() {
    for (final c in active.keys) {
      c.dispose();
    }
    active.clear();
    super.dispose();
  }

  double progressFor(String id) {
    for (final batch in active.entries) {
      if (batch.value.contains(id)) return batch.key.value;
    }
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    final branches = widget.drawBranches;
    final progress = {
      for (final entry in widget.labelIds.entries)
        entry.key: progressFor(entry.value),
    };
    // 深层节牌先伸出接枝，再在同一出生周期内展开框纸。
    final supports = <String, double>{};
    if (branches != null) {
      final g = progress['chapter-b'];
      if (widget.firstPair && g != null) {
        supports['chapter-b'] = (g / .65).clamp(0.0, 1.0);
      }
      for (final slot in ['section-a', 'section-b']) {
        final g = progress[slot];
        if (g == null) continue;
        supports[slot] = (g / .3).clamp(0.0, 1.0);
        if (g < .65) progress[slot] = ((g - .3) * .65 / .35).clamp(0.0, .65);
      }
    }
    // 缩放仅更新可见牌和绘制投影，不逐帧重建整本书的 ID 集合。
    return TweenAnimationBuilder<double>(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOut,
      tween: Tween<double>(end: widget.overview ? 1 : 0),
      builder: (_, zoom, _) => IllustratedReadingSurface(
        // 席位换人时丢弃仍在等待双击的手势，出生控制器保留在外层。
        gestureKey: ValueKey((
          widget.labelIds['chapter-a'],
          widget.labelIds['chapter-b'],
          widget.labelIds['section-a'],
          widget.labelIds['section-b'],
        )),
        asset: widget.asset,
        onlyAssigned: widget.onlyAssigned,
        chapterPort: widget.chapterPort,
        drawCurrentTree: widget.drawCurrentTree,
        cameraPort: widget.cameraPort,
        treeOrigin: widget.treeOrigin,
        overview: zoom,
        drawBranches: branches == null
            ? null
            : (canvas, ports, matrix) => branches(
                canvas,
                ports,
                supports,
                1 / Offset(matrix[0], matrix[1]).distance,
              ),
        activePlaques: widget.activePlaques,
        view: widget.view,
        onSelect: widget.onSelect == null
            ? null
            : (id) => widget.onSelect!(widget.labelIds[id] ?? id),
        onOpen: (id) => widget.onOpen(widget.labelIds[id] ?? id),
        onHold: widget.onHold == null
            ? null
            : (id) => widget.onHold!(widget.labelIds[id] ?? id),
        paperTarget: widget.paperTarget == null
            ? null
            : (id, hit) => widget.paperTarget!(widget.labelIds[id] ?? id, hit),
        progress: progress,
        firstPair: widget.firstPair,
        titles: {
          for (final entry in widget.labelIds.entries)
            entry.key: ?widget.titlesById[entry.value],
        },
      ),
    );
  }
}
