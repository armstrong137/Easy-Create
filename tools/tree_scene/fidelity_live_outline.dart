import 'package:flutter/material.dart';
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
    required this.onRenameChapter,
  });
  final int novelId;
  final IllustratedArtAsset asset;
  final ValueChanged<int> onRenameChapter;
  @override
  ConsumerState<FidelityLiveOutline> createState() => _LiveState();
}

class _LiveState extends ConsumerState<FidelityLiveOutline> {
  int? chapter;
  final sections = <int, int>{};
  @override
  void didUpdateWidget(FidelityLiveOutline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.novelId != widget.novelId) {
      chapter = null;
      sections.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ref
        .watch(outlineProvider(widget.novelId))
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
              if (!identical(
                ref.read(outlineProvider(widget.novelId)).asData?.value,
                outline,
              )) {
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

            return FidelityOutlineReading(
              key: ValueKey(widget.novelId),
              asset: widget.asset,
              outline: outline,
              chapterId: current?.chapter.id,
              sectionId: sections[current?.chapter.id],
              onSelect: select,
              onOpen: (id) => select(id, twice: true),
            );
          },
        );
  }
}
