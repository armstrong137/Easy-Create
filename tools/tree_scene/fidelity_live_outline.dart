import 'fidelity_twigs.dart';
import 'fidelity_book_growth.dart';
import 'package:novel_app/data/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:novel_app/presentation/outline/tree_scene/tree_scene_gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_app/presentation/outline/outline_page.dart'
    show outlineProvider;
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/section/section_page.dart';
import 'fidelity_outline_reading.dart';

/// 独立验证正式大纲订阅与页面导航，资源仍由试件持有。
class FidelityLiveOutline extends ConsumerStatefulWidget {
  const FidelityLiveOutline({
    super.key,
    required this.novelId,
    required this.asset,
    this.twigs,
    this.growth,
    required this.onRenameChapter,
  });
  final int novelId;
  final IllustratedArtAsset asset;
  final FidelityTwigs? twigs;
  final BookGrowth? growth;
  final ValueChanged<int> onRenameChapter;
  @override
  ConsumerState<FidelityLiveOutline> createState() => _LiveState();
}

class _LiveState extends ConsumerState<FidelityLiveOutline> {
  final gestures = TreeSceneGestures();
  int? chapter;
  bool overview = false;
  bool creating = false;
  bool reading = false;
  final sections = <int, int>{};
  @override
  void didUpdateWidget(FidelityLiveOutline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.novelId != widget.novelId) {
      gestures.cancel();
      reading = false;
      chapter = null;
      overview = false;
      sections.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = outlineProvider(widget.novelId);
    // 数据变更后，旧拖动的起点已不再对应当前窗口。
    ref.listen(provider, (_, _) => gestures.cancel());
    return ref
        .watch(provider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Text('大纲加载失败 $error'),
          data: (outline) {
            final current =
                outline
                    .where((item) => item.chapter.id == chapter)
                    .firstOrNull ??
                outline.lastOrNull;
            void select(String key, {bool twice = false}) {
              // 订阅可能已发出新快照，而画面尚未重绘。
              if (!identical(ref.read(provider).asData?.value, outline)) {
                return;
              }
              final id = int.parse(key.split(':').last);
              if (key.startsWith('chapter:')) {
                if (twice) {
                  widget.onRenameChapter(id);
                } else {
                  setState(() => chapter = id);
                }
                return;
              }
              if (current == null) return;
              final section = current.sections
                  .where((s) => s.id == id)
                  .firstOrNull;
              if (section == null) return;
              setState(() {
                chapter = current.chapter.id;
                sections[current.chapter.id] = id;
              });
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      SectionPage(sectionId: id, initialTitle: section.title),
                ),
              );
            }

            Future<void> create({required bool section}) async {
              if (creating || (section && current == null)) return;
              final novel = widget.novelId;
              final repository = ref.read(novelRepositoryProvider);
              setState(() => creating = true);
              try {
                if (section) {
                  final parent = current!.chapter.id;
                  final added = await repository.createSection(
                    chapterId: parent,
                  );
                  if (!mounted || widget.novelId != novel) return;
                  chapter = parent;
                  sections[parent] = added.id;
                } else {
                  final added = await repository.createChapter(
                    novelId: novel,
                    title: '第${outline.length + 1}章',
                  );
                  if (!mounted || widget.novelId != novel) return;
                  chapter = added.id;
                }
              } finally {
                if (mounted) setState(() => creating = false);
              }
            }

            void move() {
              final owner = gestures.owner;
              final direction = gestures.end();
              if (direction == TreeGestureDirection.none || current == null) {
                return;
              }
              final step = direction == TreeGestureDirection.previous ? -1 : 1;
              if (owner == TreeGestureOwner.chapter) {
                final index = outline.indexOf(current) + step;
                if (index >= 0 && index < outline.length) {
                  setState(() => chapter = outline[index].chapter.id);
                }
              } else if (owner == TreeGestureOwner.section) {
                final items = current.sections;
                final id = current.chapter.id;
                final focus = items.indexWhere((s) => s.id == sections[id]);
                final index = (focus < 0 ? items.length - 1 : focus) + step;
                if (index >= 0 && index < items.length) {
                  setState(() => sections[id] = items[index].id);
                }
              }
            }

            final growth = widget.growth;
            final nodes = outline.fold<int>(
              outline.length,
              (n, c) => n + c.sections.length,
            );
            final targetAge = (nodes / 10).clamp(0.0, 1.0);
            final growing = growth != null && (!reading || nodes == 0);
            // 示例书缩放时根盘经过底部中央，顶部两侧按钮之间留给镜头切换。
            final topToggle = growth == null && widget.asset.usesWideChapters;
            return LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                // 按落指位置锁定左右分区，越过中线不改变归属。
                dragStartBehavior: DragStartBehavior.down,
                onVerticalDragStart: (d) => gestures.begin(
                  x: d.localPosition.dx,
                  width: constraints.maxWidth,
                ),
                onVerticalDragUpdate: (d) => gestures.update(
                  deltaY: d.delta.dy,
                  x: d.localPosition.dx,
                  width: constraints.maxWidth,
                ),
                onVerticalDragEnd: (_) => growing ? gestures.cancel() : move(),
                onVerticalDragCancel: gestures.cancel,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (growing)
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: targetAge),
                        duration: const Duration(milliseconds: 1400),
                        builder: (_, age, _) => Stack(
                          fit: StackFit.expand,
                          children: [
                            Positioned.fill(
                              top: 48,
                              bottom: 76,
                              child: CustomPaint(
                                painter: BookGrowthPainter(growth, age),
                              ),
                            ),
                            Positioned(
                              bottom: 16,
                              left: 0,
                              right: 0,
                              child: Center(
                                child: TextButton(
                                  onPressed: nodes > 0 && age == targetAge
                                      ? () => setState(() => reading = true)
                                      : null,
                                  child: Text(
                                    nodes > 0 && age == targetAge
                                        ? '进入阅读'
                                        : '树龄 ${(age * 100).round()}%',
                                  ),
                                ),
                              ),
                            ),
                            if (nodes > 0 && age == targetAge)
                              Positioned(
                                top: 16,
                                left: 16,
                                child: Text('树龄 ${(age * 100).round()}%'),
                              ),
                          ],
                        ),
                      )
                    else
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: targetAge),
                        duration: const Duration(milliseconds: 1400),
                        builder: (_, age, _) => FidelityOutlineReading(
                          drawCurrentTree: growth == null || age == 1
                              ? null
                              : growth.reading(age),
                          overview: overview,
                          key: ValueKey(widget.novelId),
                          asset: widget.asset,
                          twigs: widget.twigs,
                          outline: outline,
                          chapterId: current?.chapter.id,
                          sectionId: sections[current?.chapter.id],
                          onSelect: select,
                          onOpen: (id) => select(id, twice: true),
                        ),
                      ),
                    if (!growing && growth != null)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: TextButton(
                          onPressed: () => setState(() {
                            reading = false;
                            overview = false;
                          }),
                          child: const Text('返回生长'),
                        ),
                      ),
                    for (final section in [false, true])
                      Positioned(
                        bottom: 16,
                        left: section ? null : 8,
                        right: section ? 8 : null,
                        child: Material(
                          color: Colors.transparent,
                          child: TextButton(
                            onPressed: creating || (section && current == null)
                                ? null
                                : () => create(section: section),
                            child: Text(
                              section ? '新增节' : '新增章',
                              style: const TextStyle(color: Color(0xff50351d)),
                            ),
                          ),
                        ),
                      ),
                    if (!growing)
                      Positioned(
                        top: topToggle ? 0 : null,
                        bottom: topToggle ? null : 16,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: Material(
                            color: Colors.transparent,
                            child: TextButton(
                              key: const Key('魔树全景切换'),
                              onPressed: () =>
                                  setState(() => overview = !overview),
                              child: Text(
                                overview ? '返回章节' : '全景',
                                style: const TextStyle(
                                  color: Color(0xff50351d),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
  }
}
