import 'dart:async';
import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../domain/entities/outline_chapter.dart';
import '../section/section_page.dart';
import '../section/card_editor_page.dart';
import '../home/planet_scene/planet_scene.dart' show advanced3DProvider;
import '../shared/soft_toast.dart';
import '../shared/title_save_dialog.dart';
import 'label_layout.dart';
import 'magic_carpet.dart';
import 'outline_controller.dart';
import 'tree_scene/fidelity/fidelity_outline_reading.dart';
import 'tree_scene/fidelity/fidelity_resources.dart';
import 'tree_scene/tree_scene.dart';
import 'tree_scene/tree_scene_controller.dart';
import 'tree_scene/tree_scene_gestures.dart';
import 'tree_scene/illustrated_tree_scene.dart';
import 'tree_scene/tree_standin.dart';
import 'tree_scene/illustrated_tree_viewport.dart';
import 'tree_scene/illustrated_tree_trunk.dart';
import 'tree_scene/sapling_plaque.dart';
import 'tree_scene/illustrated_tree_camera_layout.dart';
import 'tree_scene/organic_tree.dart';
import 'tree_scene/organic_tree_study.dart';
import 'tree_scene/organic_tree_projection.dart';
import 'tree_scene/organic_branch.dart' show organicBranchRootRatio;
import 'tree_scene/organic_tree_camera_layout.dart';

/// 某小说的大纲流（章+节），魔树数据源
final outlineProvider = StreamProvider.family<List<OutlineChapter>, int>(
  (ref, novelId) => ref.watch(novelRepositoryProvider).watchOutline(novelId),
);

/// 某小说下"已挂靠小节的灵感"，按 section_id 分组（新的在前）。
/// 大纲页在每个小节标签下显示最新几条。
final sectionInspirationsProvider =
    StreamProvider.family<Map<int, List<Inspiration>>, int>(
      (ref, novelId) =>
          ref.watch(novelRepositoryProvider).watchSectionInspirations(novelId),
    );

/// 某小说下"直接挂靠到章的灵感"，按 chapter_id 分组（新的在前）。
final chapterInspirationsProvider =
    StreamProvider.family<Map<int, List<Inspiration>>, int>(
      (ref, novelId) =>
          ref.watch(novelRepositoryProvider).watchChapterInspirations(novelId),
    );

/// 羊皮纸背景与深树皮文字色。
const _parchment = Color(0xFFFDF6EC);
const _ink = Color(0xFF3A2A18);
const _enableExperimentalTree3D = bool.fromEnvironment(
  'ENABLE_EXPERIMENTAL_TREE_3D',
);

/// 大纲页｜高保真 2D 魔树正式场景
///
/// Flutter 持有数据库、树龄、枝牌与弹层；实验 3D 仅由编译期开关启用。
/// 左半屏切章，右半屏切当前章的小节；双击空白分别新增章或节。
/// 枝牌支持进入小节、重命名与删除，灵感可以拖放到章或节。
class OutlinePage extends ConsumerStatefulWidget {
  const OutlinePage({
    super.key,
    required this.novelId,
    required this.title,
    this.treeSceneBuilder,
    this.enableFidelity = true,
    this.enableIllustratedCamera = const bool.fromEnvironment(
      'ENABLE_ILLUSTRATED_TREE_CAMERA', defaultValue: true),
  });

  final int novelId;
  final String title;
  final bool enableIllustratedCamera;
  final bool enableFidelity;
  final Widget Function(TreeSceneController controller)? treeSceneBuilder;

  @override
  ConsumerState<OutlinePage> createState() => _OutlinePageState();
}

class _OutlinePageState extends ConsumerState<OutlinePage> {
  FidelityResources? _resources;
  late final _loading = _loadArt();
  Future<FidelityResources> _loadArt() async {
    try {
      final resources = await FidelityResources.load(keepLoading: () => mounted);
      if (mounted) {
        _resources = resources;
      } else {
        resources.dispose();
      }
      return resources;
    } catch (error, stack) {
      if (mounted) debugPrint('高清魔树加载失败，已切换备用绘制。$error\n$stack');
      rethrow;
    }
  }
  bool _treeOverview = false;
  late final TreeSceneController _treeSceneController;
  late final OutlineController _outlineController;
  StreamSubscription? _treeSceneEvents;
  final TreeSceneGestures _realtimeGestures = TreeSceneGestures();
  late final TreeDragBridge _realtimeDragBridge;
  final GlobalKey _realtimeTreeKey = GlobalKey();
  final Set<String> _awaitingProjection = {};
  final Set<String> _projectedOnce = {};
  Set<String>? _knownIllustratedNodeKeys;
  final Set<String> _growingIllustratedNodeKeys = {};
  bool _creatingChapter = false;
  bool _creatingSection = false;

  /// 上次设给魔毯的缩边栏状态，避免每帧重复通知。
  bool _lastTuck = false;

  @override
  void initState() {
    super.initState();
    _treeSceneController = TreeSceneController();
    _realtimeDragBridge = TreeDragBridge(
      now: DateTime.now,
      send: _treeSceneController.setDragPoint,
    );
    final repository = ref.read(novelRepositoryProvider);
    _outlineController = OutlineController(
      novelId: widget.novelId,
      scene: _treeSceneController,
      createChapter: () => repository.createChapter(novelId: widget.novelId),
      createSection: (chapterId) =>
          repository.createSection(chapterId: chapterId),
      renameChapter: repository.renameChapter,
      renameSection: repository.renameSection,
      deleteChapter: repository.deleteChapter,
      deleteSection: repository.deleteSection,
    );
    _treeSceneEvents = _treeSceneController.events.listen(
      _outlineController.onSceneEvent,
    );
    _treeSceneController.addListener(_clearProjectedBridges);
  }

  void _clearProjectedBridges() {
    final projected = {
      for (final item in _treeSceneController.visibleLabels)
        '${item.kind}:${item.id}',
    };
    _projectedOnce.addAll(projected);
    if (_awaitingProjection.isEmpty) return;
    _awaitingProjection.removeWhere(projected.contains);
  }

  void _bridgeUntilProjected(String key) {
    if (_knownIllustratedNodeKeys?.contains(key) ?? false) return;
    if (_projectedOnce.contains(key)) return;
    _awaitingProjection.add(key);
  }

  void _markIllustratedGrowthStarted(String key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_growingIllustratedNodeKeys.remove(key)) return;
      setState(() {});
    });
  }

  int _illustratedNodeCount(List<OutlineChapter> outline) => outline.fold<int>(
    outline.length,
    (total, chapter) => total + chapter.sections.length,
  );

  Set<String> _illustratedNodeKeys(List<OutlineChapter> outline) => {
    for (final chapter in outline) ...{
      'chapter:${chapter.chapter.id}',
      for (final section in chapter.sections) 'section:${section.id}',
    },
  };

  void _syncIllustratedNodeGrowth(
    List<OutlineChapter> outline, {
    required bool enabled,
  }) {
    if (!enabled) {
      _knownIllustratedNodeKeys = null;
      _growingIllustratedNodeKeys.clear();
      return;
    }
    final current = _illustratedNodeKeys(outline);
    final known = _knownIllustratedNodeKeys;
    if (known != null) {
      _growingIllustratedNodeKeys.addAll(current.difference(known));
    }
    _knownIllustratedNodeKeys = current;
    _awaitingProjection.removeAll(current);
  }

  Future<void> _precacheIllustratedMutation(int nextNodeCount) => Future.wait([
    precacheImage(
      AssetImage(illustratedTreeAssetForNodeCount(nextNodeCount)),
      context,
    ),
    precacheImage(const AssetImage(illustratedBranchAsset), context),
  ]);

  @override
  void dispose() {
    _resources?.dispose();
    carpetTucked.value = false; // 离开大纲页恢复完整魔毯球
    _treeSceneEvents?.cancel();
    _treeSceneController.removeListener(_clearProjectedBridges);
    _outlineController.dispose();
    _treeSceneController.dispose();
    super.dispose();
  }

  int? _currentChapterId(List<OutlineChapter> outline) {
    final focused = _outlineController.focusedChapterId;
    if (focused != null && outline.any((item) => item.chapter.id == focused)) {
      return focused;
    }
    return outline.isEmpty ? null : outline.last.chapter.id;
  }

  Future<void> _createChapter(List<OutlineChapter> outline) async {
    if (_creatingChapter) return;
    setState(() => _creatingChapter = true);
    HapticFeedback.lightImpact();
    try {
      if (_resources == null) {
        await _precacheIllustratedMutation(_illustratedNodeCount(outline) + 1);
      }
      if (!mounted) return;
      final chapter = await _outlineController.addChapter();
      if (mounted) {
        setState(() => _bridgeUntilProjected('chapter:${chapter.id}'));
      }
    } catch (_) {
      if (mounted) showSoftToast(context, '创建章节失败，请稍后再试');
    } finally {
      if (mounted) setState(() => _creatingChapter = false);
    }
  }

  Future<void> _createSection(List<OutlineChapter> outline) async {
    if (_creatingSection) return;
    final chapterId = _currentChapterId(outline);
    if (chapterId == null) {
      showSoftToast(context, '先点左边空白，长出第一根章枝吧');
      return;
    }
    setState(() => _creatingSection = true);
    HapticFeedback.lightImpact();
    try {
      if (_resources == null) {
        await _precacheIllustratedMutation(_illustratedNodeCount(outline) + 1);
      }
      if (!mounted) return;
      final section = await _outlineController.addSection(chapterId);
      if (mounted) {
        setState(() => _bridgeUntilProjected('section:${section.id}'));
      }
    } catch (_) {
      if (mounted) showSoftToast(context, '创建小节失败，请稍后再试');
    } finally {
      if (mounted) setState(() => _creatingSection = false);
    }
  }

  Widget _realtimeTreeBody(
    List<OutlineChapter> outline, {
    required bool enable3D,
    FidelityResources? art,
  }) {
    void focusChapter(int chapterId, {bool animate = true}) {
      _outlineController.focusChapter(chapterId, animate: animate);
      if (mounted) setState(() {});
    }

    void moveChapter(TreeGestureDirection direction) {
      if (direction == TreeGestureDirection.none || outline.isEmpty) return;
      final focused = _outlineController.focusedChapterId;
      var index = outline.indexWhere((item) => item.chapter.id == focused);
      if (index < 0) index = outline.length - 1;
      final delta = direction == TreeGestureDirection.previous ? -1 : 1;
      final next = (index + delta).clamp(0, outline.length - 1);
      focusChapter(outline[next].chapter.id);
    }

    void moveSection(TreeGestureDirection direction) {
      if (direction == TreeGestureDirection.none || outline.isEmpty) return;
      final chapterId =
          _outlineController.focusedChapterId ?? outline.last.chapter.id;
      OutlineChapter? chapter;
      for (final item in outline) {
        if (item.chapter.id == chapterId) chapter = item;
      }
      if (chapter == null || chapter.sections.isEmpty) return;
      final focused = _outlineController.focusedSectionId(chapterId);
      var index = chapter.sections.indexWhere(
        (section) => section.id == focused,
      );
      if (index < 0) index = chapter.sections.length - 1;
      final delta = direction == TreeGestureDirection.previous ? -1 : 1;
      final next = (index + delta).clamp(0, chapter.sections.length - 1);
      final sectionId = chapter.sections[next].id;
      _outlineController.focusSection(chapterId, sectionId);
      setState(() {});
    }

    PlacedLabel? projectedLabel(TreeLabelProjection projection) {
      if (projection.kind == 'chapter') {
        for (final item in outline) {
          if (item.chapter.id == projection.id) {
            return PlacedLabel(
              text: item.chapter.title,
              chapterId: item.chapter.id,
            );
          }
        }
      } else {
        for (final item in outline) {
          for (final section in item.sections) {
            if (section.id == projection.id) {
              return PlacedLabel(text: section.title, sectionId: section.id);
            }
          }
        }
      }
      return null;
    }

    Future<void> assignInspiration(
      Inspiration inspiration,
      PlacedLabel label,
    ) async {
      final repository = ref.read(inspirationRepositoryProvider);
      try {
        if (label.chapterId != null) {
          await repository.assignToChapter(inspiration.id, label.chapterId!);
        } else if (label.sectionId != null) {
          await repository.assignToSection(inspiration.id, label.sectionId!);
        } else {
          return;
        }
        magicCarpetKey.currentState?.collapse();
      } catch (_) {
        if (mounted) showSoftToast(context, '挂靠失败，请核对卡片归属后重试');
      }
    }

    Future<void> acceptInspiration(Inspiration inspiration) async {
      final hit = _treeSceneController.dragHit;
      _treeSceneController.endDrag();
      _realtimeDragBridge.reset();
      if (hit == null) return;
      await assignInspiration(
        inspiration,
        PlacedLabel(
          text: '',
          chapterId: hit.kind == 'chapter' ? hit.id : null,
          sectionId: hit.kind == 'section' ? hit.id : null,
        ),
      );
    }

    if (art != null) {
      final current = _currentChapterId(outline);
      final owner = outline.where((c) => c.chapter.id == current).firstOrNull;
      final age = (_illustratedNodeCount(outline) / 10).clamp(0.0, 1.0);
      // 仓库可能已发布下一帧。只允许当前作品和当前章节中的真实 ID 响应操作。
      PlacedLabel? labelOf(String key) {
        if (!identical(ref.read(outlineProvider(widget.novelId)).value, outline)) {
          return null;
        }
        final id = int.parse(key.split(':').last);
        if (key.startsWith('chapter:')) {
          final item = outline.where((c) => c.chapter.id == id).firstOrNull;
          return item == null ? null : PlacedLabel(text: item.chapter.title, chapterId: id);
        }
        final section = owner?.sections.where((s) => s.id == id).firstOrNull;
        return section == null ? null : PlacedLabel(text: section.title, sectionId: id);
      }

      void select(String key) {
        final label = labelOf(key);
        if (label == null) return;
        if (label.chapterId case final id?) {
          focusChapter(id, animate: false);
        } else {
          _outlineController.focusSection(current!, label.sectionId!);
          setState(() {});
          _openSection(label);
        }
      }

      final size = MediaQuery.sizeOf(context);
      final sideActions = size.width >= 620 && size.aspectRatio > 1.4;
      return CustomPaint(
        painter: FidelityParchment(art.asset, View.of(context).devicePixelRatio),
        child: SafeArea(
          // 保留整张画布，树冠镜头的木干可以一直画到屏幕底端。
          child: Stack(
            children: [
              Positioned.fill(
                child: LayoutBuilder(builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onVerticalDragStart: (d) => _realtimeGestures.begin(
                      x: d.localPosition.dx, width: width,
                    ),
                    onVerticalDragUpdate: (d) => _realtimeGestures.update(
                      deltaY: d.delta.dy, x: d.localPosition.dx, width: width,
                    ),
                    onVerticalDragCancel: _realtimeGestures.cancel,
                    onVerticalDragEnd: (_) {
                      final side = _realtimeGestures.owner;
                      final direction = _realtimeGestures.end();
                      if (side == TreeGestureOwner.chapter) moveChapter(direction);
                      if (side == TreeGestureOwner.section) moveSection(direction);
                    },
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _creationZones(outline),
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: age),
                            duration: const Duration(milliseconds: 1400),
                            builder: (_, value, _) => FidelityOutlineReading(
                              asset: art.asset,
                              twigs: art.twigs,
                              drawCurrentTree: value == 1 ? null : art.growth.reading(value),
                              overview: outline.isEmpty || _treeOverview,
                              outline: outline,
                              chapterId: current,
                              sectionId: current == null ? null : _outlineController.focusedSectionId(current),
                              onSelect: select,
                              onOpen: (key) {
                                final label = labelOf(key);
                                if (label == null) return;
                                if (label.chapterId != null) {
                                  _rename(label);
                                } else {
                                  select(key);
                                }
                              },
                              onHold: (key) {
                                final label = labelOf(key);
                                if (label != null) _showBranchMenu(label);
                              },
                              paperTarget: (key, hit) => DragTarget<Inspiration>(
                                key: ValueKey('纸窗_$key'),
                                hitTestBehavior: HitTestBehavior.deferToChild,
                                onWillAcceptWithDetails: (_) => labelOf(key) != null,
                                onAcceptWithDetails: (details) async {
                                  final label = labelOf(key);
                                  if (label == null) return;
                                  await assignInspiration(details.data, label);
                                },
                                builder: (_, _, _) => hit,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
              if (sideActions)
                Positioned(
                  left: 14,
                  top: 56,
                  bottom: 12,
                  child: Center(child: _readingActions(outline, vertical: true)),
                )
              else
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Center(child: _readingActions(outline)),
                ),
            ],
          ),
        ),
      );
    }

    return SizedBox.expand(
      child: LayoutBuilder(
        builder: (context, constraints) => DragTarget<Inspiration>(
          onWillAcceptWithDetails: (_) => outline.isNotEmpty,
          onMove: (details) {
            final box =
                _realtimeTreeKey.currentContext?.findRenderObject()
                    as RenderBox?;
            if (box == null) return;
            final local = box.globalToLocal(details.offset);
            _realtimeDragBridge.update(
              x: local.dx / box.size.width,
              y: local.dy / box.size.height,
            );
          },
          onLeave: (_) {
            _treeSceneController.endDrag();
            _realtimeDragBridge.reset();
          },
          onAcceptWithDetails: (details) => acceptInspiration(details.data),
          builder: (context, candidates, rejected) => AnimatedBuilder(
            animation: _treeSceneController,
            builder: (context, _) {
              final staticMode =
                  !enable3D || _treeSceneController.useStaticFallback;

              Widget labelHotspot(TreeLabelProjection projection) {
                final label = projectedLabel(projection);
                if (label == null) return const SizedBox.shrink();
                return Positioned.fromRect(
                  rect: Rect.fromLTWH(
                    projection.rect.left * constraints.maxWidth,
                    projection.rect.top * constraints.maxHeight,
                    projection.rect.width * constraints.maxWidth,
                    projection.rect.height * constraints.maxHeight,
                  ),
                  child: Semantics(
                    label: label.text,
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: label.sectionId != null
                          ? () => _openSection(label)
                          : () => focusChapter(label.chapterId!),
                      onDoubleTap: label.chapterId != null
                          ? () => _onDoubleTap(label)
                          : null,
                      onLongPress: () => _showBranchMenu(label),
                      child: _treeSceneController.dragHit?.id == projection.id
                          ? DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: const Color(0x99D9A441),
                                  width: 2,
                                ),
                              ),
                            )
                          : const SizedBox.expand(),
                    ),
                  ),
                );
              }

              Widget staticLabel(
                PlacedLabel label,
                Rect rect, {
                required IllustratedBranchSide side,
                required bool selected,
                double? maxSupportRadius,
                double treeScale = 1,
                Path? trunkMask,
                double barkAge = 1,
                ui.Image? bark,
                OrganicTreeProjection? treeProjection,
                Offset? treeAnchor,
              }) {
                final key = label.chapterId != null
                    ? Key('静态章热区_${label.chapterId}')
                    : Key('静态节热区_${label.sectionId}');
                final interactionKey = label.chapterId != null
                    ? Key('静态章交互_${label.chapterId}')
                    : Key('静态节交互_${label.sectionId}');
                final revealKey = label.chapterId != null
                    ? 'chapter:${label.chapterId}'
                    : 'section:${label.sectionId}';
                final animateIn = _growingIllustratedNodeKeys.contains(
                  revealKey,
                );
                if (animateIn && staticMode) {
                  _markIllustratedGrowthStarted(revealKey);
                }
                Widget plaque(Path? currentTrunkMask, [Offset? supportRoot]) => Semantics(
                    label: label.text,
                    button: true,
                    child: IllustratedBranchHitRegion(
                      enabled: widget.enableIllustratedCamera,
                      child: GestureDetector(
                      key: interactionKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (label.sectionId != null) {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => SectionPage(
                                sectionId: label.sectionId!,
                                initialTitle: label.text,
                              ),
                            ),
                          );
                          return;
                        }
                        focusChapter(label.chapterId!, animate: false);
                      },
                      onDoubleTap: label.chapterId != null
                          ? () => _onDoubleTap(label)
                          : null,
                      onLongPress: () => _showBranchMenu(label),
                      child: DragTarget<Inspiration>(
                        key: key,
                        onWillAcceptWithDetails: (_) => true,
                        onAcceptWithDetails: (details) =>
                            assignInspiration(details.data, label),
                        builder: (context, candidates, rejected) =>
                            ExcludeSemantics(
                              child: _illustratedNodeCount(outline) == 1 && !widget.enableIllustratedCamera
                                ? SaplingPlaqueTitle(title: label.text,
                                    selected: selected || candidates.isNotEmpty)
                                : IllustratedBranchPlaque(
                                title: label.text,
                                side: side,
                                selected: selected || candidates.isNotEmpty,
                                animateIn: animateIn,
                                organicGrowth: widget.enableIllustratedCamera,
                                maxSupportRadius: maxSupportRadius,
                                treeScale: treeScale,
                                trunkMask: currentTrunkMask,
                                supportRoot: supportRoot,
                                barkAge: barkAge,
                                bark: bark,
                              ),
                            ),
                      ),
                    ),
                    ),
                );
                if (widget.enableIllustratedCamera) {
                  final origin = treeProjection?.origin ?? Offset.zero;
                  final scale = treeProjection?.scale ?? 1;
                  // 母版坐标补间不携带旧投影的偏移或缩放，扩顶和转屏时枝根仍对齐。
                  final nativeRect = Rect.fromLTWH(
                    (rect.left - origin.dx) / scale, (rect.top - origin.dy) / scale,
                    rect.width / scale, rect.height / scale);
                  return TweenAnimationBuilder<Rect?>(
                    key: ValueKey(revealKey),
                    tween: RectTween(begin: nativeRect, end: nativeRect),
                    duration: const Duration(milliseconds: 460),
                    curve: Curves.easeOutCubic,
                    builder: (context, worldRect, _) {
                      final currentRect = Rect.fromLTWH(
                        worldRect!.left * scale + origin.dx, worldRect.top * scale + origin.dy,
                        worldRect.width * scale, worldRect.height * scale);
                      return Positioned.fromRect(
                      rect: currentRect,
                      // 遮罩固定在主干上，不能随着枝牌的位置补间滑动。
                      child: plaque(trunkMask?.shift(rect.topLeft - currentRect.topLeft),
                        treeAnchor == null ? null : origin + treeAnchor * scale - currentRect.topLeft),
                    );
                    },
                  );
                }
                return AnimatedPositioned(
                  key: ValueKey(revealKey),
                  left: rect.left,
                  top: rect.top,
                  width: rect.width,
                  height: rect.height,
                  duration: const Duration(milliseconds: 460),
                  curve: Curves.easeOutCubic,
                  child: plaque(trunkMask),
                );
              }

              final chapterStep = constraints.maxHeight * 0.22;
              final cameraMode = staticMode && widget.enableIllustratedCamera;
              IllustratedTreeCameraLayout cameraLayout = cameraMode
                  ? OrganicTreeCameraLayout(Size(constraints.maxWidth, constraints.maxHeight), outline.length, 0, focusedChapter: 0)
                  : IllustratedTreeCameraLayout(Size(constraints.maxWidth, constraints.maxHeight), outline.length, 0);
              final sceneHeight = cameraMode ? cameraLayout.sceneHeight : constraints.maxHeight;
              var cameraRow = 0;
              final windowLabels =
                  <
                    ({
                      PlacedLabel label,
                      Rect rect,
                      IllustratedBranchSide side,
                      bool selected,
                      int? branchIndex,
                    })
                  >[];
              if (outline.isNotEmpty) {
                final focusedChapterId =
                    _outlineController.focusedChapterId ??
                    outline.last.chapter.id;
                var focusedIndex = outline.indexWhere(
                  (item) => item.chapter.id == focusedChapterId,
                );
                if (focusedIndex < 0) focusedIndex = outline.length - 1;
                final firstChapter = cameraMode && focusedIndex >= 10 ? focusedIndex : (focusedIndex - 1).clamp(
                  0,
                  (outline.length - 2).clamp(0, outline.length),
                );
                cameraRow = cameraMode ? firstChapter : 0;
                cameraLayout = cameraMode
                    ? OrganicTreeCameraLayout(Size(constraints.maxWidth, constraints.maxHeight), outline.length, firstChapter, focusedChapter: focusedIndex)
                    : IllustratedTreeCameraLayout(Size(constraints.maxWidth, constraints.maxHeight), outline.length, firstChapter);
                final chapters = outline
                    .skip(firstChapter)
                    .take(cameraMode ? (cameraLayout as OrganicTreeCameraLayout).visibleChapterCount : 2)
                    .toList(growable: false);
                final nodeCount = _illustratedNodeCount(outline);
                final age = illustratedTreeLayoutAgeForNodeCount(nodeCount);
                final branchWidth = math
                    .min(
                      constraints.maxWidth * 0.72,
                      constraints.maxHeight * 0.42,
                    )
                    .clamp(180.0, 320.0);
                final branchHeight = branchWidth / 1.5;
                final chapterTop =
                    constraints.maxHeight * (0.17 + (1 - age) * 0.34);
                for (var index = 0; index < chapters.length; index += 1) {
                  final chapter = chapters[index];
                  windowLabels.add((
                    label: PlacedLabel(
                      text: chapter.chapter.title,
                      chapterId: chapter.chapter.id,
                    ),
                      rect: cameraMode ? cameraLayout.branchRect(right: false, index: index) : nodeCount == 1 ? saplingPlaqueRect(Size(constraints.maxWidth, constraints.maxHeight)) : Rect.fromLTWH(
                      -branchWidth * 0.06,
                      chapterTop + (index + cameraRow) * chapterStep,
                      branchWidth,
                      branchHeight,
                    ),
                    side: IllustratedBranchSide.left,
                    branchIndex: cameraMode ? index : null,
                    selected: chapter.chapter.id == focusedChapterId,
                  ));
                }

                final focusedChapter = outline[focusedIndex];
                final focusedSectionId = _outlineController.focusedSectionId(
                  focusedChapter.chapter.id,
                );
                var focusedSectionIndex = focusedChapter.sections.indexWhere(
                  (section) => section.id == focusedSectionId,
                );
                if (focusedSectionIndex < 0) {
                  focusedSectionIndex = focusedChapter.sections.length - 1;
                }
                final firstSection = (focusedSectionIndex - 1).clamp(
                  0,
                  (focusedChapter.sections.length - 2).clamp(
                    0,
                    focusedChapter.sections.length,
                  ),
                );
                final sections = focusedChapter.sections
                    .skip(firstSection)
                    .take(2)
                    .toList(growable: false);
                final selectedSectionId =
                    focusedSectionId ??
                    (focusedChapter.sections.isEmpty
                        ? null
                        : focusedChapter.sections.last.id);
                final sectionTop =
                    constraints.maxHeight * (0.29 + (1 - age) * 0.22);
                final sectionStep = constraints.maxHeight * 0.22;
                for (var index = 0; index < sections.length; index += 1) {
                  final section = sections[index];
                  windowLabels.add((
                    label: PlacedLabel(
                      text: section.title,
                      sectionId: section.id,
                    ),
                    rect: cameraMode ? cameraLayout.branchRect(right: true, index: index) : Rect.fromLTWH(
                      constraints.maxWidth - branchWidth * 0.94,
                      sectionTop + cameraRow * chapterStep + index * sectionStep,
                      branchWidth,
                      branchHeight,
                    ),
                    side: IllustratedBranchSide.right,
                    branchIndex: cameraMode ? index : null,
                    selected: section.id == selectedSectionId,
                  ));
                }
              }

              Widget organicLabel(PlacedLabel label, Rect rect,
                  IllustratedBranchSide side, bool selected, int index,
                  OrganicTreeFrame frame, ui.Image bark) {
                final layout = cameraLayout as OrganicTreeCameraLayout;
                final attachment = layout.attachment(right: side == IllustratedBranchSide.right, index: index, frame: frame)!;
                final placed = side == IllustratedBranchSide.right
                    ? layout.sectionRectOutsideTrunk(rect, index, frame)
                    : rect;
                return staticLabel(label, placed, side: side, selected: selected,
                  treeProjection: layout.projection,
                  treeScale: layout.projection.scale,
                  barkAge: frame.age,
                  bark: bark,
                  treeAnchor: attachment.point,
                  trunkMask: attachment.wood
                    .transform(Matrix4.diagonal3Values(layout.projection.scale,
                      layout.projection.scale, 1).storage)
                    .shift(layout.projection.origin - placed.topLeft),
                  maxSupportRadius: math.min(placed.height * organicBranchRootRatio *
                    (.55 + frame.age * .45),
                    attachment.radius * layout.projection.scale * .75));
              }

              bool awaitsProjection(PlacedLabel label) {
                final key = label.chapterId != null
                    ? 'chapter:${label.chapterId}'
                    : 'section:${label.sectionId}';
                return _awaitingProjection.contains(key);
              }

              return GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: (details) {
                  _realtimeGestures.begin(
                    x: details.localPosition.dx,
                    width: constraints.maxWidth,
                  );
                },
                onVerticalDragUpdate: (details) {
                  _realtimeGestures.update(
                    deltaY: details.delta.dy,
                    x: details.localPosition.dx,
                    width: constraints.maxWidth,
                  );
                  if (_realtimeGestures.owner == TreeGestureOwner.chapter) {
                    _treeSceneController.pan(-details.delta.dy * 0.014);
                  }
                },
                onVerticalDragEnd: (_) {
                  final owner = _realtimeGestures.owner;
                  final direction = _realtimeGestures.end();
                  if (owner == TreeGestureOwner.chapter) {
                    moveChapter(direction);
                  } else if (owner == TreeGestureOwner.section) {
                    moveSection(direction);
                  }
                },
                onVerticalDragCancel: _realtimeGestures.cancel,
                child: Stack(
                  key: _realtimeTreeKey,
                  children: [
                    if (enable3D && !_treeSceneController.useStaticFallback)
                      Positioned.fill(
                        child:
                            widget.treeSceneBuilder?.call(
                              _treeSceneController,
                            ) ??
                            TreeScene(controller: _treeSceneController),
                      ),
                    if (!enable3D ||
                        !_treeSceneController.isReady ||
                        _treeSceneController.useStaticFallback)
                      Positioned.fill(
                        child: IllustratedTreeViewport(
                          constrainToFrame: !cameraMode,
                          sceneHeight: sceneHeight,
                          sceneTopInset: cameraMode ? (cameraLayout as OrganicTreeCameraLayout).sceneTopInset : 0,
                          sceneWidth: cameraMode ? cameraLayout.sceneWidth : null,
                          chapterScale: cameraMode ? cameraLayout.chapterScale : 1,
                          focusX: cameraMode ? cameraLayout.focusX : null,
                          overview: cameraMode && _treeOverview,
                          focusY: cameraMode ? cameraLayout.focusY : constraints.maxHeight * 0.5,
                          child: cameraMode ? OrganicTree(
                            chapterCount: outline.length,
                            age: (_illustratedNodeCount(outline) / 10).clamp(0.0, 1.0),
                            foregroundBuilder: (context, frame, bark) => Stack(
                              fit: StackFit.expand,
                              children: [
                                _creationZones(outline),
                                for (final item in windowLabels)
                                  if ((cameraLayout as OrganicTreeCameraLayout).attachment(
                                      right: item.side == IllustratedBranchSide.right, index: item.branchIndex!, frame: frame) != null)
                                    organicLabel(item.label, item.rect, item.side,
                                      item.selected, item.branchIndex!, frame, bark),
                              ],
                            ),
                          ) : Stack(
                            fit: StackFit.expand,
                            children: [
                              TreeStandin(
                                showGrowthLight: false,
                                stage: illustratedTreeStageForNodeCount(
                                  _illustratedNodeCount(outline),
                                ),
                                growthRevision: _illustratedNodeCount(outline),
                                completeCrown: cameraMode && outline.length > 2,
                              ),
                              if (staticMode) _creationZones(outline),
                              if (staticMode)
                                for (final item in windowLabels)
                                  staticLabel(item.label, item.rect,
                                    side: item.side, selected: item.selected),
                              if (staticMode)
                                IllustratedTreeTrunk(
                                  branchNecks: cameraMode ? [
                                    for (final item in windowLabels)
                                      Rect.fromCenter(
                                        center: Offset(item.rect.left + item.rect.width *
                                            (item.side == IllustratedBranchSide.left ? .88 : .12),
                                          item.rect.top + item.rect.height * .7),
                                        width: item.rect.width * .2,
                                        height: item.rect.height * .22,
                                      ),
                                  ] : null,
                                  stage: illustratedTreeStageForNodeCount(
                                    _illustratedNodeCount(outline),
                                  ),
                                  completeCrown: cameraMode && outline.length > 2,
                                ),
                              IllustratedTreeGrowthLight(
                                growthRevision: _illustratedNodeCount(outline),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (!staticMode) Positioned.fill(child: _creationZones(outline)),
                    for (final projection in _treeSceneController.visibleLabels)
                      if (!staticMode) labelHotspot(projection),
                    for (final item in windowLabels)
                      if (!staticMode && awaitsProjection(item.label))
                        staticLabel(
                          item.label,
                          item.rect,
                          side: item.side,
                          selected: item.selected,
                        ),
                    Positioned(
                      left: 8,
                      top: constraints.maxHeight * 0.16,
                      child: _SproutAction(
                        semanticKey: const Key('新增章节入口'),
                        semanticLabel: '新增章节',
                        pending: _creatingChapter,
                        progressKey: const Key('新增章节进度'),
                        onPressed: _creatingChapter
                            ? null
                            : () => _createChapter(outline),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: constraints.maxHeight * 0.16,
                      child: _SproutAction(
                        semanticKey: const Key('新增小节入口'),
                        semanticLabel: '新增小节',
                        semanticHint: outline.isEmpty ? '请先创建章节' : null,
                        pending: _creatingSection,
                        progressKey: const Key('新增小节进度'),
                        onPressed: outline.isEmpty || _creatingSection
                            ? null
                            : () => _createSection(outline),
                      ),
                    ),
                    if (cameraMode)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 24,
                        child: Center(
                          child: TextButton.icon(
                            key: const Key('魔树全景切换'),
                            onPressed: () => setState(() => _treeOverview = !_treeOverview),
                            icon: Icon(_treeOverview ? CupertinoIcons.zoom_in : CupertinoIcons.zoom_out, color: _ink),
                            label: Text(_treeOverview ? '返回章节' : '全景', style: const TextStyle(color: _ink)),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  // 章、节和镜头切换共用一条浅色纸带，冠层的深色树干不会遮没按钮。
  Widget _readingActions(List<OutlineChapter> outline, {bool vertical = false}) {
    Widget action(String key, String label, VoidCallback? onPressed) =>
        Expanded(
          child: TextButton(
            key: Key(key),
            onPressed: onPressed,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              foregroundColor: _ink,
              textStyle: const TextStyle(fontFamily: 'LXGWWenKai', fontSize: 16),
            ),
            child: FittedBox(child: Text(label)),
          ),
        );
    final rule = vertical
        ? const Divider(height: 1, indent: 12, endIndent: 12, color: Color(0x665B3917))
        : const VerticalDivider(width: 1, indent: 14, endIndent: 14, color: Color(0x665B3917));
    final width = (MediaQuery.sizeOf(context).width - 170).clamp(144.0, 240.0);
    return Material(
      color: const Color(0xFFF9EDD6),
      elevation: 4,
      shadowColor: const Color(0x66402009),
      shape: const StadiumBorder(side: BorderSide(color: Color(0x998D693B))),
      child: SizedBox(
        width: vertical ? 52 : width,
        height: vertical ? 154 : 48,
        child: Flex(direction: vertical ? Axis.vertical : Axis.horizontal, children: [
          action('新增章节入口', '＋章', _creatingChapter ? null : () => _createChapter(outline)),
          rule,
          action('魔树全景切换', _treeOverview ? '近景' : '全景',
              outline.isEmpty ? null : () => setState(() => _treeOverview = !_treeOverview)),
          rule,
          action('新增小节入口', '＋节',
              outline.isEmpty || _creatingSection ? null : () => _createSection(outline)),
        ]),
      ),
    );
  }

  /// 空白新增手势位于枝牌下层，不能覆盖章牌或延迟新芽按钮的轻点。
  Widget _creationZones(List<OutlineChapter> outline) => Row(children: [
    Expanded(child: GestureDetector(
      key: const Key('左空白区'),
      behavior: HitTestBehavior.translucent,
      onDoubleTap: () => _createChapter(outline),
      child: const SizedBox.expand(),
    )),
    Expanded(child: GestureDetector(
      key: const Key('右空白区'),
      behavior: HitTestBehavior.translucent,
      onDoubleTap: () => _createSection(outline),
      child: const SizedBox.expand(),
    )),
  ]);

  TextStyle _dlgStyle({double size = 17, FontWeight? weight, Color? color}) =>
      TextStyle(
        fontFamily: 'LXGWWenKai',
        fontSize: size,
        fontWeight: weight,
        color: color,
      );

  /// 重命名弹窗（章/节共用，iOS 质感）
  Future<void> _rename(PlacedLabel label) async {
    final repo = ref.read(novelRepositoryProvider);
    await showCupertinoDialog<void>(
      context: context,
      builder: (context) => TitleSaveDialog(
        initial: label.text,
        write: (title) => label.chapterId != null
            ? repo.renameChapter(label.chapterId!, title, expectedTitle: label.text)
            : repo.renameSection(label.sectionId!, title, expectedTitle: label.text),
        builder: (controller, submit, error) => CupertinoAlertDialog(
          title: Text(
            label.chapterId != null ? '重命名这一章' : '重命名这一节',
            style: _dlgStyle(weight: FontWeight.w600),
          ),
          content: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CupertinoTextField(
                  key: const Key('重命名输入框'),
                  controller: controller,
                  autofocus: true,
                  readOnly: submit == null,
                  style: _dlgStyle(size: 15, color: _ink),
                  onSubmitted: (_) => submit?.call(),
                ),
                if (error != null) Text(error, style: _dlgStyle(size: 14)),
              ],
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: submit == null ? null : () => Navigator.of(context).maybePop(),
              child: Text('取消', style: _dlgStyle()),
            ),
            CupertinoDialogAction(
              key: const Key('重命名确认按钮'),
              isDefaultAction: true,
              onPressed: submit,
              child: Text('保存', style: _dlgStyle(weight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }

  /// 删除（带确认；删章级联删节、灵感放回魔毯）
  Future<void> _delete(PlacedLabel label) async {
    final isChapter = label.chapterId != null;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(
          '剪掉「${label.text}」？',
          style: _dlgStyle(weight: FontWeight.w600),
        ),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            isChapter
                ? '这一章和它的所有小节都会被剪掉；挂在上面的灵感会放回灵感卷轴。'
                : '这一节会被剪掉；挂在上面的灵感会放回灵感卷轴。',
            style: _dlgStyle(size: 13),
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('取消', style: _dlgStyle()),
          ),
          CupertinoDialogAction(
            key: const Key('删除确认按钮'),
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              '剪掉',
              style: _dlgStyle(color: CupertinoColors.destructiveRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    HapticFeedback.mediumImpact();
    final repo = ref.read(novelRepositoryProvider);
    if (isChapter) {
      await repo.deleteChapter(label.chapterId!);
    } else {
      await repo.deleteSection(label.sectionId!);
    }
  }

  /// 长按枝端标签：iOS 动作面板（重命名 / 剪掉）
  Future<void> _showBranchMenu(PlacedLabel label) async {
    final action = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(label.text, style: _dlgStyle(size: 14)),
        actions: [
          if (label.chapterId != null)
            CupertinoActionSheetAction(
              key: const Key('菜单本章灵感'),
              onPressed: () => Navigator.of(context).pop('cards'),
              child: Text('本章灵感', style: _dlgStyle()),
            ),
          CupertinoActionSheetAction(
            key: const Key('菜单重命名'),
            onPressed: () => Navigator.of(context).pop('rename'),
            child: Text(
              label.chapterId != null ? '重命名这一章' : '重命名这一节',
              style: _dlgStyle(),
            ),
          ),
          CupertinoActionSheetAction(
            key: const Key('菜单删除'),
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop('delete'),
            child: Text(
              '剪掉这根枝丫',
              style: _dlgStyle(color: CupertinoColors.destructiveRed),
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('取消', style: _dlgStyle(weight: FontWeight.w600)),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'rename') await _rename(label);
    if (action == 'delete') await _delete(label);
    if (action == 'cards') await _chapterCards(label.chapterId!);
  }

  Future<void> _chapterCards(int chapterId) async {
    final provider = chapterInspirationsProvider(widget.novelId);
    final card = await showModalBottomSheet<Inspiration>(
      context: context,
      backgroundColor: _parchment,
      useSafeArea: true,
      builder: (_) => Consumer(
        builder: (context, ref, _) => ref.watch(provider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(child: TextButton(
            onPressed: () => ref.invalidate(provider),
            child: const Text('灵感读取失败，点此重试'),
          )),
          data: (groups) {
            final cards = groups[chapterId] ?? const <Inspiration>[];
            return SafeArea(child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('本章灵感', style: _dlgStyle(weight: FontWeight.bold)),
                ),
                if (cards.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('长按卷轴中的灵感，拖到章牌上即可收进这一章。'),
                  ),
                Flexible(child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: cards.length,
                  itemBuilder: (context, i) => ListTile(
                    title: Text(cards[i].content, maxLines: 3, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(CupertinoIcons.chevron_right, size: 18),
                    onTap: () => Navigator.pop(context, cards[i]),
                  ),
                )),
              ],
            ));
          },
        ),
      ),
    );
    if (mounted && card != null) {
      await Navigator.of(context).push(cardEditorRoute(context, card));
    }
  }

  /// 单击节标签 → 直接进小节页（用户定稿：单击即进）
  void _openSection(PlacedLabel label) {
    if (label.sectionId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SectionPage(sectionId: label.sectionId!, initialTitle: label.text),
      ),
    );
  }

  /// 双击：章 → 重命名（节的进入改为单击，见 _openSection）
  Future<void> _onDoubleTap(PlacedLabel label) async {
    if (label.sectionId != null) {
      _openSection(label);
    } else {
      await _rename(label);
    }
  }

  /// 极简自绘头部（替代 Material AppBar）。
  /// 标题用 Stack 相对**整屏**居中（Row+Expanded 会因左箭头/右留白
  /// 不对称而偏移，用户反馈"名字要左右居中"）；两侧对称避让魔毯球。
  Widget _header(BuildContext context) => SizedBox(
    height: 52,
    child: Stack(
      children: [
        Positioned.fill(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 104),
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                  color: Color(0xEFF9EDD6),
                  shape: StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Text(
                    widget.title,
                    key: const Key('大纲页书名'),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'LXGWWenKai',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _ink,
                      shadows: [
                        Shadow(color: _parchment, offset: Offset(-1, -1), blurRadius: 1),
                        Shadow(color: _parchment, offset: Offset(1, -1), blurRadius: 1),
                        Shadow(color: _parchment, offset: Offset(-1, 1), blurRadius: 1),
                        Shadow(color: _parchment, offset: Offset(1, 1), blurRadius: 1),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => Navigator.of(context).maybePop(),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Icon(CupertinoIcons.back, color: _ink, size: 26),
            ),
          ),
        ),
      ],
    ),
  );

  /// 生长中枝的当前比例（未在生长的枝恒为 1）
  @override
  Widget build(BuildContext context) {
    final outlineState = ref.watch(outlineProvider(widget.novelId));
    final outline = outlineState.value ?? const <OutlineChapter>[];
    final requested3D = ref.watch(advanced3DProvider);
    final enable3D =
        requested3D &&
        (_enableExperimentalTree3D || widget.treeSceneBuilder != null);
    final useArt = widget.enableFidelity && widget.enableIllustratedCamera && !enable3D;
    ref.listen(outlineProvider(widget.novelId), (_, _) => _realtimeGestures.cancel());
    _treeSceneController.setTransportEnabled(
      enable3D && !_treeSceneController.useStaticFallback,
    );

    final wantTuck = outline.length > 2;
    if (_lastTuck != wantTuck) {
      _lastTuck = wantTuck;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => carpetTucked.value = wantTuck,
      );
    }

    final sectionInspirations =
        ref.watch(sectionInspirationsProvider(widget.novelId)).value ??
        const <int, List<Inspiration>>{};
    final chapterInspirations =
        ref.watch(chapterInspirationsProvider(widget.novelId)).value ??
        const <int, List<Inspiration>>{};

    if (outlineState.hasValue) {
      _outlineController.onOutlineChanged(
        outline,
        chapterInspirationCounts: {
          for (final entry in chapterInspirations.entries)
            entry.key: entry.value.length,
        },
        sectionInspirationCounts: {
          for (final entry in sectionInspirations.entries)
            entry.key: entry.value.length,
        },
        animateMutations: enable3D && !_treeSceneController.useStaticFallback,
      );
      _syncIllustratedNodeGrowth(
        outline,
        enabled: !useArt && (!enable3D || _treeSceneController.useStaticFallback),
      );
    }

    return Scaffold(
      backgroundColor: _parchment,
      body: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: SizedBox(
            width: useArt ? constraints.maxWidth : math.min(constraints.maxWidth, constraints.maxHeight * 0.6),
            height: constraints.maxHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (outlineState.hasError)
                  Center(child: TextButton(
                    onPressed: () => ref.invalidate(outlineProvider(widget.novelId)),
                    child: const Text('大纲读取失败，点此重试'),
                  ))
                else if (useArt)
                  FutureBuilder<FidelityResources>(
                    future: _loading,
                    builder: (_, snapshot) {
                      if (snapshot.hasError) {
                        return _realtimeTreeBody(outline, enable3D: false);
                      }
                      if (!snapshot.hasData || !outlineState.hasValue) {
                        return const Center(child: CircularProgressIndicator(color: _ink));
                      }
                      return _realtimeTreeBody(outline, enable3D: false, art: snapshot.data);
                    },
                  )
                else
                  _realtimeTreeBody(outline, enable3D: enable3D),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: SafeArea(bottom: false, child: _header(context)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SproutAction extends StatelessWidget {
  const _SproutAction({
    required this.semanticKey,
    required this.semanticLabel,
    required this.pending,
    required this.progressKey,
    required this.onPressed,
    this.semanticHint,
  });

  final Key semanticKey;
  final String semanticLabel;
  final String? semanticHint;
  final bool pending;
  final Key progressKey;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !pending;
    return Semantics(
      key: semanticKey,
      button: true,
      enabled: enabled,
      label: semanticLabel,
      hint: semanticHint,
      value: pending ? '创建中' : null,
      child: ExcludeSemantics(
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          pressedOpacity: 0.55,
          onPressed: enabled ? onPressed : null,
          child: AnimatedOpacity(
            opacity: enabled || pending ? 1 : 0.38,
            duration: const Duration(milliseconds: 140),
            child: SizedBox(
              width: 46,
              height: 46,
              child: pending
                  ? Padding(
                      padding: const EdgeInsets.all(11),
                      child: CircularProgressIndicator(
                        key: progressKey,
                        strokeWidth: 2,
                        color: _ink,
                      ),
                    )
                  : const Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Align(
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.eco_outlined,
                            size: 27,
                            color: _ink,
                          ),
                        ),
                        Positioned(
                          right: 5,
                          top: 3,
                          child: Text(
                            '+',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFC18B2E),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
