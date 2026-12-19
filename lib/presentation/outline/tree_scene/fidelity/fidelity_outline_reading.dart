import 'fidelity_twigs.dart';
import 'package:flutter/widgets.dart';
import 'package:novel_app/domain/entities/outline_chapter.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_reading_probe.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart'
    show ReadingArtComparison;

/// 用正式仓库的大纲快照驱动阅读镜头，焦点切换不改变出生记录。
class FidelityOutlineReading extends StatefulWidget {
  const FidelityOutlineReading({
    super.key,
    required this.asset,
    this.twigs,
    this.drawCurrentTree,
    this.overview = false,
    required this.outline,
    required this.onOpen,
    this.onSelect,
    this.onHold,
    this.paperTarget,
    this.chapterId,
    this.sectionId,
  });
  final IllustratedArtAsset asset;
  final FidelityTwigs? twigs;
  final CurrentReadingTree? drawCurrentTree;
  final bool overview;
  final List<OutlineChapter> outline;
  final int? chapterId, sectionId;
  final ValueChanged<String> onOpen;
  final ValueChanged<String>? onSelect;
  final ValueChanged<String>? onHold;
  final Widget Function(String, Widget)? paperTarget;

  @override
  State<FidelityOutlineReading> createState() => _OutlineReadingState();

  Set<String> _ids() => {
    for (final item in outline) ...{
      'chapter:${item.chapter.id}',
      for (final section in item.sections) 'section:${section.id}',
    },
  };

  Widget _reading(Set<String> all) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final young = drawCurrentTree;
        final blend = young == null
            ? 1.0
            : ((young.age - .9) * 10).clamp(0.0, 1.0);
        final pose = young != null && blend > 0 && twigs != null
            ? asset.matureSeats(young, blend)
            : young;
        final paired = asset.hasFourReadingSeats(
          constraints.biggest,
          currentTree: pose,
        );
        final seats = <String, String>{}, titles = <String, String>{};
        final active = <String>{};
        var lowerChapter = -1;
        T bind<T>(
          String kind,
          List<T> items,
          int? focus,
          int Function(T) id,
          String Function(T) title,
        ) {
          final found = items.indexWhere((item) => id(item) == focus);
          final index = found < 0 ? items.length - 1 : found;
          void put(String slot, T item) {
            final key = '$kind:${id(item)}';
            seats['$kind-$slot'] = key;
            titles[key] = title(item);
            if (id(item) == id(items[index])) active.add('$kind-$slot');
          }

          if (paired &&
              items.length > 1 &&
              !(kind == 'chapter' && index >= 10)) {
            final start = index == 0 ? 0 : index - 1;
            put('a', items[start]);
            put('b', items[start + 1]);
            if (kind == 'chapter') lowerChapter = start + 1;
          } else {
            put('b', items[index]);
            if (kind == 'chapter') lowerChapter = index;
          }
          return items[index];
        }

        if (outline.isNotEmpty) {
          final current = bind(
            'chapter',
            outline,
            chapterId,
            (c) => c.chapter.id,
            (c) => c.chapter.title,
          );
          if (current.sections.isNotEmpty) {
            bind(
              'section',
              current.sections,
              sectionId,
              (s) => s.id,
              (s) => s.title,
            );
          }
        }
        final branches = twigs;
        final index = branches == null ? -1 : lowerChapter;
        final destination = index >= 0 ? branches!.tree.port(index) : null;
        final port = pose == null
            ? destination
            : blend == 0 || destination == null
            ? null
            : Offset.lerp(pose.ports['chapter-b'], destination, blend);
        final growingRoots =
            asset.usesWideChapters && index >= 0 && index < 10 && young != null
            ? {
                ...young.ports,
                // 幼苗顶部尚无木轴，中龄从下干过渡到两层节枝之间的主干。
                'chapter-a': Offset.lerp(
                  young.ports['chapter-b'],
                  Offset.lerp(
                    young.ports['section-b'],
                    young.ports['section-a'],
                    .42,
                  ),
                  ((young.age - .2) / .1).clamp(0.0, 1.0),
                )!,
              }
            : null;
        final upper = index > 0 && index < 10
            ? branches!.tree.port(index - 1)
            : null;
        Widget reading(
          Offset? camera,
          double extent, [
          Offset? origin,
          Offset? upperFrame,
        ]) => FidelityReadingProbe(
          chapterPort: index < 10
              ? port
              : branches!.tree
                    .branch(index)
                    .portAt((extent - index).clamp(0.0, 1.0)),
          cameraPort: drawCurrentTree == null ? camera : null,
          treeOrigin: origin,
          drawCurrentTree: pose,
          overview: overview,
          firstPair: asset.usesWideChapters && outline.length == 2,
          drawBranches: index < 10 && port == null && growingRoots == null
              ? null
              : (canvas, ports, supports, pixel) {
                  if (index >= 10) {
                    branches!.draw(
                      canvas,
                      [index],
                      extent: extent,
                      pixel: pixel,
                    );
                  }
                  branches!.drawSupports(
                    canvas,
                    ports,
                    pixel: pixel,
                    active: asset.usesWideChapters ? active : const {},
                    progress: supports,
                    attachment: blend,
                    growingRoots: growingRoots,
                    lowerRoot:
                        asset.usesWideChapters && index >= 0 && index < 10
                        ? (origin == null ? destination : camera)
                        : null,
                    upperRoot: upper == null ? null : upperFrame ?? upper,
                    sectionRoot: index < 10 && active.contains('chapter-a')
                        ? upperFrame ?? upper
                        : null,
                  );
                },
          asset: asset,
          view: FidelityReadingView.lowerPair,
          labelIds: seats,
          titlesById: titles,
          allIds: all,
          onOpen: onOpen,
          onSelect: onSelect,
          onHold: onHold,
          paperTarget: paperTarget,
          onlyAssigned: true,
          activePlaques: active,
        );
        final target = destination ?? asset.readingChapterPort;
        if (branches == null || target == null) {
          return reading(null, outline.length.toDouble());
        }
        // 镜头补间和当帧纸窗共用同一双章构图，冠层单章沿用原布局。
        final study =
            seats.containsKey('chapter-a') &&
            context
                    .dependOnInheritedWidgetOfExactType<ReadingArtComparison>()
                    ?.supportStudy ==
                true;
        final origin =
            asset.usesWideChapters && paired && young == null && index >= 0
            ? asset.readingOrigin(
                constraints.biggest,
                target,
                seats.keys,
                supportStudy: study,
              )
            : null;
        // 数量仅驱动枝轴，翻页只改变镜头，纸牌仍按各自 ID 独立出生。
        return TweenAnimationBuilder<double>(
          tween: Tween<double>(end: outline.length.toDouble()),
          duration: const Duration(milliseconds: 800),
          builder: (_, extent, _) => TweenAnimationBuilder<Offset>(
            tween: Tween<Offset>(end: target),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeInOut,
            builder: (_, camera, _) => origin == null
                ? reading(camera, extent)
                : TweenAnimationBuilder<Offset>(
                    tween: Tween<Offset>(end: origin),
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeInOut,
                    builder: (_, position, _) => TweenAnimationBuilder<Offset>(
                      // 上章木轴与下章镜头同步，折返从当前帧接续。
                      tween: Tween<Offset>(end: upper ?? target),
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeInOut,
                      builder: (_, root, _) =>
                          reading(camera, extent, position, root),
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class _OutlineReadingState extends State<FidelityOutlineReading> {
  // 仓库变更会发布新快照。镜头补间和历史滑动只需重绑可见席位。
  late Set<String> ids = widget._ids();

  @override
  void didUpdateWidget(FidelityOutlineReading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.outline, widget.outline)) ids = widget._ids();
  }

  @override
  Widget build(BuildContext context) => widget._reading(ids);
}
