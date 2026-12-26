import 'package:drift/drift.dart' as drift;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/inspiration_repository.dart';
import 'cinema.dart';
import 'palette.dart';
import 'reel.dart' show sceneAsset;

/// 同一个事务里核对整组分镜并保存，防止在试映期间覆盖新稿或改变其他组。
Future<bool> saveNightCut(
  AppDatabase db,
  InspirationRepository notes,
  List<Inspiration> snapshot,
  List<int> ids,
) async {
  if (snapshot.isEmpty ||
      snapshot.length != ids.length ||
      !setEquals(snapshot.map((c) => c.id).toSet(), ids.toSet())) {
    return false;
  }
  final owner = snapshot.first;
  if ((owner.chapterId == null) == (owner.sectionId == null)) return false;
  return db.transaction(() async {
    final query = db.select(db.inspirations)
      ..where(
        (row) =>
            row.chapterId.equalsNullable(owner.chapterId) &
            row.sectionId.equalsNullable(owner.sectionId),
      )
      ..orderBy([
        (row) => drift.OrderingTerm.asc(row.cardOrder),
        (row) => drift.OrderingTerm.asc(row.id),
      ]);
    // Drift 生成的值比较涵盖正文、归属、顺序、主键和时间。
    if (!listEquals(snapshot, await query.get())) return false;
    await notes.reorderCards(ids);
    return true;
  });
}

class NightCut extends ConsumerStatefulWidget {
  const NightCut({
    super.key,
    required this.title,
    required this.cards,
    required this.backdrop,
  });

  final String title;
  final List<Inspiration> cards;
  final int backdrop;

  @override
  ConsumerState<NightCut> createState() => _NightCutState();
}

class _NightCutState extends ConsumerState<NightCut> {
  late final _snapshot = List<Inspiration>.unmodifiable(widget.cards);
  late final _draft = [..._snapshot];
  bool _busy = false;
  bool get _dirty => !listEquals(_draft, _snapshot);

  Future<void> _save([int? id]) async {
    if (_busy || !_dirty) return;
    setState(() => _busy = true);
    String error;
    try {
      final saved = await saveNightCut(
        ref.read(appDatabaseProvider),
        ref.read(inspirationRepositoryProvider),
        _snapshot,
        _draft.map((c) => c.id).toList(),
      );
      if (!mounted) return;
      if (saved) {
        Navigator.pop<int>(context, id);
        return;
      }
      error = '原稿有变化，顺序未保存。请返回后重新打开剪辑台。';
    } catch (_) {
      error = '顺序未保存，请稍后重试。';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }

  Future<void> _leave([int? id]) async {
    if (_busy) return;
    if (_dirty) {
      final save = await showCupertinoModalPopup<bool>(
        context: context,
        builder: (ctx) => CupertinoActionSheet(
          title: const Text('保存新的片段顺序？'),
          actions: [
            CupertinoActionSheetAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('不保存'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('继续剪辑'),
          ),
        ),
      );
      if (!mounted || save == null) return;
      if (save) return _save(id);
    }
    Navigator.pop<int>(context, id);
  }

  Future<void> _preview() async {
    final id = await Navigator.of(context).push<int>(
      CupertinoPageRoute(
        builder: (_) => NightCinema(
          title: widget.title,
          cards: _draft,
          headings: {
            for (final (n, card) in _draft.indexed) card.id: '分镜  ${n + 1}',
          },
          backdrop: widget.backdrop,
        ),
      ),
    );
    if (mounted && id != null) await _leave(id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Folio.of(context);
    final dirty = _dirty;
    final motion = !MediaQuery.disableAnimationsOf(context);
    return PopScope<int>(
      canPop: !dirty && !_busy,
      onPopInvokedWithResult: (popped, id) {
        if (!popped) _leave(id);
      },
      child: AbsorbPointer(
        absorbing: _busy,
        child: Scaffold(
          backgroundColor: colors.bg,
          appBar: CupertinoNavigationBar(
            backgroundColor: colors.bg,
            border: null,
            automaticallyImplyLeading: false,
            leading: CupertinoNavigationBarBackButton(
              color: colors.tint,
              onPressed: _leave,
            ),
            middle: Text(
              '剪辑台',
              style: TextStyle(fontWeight: FontWeight.w600, color: colors.ink),
            ),
            trailing: _draft.length < 2
                ? null
                : CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: dirty
                        ? () => setState(() {
                            _draft
                              ..clear()
                              ..addAll(_snapshot);
                          })
                        : null,
                    child: Text(
                      '还原',
                      style: TextStyle(
                        fontSize: 16,
                        color: dirty ? colors.tint : colors.secondary,
                      ),
                    ),
                  ),
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: contentTextStyle(
                                    text: widget.title,
                                    fontSize: 30,
                                    color: colors.ink,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: .35,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_draft.length} 个片段',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colors.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            color: colors.paper,
                            borderRadius: BorderRadius.circular(30),
                            onPressed: _draft.isEmpty ? null : _preview,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.play_fill,
                                  size: 15,
                                  color: colors.tint,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '试映',
                                  style: TextStyle(
                                    color: colors.tint,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ReorderableListView.builder(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        buildDefaultDragHandles: false,
                        itemCount: _draft.length,
                        onReorderStart: (_) => HapticFeedback.selectionClick(),
                        onReorderItem: (from, to) {
                          if (from == to || _busy) return;
                          setState(
                            () => _draft.insert(to, _draft.removeAt(from)),
                          );
                        },
                        proxyDecorator: (child, index, animation) =>
                            AnimatedBuilder(
                              animation: animation,
                              child: child,
                              builder: (_, card) {
                                final lift = motion
                                    ? Curves.easeOut.transform(animation.value)
                                    : 0.0;
                                return Transform.scale(
                                  scale: 1 + .018 * lift,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(18),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: .16 * lift,
                                          ),
                                          blurRadius: 24,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: card,
                                  ),
                                );
                              },
                            ),
                        itemBuilder: (_, i) => _frame(i, colors),
                      ),
                    ),
                    AnimatedSize(
                      duration: motion
                          ? const Duration(milliseconds: 240)
                          : Duration.zero,
                      curve: Curves.easeOutCubic,
                      child: !dirty
                          ? const SizedBox.shrink()
                          : Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 12,
                              ),
                              child: SizedBox(
                                width: double.infinity,
                                child: CupertinoButton(
                                  onPressed: _save,
                                  color: colors.tint,
                                  borderRadius: BorderRadius.circular(28),
                                  child: _busy
                                      ? const CupertinoActivityIndicator()
                                      : Text(
                                          '保存顺序',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: colors.dark
                                                ? Colors.black
                                                : Colors.white,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _frame(int index, Folio colors) {
    final card = _draft[index];
    final quote = card.content.characters.take(100).toString().trim();
    return Padding(
      key: ValueKey(card.id),
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.paper,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Expanded(
              child: CupertinoButton(
                padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
                onPressed: () => _leave(card.id),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Image.asset(
                        sceneAsset(widget.backdrop + index),
                        width: 60,
                        height: 78,
                        fit: BoxFit.cover,
                        alignment: const Alignment(0, -.25),
                        cacheWidth: 180,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => SizedBox(
                          width: 60,
                          height: 78,
                          child: ColoredBox(color: colors.wash),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '片段 ${index + 1}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: colors.secondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            quote.isEmpty ? '空白片段' : quote,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: contentTextStyle(
                              text: quote,
                              fontSize: 17,
                              color: colors.ink,
                              height: 1.42,
                              letterSpacing: .2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_draft.length > 1)
              ReorderableDragStartListener(
                index: index,
                child: SizedBox(
                  width: 48,
                  height: 86,
                  child: Icon(
                    CupertinoIcons.line_horizontal_3,
                    semanticLabel: '拖动片段 ${index + 1}',
                    color: colors.secondary,
                    size: 21,
                  ),
                ),
              )
            else
              const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }
}
