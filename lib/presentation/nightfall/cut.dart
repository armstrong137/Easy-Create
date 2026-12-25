import 'package:drift/drift.dart' as drift;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/inspiration_repository.dart';
import 'cinema.dart';

const _sea = Color(0xff081828);
const _ivory = Color(0xfffff3d9);
const _gold = Color(0xffffd18b);
const _foam = Color(0xff87dcd9);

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
      final save = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('保存新的分镜顺序？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('继续剪辑'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('不保存'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      if (!mounted || save == null) return;
      if (save) return _save(id);
    }
    Navigator.pop<int>(context, id);
  }

  Future<void> _preview() async {
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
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
    final multiple = _draft.length > 1;
    return PopScope<int>(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (popped, id) {
        if (!popped) _leave(id);
      },
      child: Scaffold(
        backgroundColor: _sea,
        body: AbsorbPointer(
          absorbing: _busy,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    BackButton(color: _ivory, onPressed: _leave),
                    const Expanded(
                      child: Text(
                        '剪辑台',
                        style: TextStyle(
                          color: _ivory,
                          fontSize: 22,
                          letterSpacing: 3,
                        ),
                      ),
                    ),
                    if (multiple)
                      TextButton(
                        onPressed: _dirty
                            ? () => setState(() {
                                _draft
                                  ..clear()
                                  ..addAll(_snapshot);
                              })
                            : null,
                        style: TextButton.styleFrom(foregroundColor: _gold),
                        child: const Text('还原'),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 4),
                  child: Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ivory,
                      fontSize: 24,
                      height: 1.4,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
                  child: Text(
                    multiple
                        ? '${_draft.length} 个分镜  ·  拖动右侧手柄调整顺序'
                        : '轻点分镜修改原稿',
                    style: const TextStyle(color: _foam, fontSize: 14),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    buildDefaultDragHandles: false,
                    itemCount: _draft.length,
                    onReorderItem: (from, to) {
                      if (from == to || _busy) return;
                      setState(() => _draft.insert(to, _draft.removeAt(from)));
                    },
                    proxyDecorator: (child, index, animation) =>
                        ScaleTransition(
                          scale: Tween(
                            begin: 1.0,
                            end: 1.03,
                          ).animate(animation),
                          child: child,
                        ),
                    itemBuilder: (_, i) => _frame(i),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _draft.isEmpty ? null : _preview,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _ivory,
                            side: const BorderSide(color: Color(0x5587dcd9)),
                            minimumSize: const Size(0, 50),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('试映'),
                        ),
                      ),
                      if (multiple) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _dirty ? _save : null,
                            style: FilledButton.styleFrom(
                              foregroundColor: _sea,
                              backgroundColor: _gold,
                              minimumSize: const Size(0, 50),
                            ),
                            child: Text(_busy ? '保存中…' : '保存顺序'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _frame(int index) {
    final card = _draft[index];
    const scenes = ['whale', 'isle', 'train'];
    final scene = scenes[(widget.backdrop + index) % scenes.length];
    final quote = card.content.characters.take(100).toString().trim();
    return Padding(
      key: ValueKey(card.id),
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Material(
        color: const Color(0xff122c3d),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: () => _leave(card.id),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 58,
                          height: 78,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                'assets/textures/$scene.png',
                                fit: BoxFit.cover,
                                cacheWidth: 160,
                                excludeFromSemantics: true,
                                errorBuilder: (_, _, _) =>
                                    const ColoredBox(color: _sea),
                              ),
                              Align(
                                alignment: const Alignment(0, .89),
                                child: Text(
                                  (index + 1).toString().padLeft(2, '0'),
                                  style: const TextStyle(
                                    color: _ivory,
                                    letterSpacing: 2,
                                    shadows: [Shadow(blurRadius: 6)],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          quote.isEmpty ? '空白分镜' : quote,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _ivory,
                            fontSize: 16,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_draft.length > 1)
              ReorderableDragStartListener(
                index: index,
                child: SizedBox(
                  width: 48,
                  height: 82,
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    semanticLabel: '拖动分镜 ${index + 1}',
                    color: _foam,
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
