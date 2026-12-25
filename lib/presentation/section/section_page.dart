import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../core/carpet_constants.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../outline/magic_carpet.dart' show magicCarpetKey;
import '../shared/soft_toast.dart';
import '../shared/paper_horizon.dart';
import 'card_deck_sheet.dart';
import 'card_editor_page.dart';
import 'inspiration_card.dart';

/// 某小节的卡堆流（按 card_order 升序，最新拖入置顶）
final sectionCardsProvider = StreamProvider.family<List<Inspiration>, int>(
  (ref, sectionId) =>
      ref.watch(inspirationRepositoryProvider).watchSectionCards(sectionId),
);

/// 主区展示首卡，卡片包保留全部灵感的排序和编辑入口。
class SectionPage extends ConsumerStatefulWidget {
  const SectionPage({
    super.key,
    required this.sectionId,
    required this.initialTitle,
  });

  final int sectionId;
  final String initialTitle;

  @override
  ConsumerState<SectionPage> createState() => _SectionPageState();
}

class _SectionPageState extends DraftEditorState<SectionPage> {
  bool _writingTitle = false;
  final _deckSnapshot = kIsWeb ? SnapshotController() : null;

  @override
  void dispose() {
    _deckSnapshot?.dispose();
    super.dispose();
  }

  @override
  String get initialText => widget.initialTitle;

  @override
  String get draft => controller.text.trim();

  @override
  Future<void> writeDraft(String text) async {
    setState(() => _writingTitle = true);
    try {
      await ref
          .read(novelRepositoryProvider)
          .renameSection(widget.sectionId, text, expectedTitle: savedText);
    } finally {
      if (mounted) setState(() => _writingTitle = false);
    }
  }

  void _discardTitleAndLeave() {
    if (_writingTitle || ModalRoute.of(context)?.isCurrent != true) return;
    // 避免返回动画中的失焦回调再次提交已放弃的输入。
    controller.text = savedText;
    Navigator.of(context).pop();
  }

  /// 标题左侧可返回，右上为卷轴保留触控区域。
  Widget _header(BuildContext context) => SizedBox(
    height: 52,
    child: Row(
      children: [
        IconButton(
          tooltip: '返回',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(CupertinoIcons.back, color: kPine, size: 22),
        ),
        Expanded(
          child: TextField(
            key: const Key('小节标题输入框'),
            autofillHints: null,
            controller: controller,
            focusNode: editorFocus,
            onChanged: scheduleSave,
            cursorColor: kPine,
            style: const TextStyle(
              fontFamily: appFontFamily,
              fontFamilyFallback: brandFallback,
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: kInk,
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              isCollapsed: true,
            ),
            onSubmitted: (_) => saveDraft(),
            onTapOutside: (_) {
              FocusScope.of(context).unfocus();
            },
          ),
        ),
        const SizedBox(width: kCollapsedScrollWidth + 16),
      ],
    ),
  );

  /// 把一条魔毯灵感挂进本节：排在卡堆最前（成为当前展示卡），并收起魔毯
  Future<void> _acceptFromCarpet(Inspiration inspiration) async {
    try {
      await ref
          .read(inspirationRepositoryProvider)
          .assignToSection(inspiration.id, widget.sectionId);
      magicCarpetKey.currentState?.collapse();
    } catch (_) {
      if (mounted) showSoftToast(context, '挂靠失败，请核对卡片归属后重试');
    }
  }

  Future<void> _returnToCarpet(Inspiration inspiration) async {
    HapticFeedback.mediumImpact();
    try {
      await ref
          .read(inspirationRepositoryProvider)
          .removeFromSection(inspiration.id, from: inspiration);
    } catch (_) {
      if (mounted) showSoftToast(context, '放回失败，请核对卡片归属后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    // 整个小节页 = 一个落点：从右上角魔毯拖一条灵感下来松手 → 挂进本节
    // （用户定稿：图1 灵感拖不进具体小节。原先落点只在大纲树上。）
    return guardDraft(
      Scaffold(
        backgroundColor: kSectionParchment,
        body: DragTarget<Inspiration>(
          onWillAcceptWithDetails: (d) => d.data.sectionId != widget.sectionId,
          onAcceptWithDetails: (d) => _acceptFromCarpet(d.data),
          builder: (context, candidates, _) => Stack(
            children: [
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                const Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: PaperHorizon(),
                ),
              _body(context),
              // 拖拽悬停时：金色提示层，明示"松手放入本节"
              if (candidates.isNotEmpty)
                const Positioned.fill(child: _DropHint()),
            ],
          ),
        ),
      ),
    );
  }

  void _startDraft() {
    Navigator.of(context).push(newSectionDraftRoute(context, widget.sectionId));
  }

  Widget _body(BuildContext context) {
    return Column(
      children: [
        SafeArea(bottom: false, child: _header(context)),
        if (saveFailed)
          TextFieldTapRegion(
            child: Wrap(
              alignment: WrapAlignment.center,
              children: [
                saveWarning,
                TextButton(
                  onPressed: _writingTitle ? null : _discardTitleAndLeave,
                  child: const Text('放弃未保存的标题并返回'),
                ),
              ],
            ),
          ),
        Expanded(
          child: Consumer(
            builder: (context, ref, _) {
              final cards =
                  ref.watch(sectionCardsProvider(widget.sectionId)).value ??
                  const [];
              if (cards.isEmpty) return _EmptyDeck(onWrite: _startDraft);

              // 主区只显示卡包第一张（当前展示卡）；其余卡藏在卡片包里，
              // 不在主区露卡边（用户定稿：主区只要一个框）
              final current = cards.first;
              final deck = Column(
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 22, 24, 34),
                        child: Column(
                          children: [
                            LongPressDraggable<Inspiration>(
                              data: current,
                              dragAnchorStrategy: pointerDragAnchorStrategy,
                              onDragStarted: () => _returnToCarpet(current),
                              feedback: InspirationDragFeedback(
                                content: current.content,
                              ),
                              childWhenDragging: Opacity(
                                opacity: 0.28,
                                child: InspirationCard(
                                  content: current.content,
                                ),
                              ),
                              child: InspirationCard(
                                key: Key('主区卡_${current.id}'),
                                content: current.content,
                                onTap: () => Navigator.of(
                                  context,
                                ).push(cardEditorRoute(context, current)),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => Navigator.of(
                                context,
                              ).push(cardEditorRoute(context, current)),
                              icon: const Icon(CupertinoIcons.pencil, size: 16),
                              label: const Text('继续写作'),
                              style: TextButton.styleFrom(
                                foregroundColor: kPine,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (MediaQuery.viewInsetsOf(context).bottom == 0)
                    SafeArea(
                      top: false,
                      minimum: const EdgeInsets.only(bottom: 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _WriteButton(label: '新写一页', onTap: _startDraft),
                          _DeckButton(
                            count: cards.length,
                            onTap: () =>
                                showCardDeckSheet(context, widget.sectionId),
                          ),
                        ],
                      ),
                    ),
                ],
              );
              final snapshot = _deckSnapshot;
              if (snapshot == null) return RepaintBoundary(child: deck);
              final route = ModalRoute.of(context)?.animation;
              if (route == null) return deck;
              // 网页转场逐帧模糊卡片阴影会反复分配纹理。停稳即释放快照，恢复实时卡片。
              return AnimatedBuilder(
                animation: route,
                child: deck,
                builder: (context, child) {
                  snapshot.allowSnapshotting = route.isAnimating;
                  return SnapshotWidget(
                    controller: snapshot,
                    autoresize: true,
                    child: child!,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// 拖拽悬停提示层：金色虚框 + 中央胶囊提示"松手放入本节"
class _DropHint extends StatelessWidget {
  const _DropHint();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0x1FC9A050),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xCCC9A050), width: 2),
        ),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: kCardCream,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFC9A050)),
              boxShadow: const [
                BoxShadow(color: Color(0x33000000), blurRadius: 14),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(CupertinoIcons.tray_arrow_down, size: 20, color: kInk),
                SizedBox(width: 8),
                Text(
                  '松手，放入本节',
                  style: TextStyle(
                    fontFamily: appFontFamily,
                    fontFamilyFallback: brandFallback,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: kInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyDeck extends StatelessWidget {
  const _EmptyDeck({required this.onWrite});

  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 40, child: Divider(color: kCardEdge)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Icon(CupertinoIcons.book, size: 32, color: kPine),
                ),
                SizedBox(width: 40, child: Divider(color: kCardEdge)),
              ],
            ),
            const SizedBox(height: 20),
            const Text(
              '还没有灵感卡',
              style: TextStyle(
                color: kInk,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '可以直接落笔，也可以从卷轴拖入灵感',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.7,
                color: Color(0xFF766756),
              ),
            ),
            const SizedBox(height: 26),
            _WriteButton(label: '开始写作', onTap: onWrite),
          ],
        ),
      ),
    );
  }
}

class _WriteButton extends StatelessWidget {
  const _WriteButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: kPine,
      foregroundColor: kCardCream,
      minimumSize: const Size(144, 46),
      textStyle: const TextStyle(
        fontSize: 16,
        fontFamily: appFontFamily,
        fontWeight: FontWeight.w600,
      ),
    ),
    onPressed: onTap,
    icon: const Icon(CupertinoIcons.square_pencil, size: 18),
    label: Text(label),
  );
}

class _DeckButton extends StatelessWidget {
  const _DeckButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      key: const Key('卡片包按钮'),
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: kPine,
        minimumSize: const Size(120, 48),
      ),
      icon: const Icon(CupertinoIcons.rectangle_stack, size: 17),
      label: Text(
        '卡片包 $count',
        style: const TextStyle(fontFamily: appFontFamily, fontSize: 14),
      ),
    );
  }
}
