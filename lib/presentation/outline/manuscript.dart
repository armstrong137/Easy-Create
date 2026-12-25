import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../shared/paper_horizon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../domain/entities/outline_chapter.dart';
import '../section/card_editor_page.dart';
import '../shared/quick_capture/capture_button_prefs.dart';
import 'outline_page.dart';

const _paper = Color(0xfffaf6ec);
const _ink = Color(0xff332e23);
const _pine = Color(0xff244e43);
const _brass = Color(0xff95682f);

typedef LeafTarget = (int chapter, int section);

class _Leaf {
  const _Leaf(this.target, this.title, this.cards);
  final LeafTarget target;
  final String title;
  final List<Inspiration> cards;
  bool get heading => target.$2 == 0;
}

// 章上直接挂靠的灵感单列，小节正文采用原卡堆的顺序。不要改动数据流持有的列表。
List<_Leaf> _collect(
  List<OutlineChapter> outline,
  Map<int, List<Inspiration>> chapters,
  Map<int, List<Inspiration>> sections,
) {
  final leaves = <_Leaf>[];
  for (final item in outline) {
    final id = item.chapter.id;
    final chapterCards = [...?chapters[id]]
      ..sort((a, b) {
        final order = a.cardOrder.compareTo(b.cardOrder);
        return order != 0 ? order : a.id.compareTo(b.id);
      });
    leaves.add(_Leaf((id, 0), item.chapter.title, chapterCards));
    for (final s in item.sections) {
      final cards = [...?sections[s.id]]
        ..sort((a, b) {
          final order = a.cardOrder.compareTo(b.cardOrder);
          return order != 0 ? order : a.id.compareTo(b.id);
        });
      leaves.add(_Leaf((id, s.id), s.title, cards));
    }
  }
  return leaves;
}

class Manuscript extends ConsumerStatefulWidget {
  const Manuscript({
    super.key,
    required this.novelId,
    required this.title,
    required this.current,
  });
  final int novelId;
  final String title;
  final LeafTarget? current;

  @override
  ConsumerState<Manuscript> createState() => _ManuscriptState();
}

class _ManuscriptState extends ConsumerState<Manuscript> {
  String query = '';
  int? reading;
  bool night = false;
  final search = TextEditingController();
  Future<void> _copy(List<_Leaf> leaves) async {
    final copy = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('复制全书'),
        content: const Text('把书名、章名、小节和其中全部文字复制到系统剪贴板。章上单独挂靠的灵感会标注为章中灵感。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('复制'),
          ),
        ],
      ),
    );
    if (copy != true || !mounted) return;
    final text = StringBuffer(widget.title);
    for (final leaf in leaves) {
      text.write('\n\n${leaf.title}');
      if (leaf.heading && leaf.cards.isNotEmpty) text.write('\n【章中灵感】');
      for (final card in leaf.cards) {
        text.write('\n\n${card.content}');
      }
    }
    try {
      await Clipboard.setData(ClipboardData(text: text.toString()));
      if (mounted) _notice('已复制全书');
    } catch (_) {
      if (mounted) _notice('系统未允许复制');
    }
  }

  void _notice(String message) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('好'),
          ),
        ],
      ),
    );
  }

  String get _mark => 'manuscript.${widget.novelId}.card';
  @override
  void initState() {
    super.initState();
    night =
        ref.read(sharedPreferencesProvider).getBool('reader.night') ?? false;
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.novelId;
    final outline = ref.watch(outlineProvider(novel));
    final chapters = ref.watch(chapterInspirationsProvider(novel));
    final sections = ref.watch(sectionInspirationsProvider(novel));
    if (outline.hasError || chapters.hasError || sections.hasError) {
      return Center(
        child: TextButton(
          onPressed: () {
            ref.invalidate(outlineProvider(novel));
            ref.invalidate(chapterInspirationsProvider(novel));
            ref.invalidate(sectionInspirationsProvider(novel));
          },
          child: const Text('未能读到书稿，轻点重试'),
        ),
      );
    }
    if (!outline.hasValue || !chapters.hasValue || !sections.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }
    final leaves = _collect(
      outline.requireValue,
      chapters.requireValue,
      sections.requireValue,
    );
    final pages = [
      for (final leaf in leaves)
        for (final card in leaf.cards) (leaf, card),
    ];
    final at = pages.indexWhere((p) => p.$2.id == reading);
    final prefs = ref.read(sharedPreferencesProvider);
    final last = prefs.getInt(_mark);
    final saved = pages.indexWhere((p) => p.$2.id == last);
    void open(int? id) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => reading = id);
      if (id != null) prefs.setInt(_mark, id);
    }

    final dark = at >= 0 && night;
    final ink = dark ? const Color(0xffe8e1cc) : _ink;
    final muted = dark ? const Color(0xffc4b389) : _brass;
    final q = query.trim().toLowerCase();
    final rows = <(_Leaf, Inspiration?)>[];
    if (at < 0) {
      for (final leaf in leaves) {
        if (q.isEmpty || leaf.title.toLowerCase().contains(q)) {
          rows.add((leaf, null));
        }
        if (q.isNotEmpty) {
          for (final card in leaf.cards) {
            if (card.content.toLowerCase().contains(q)) rows.add((leaf, card));
          }
        }
      }
    }
    final current = at >= 0 ? pages[at] : null;
    final title = current == null
        ? widget.title
        : [
            if (!current.$1.heading)
              leaves
                  .firstWhere((l) => l.target == (current.$1.target.$1, 0))
                  .title,
            current.$1.title,
          ].join(' · ');
    return PopScope(
      canPop: at < 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && at >= 0) open(null);
      },
      child: Material(
        color: dark ? const Color(0xff172924) : _paper,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: at < 0 ? 0 : 64,
                child: PaperHorizon(night: dark),
              ),
            SafeArea(
              top: false,
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 35,
                    height: 4,
                    decoration: BoxDecoration(
                      color: muted.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: at < 0 ? '收起书稿' : '返回目录',
                          color: ink,
                          onPressed: () =>
                              at < 0 ? Navigator.pop(context) : open(null),
                          icon: Icon(
                            at < 0
                                ? CupertinoIcons.xmark
                                : CupertinoIcons.list_bullet,
                            size: 21,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              color: ink,
                              letterSpacing: 1.3,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (at >= 0)
                          IconButton(
                            tooltip: night ? '日间阅读' : '夜间阅读',
                            color: ink,
                            onPressed: () {
                              setState(() => night = !night);
                              ref
                                  .read(sharedPreferencesProvider)
                                  .setBool('reader.night', night);
                            },
                            icon: Icon(
                              night
                                  ? CupertinoIcons.sun_max
                                  : CupertinoIcons.moon,
                              size: 21,
                            ),
                          )
                        else if (leaves.isNotEmpty)
                          IconButton(
                            tooltip: '复制全书',
                            onPressed: () => _copy(leaves),
                            color: ink,
                            icon: const Icon(
                              CupertinoIcons.doc_on_doc,
                              size: 20,
                            ),
                          )
                        else
                          const SizedBox(width: 48),
                      ],
                    ),
                  ),
                  if (current == null) ...[
                    if (leaves.isEmpty)
                      const Expanded(child: _EmptyBook())
                    else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                        child: TextField(
                          controller: search,
                          autofillHints: null,
                          textInputAction: TextInputAction.search,
                          onChanged: (s) => setState(() => query = s),
                          style: const TextStyle(fontSize: 16, color: _ink),
                          decoration: InputDecoration(
                            hintText: '搜章名、小节或正文',
                            hintStyle: const TextStyle(
                              color: Color(0xff776e60),
                            ),
                            filled: true,
                            fillColor: const Color(0xffefeade),
                            isDense: true,
                            border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            prefixIcon: const Icon(
                              CupertinoIcons.search,
                              size: 19,
                              color: _pine,
                            ),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: '清空搜索',
                                    icon: const Icon(
                                      CupertinoIcons.xmark_circle_fill,
                                      color: _pine,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      search.clear();
                                      setState(() => query = '');
                                    },
                                  ),
                          ),
                        ),
                      ),
                      if (q.isEmpty &&
                          pages.isNotEmpty &&
                          MediaQuery.viewInsetsOf(context).bottom == 0)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(22, 2, 22, 10),
                          child: FilledButton(
                            key: const Key('连读书稿'),
                            style: FilledButton.styleFrom(
                              backgroundColor: _pine,
                              foregroundColor: _paper,
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: () =>
                                open(pages[saved < 0 ? 0 : saved].$2.id),
                            child: Row(
                              children: [
                                const Icon(CupertinoIcons.book, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    saved < 0
                                        ? '从头连读'
                                        : '接着读  ·  ${pages[saved].$1.title}',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  '${saved < 0 ? 1 : saved + 1} / ${pages.length}',
                                  style: const TextStyle(
                                    color: Color(0xffe8d5a6),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Expanded(
                        child: rows.isEmpty
                            ? const Center(
                                child: Text(
                                  '没有找到匹配的文字',
                                  style: TextStyle(color: _ink),
                                ),
                              )
                            : ListView.builder(
                                key: ValueKey(q),
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  18,
                                  20,
                                ),
                                itemCount: rows.length,
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                itemBuilder: (context, i) {
                                  final (leaf, hit) = rows[i];
                                  final selected =
                                      leaf.target == widget.current;
                                  final heading = leaf.heading && hit == null;
                                  final cards = leaf.cards;
                                  return ListTile(
                                    key: ValueKey((leaf.target, hit?.id)),
                                    contentPadding: EdgeInsets.only(
                                      left: heading ? 4 : 22,
                                      right: 4,
                                    ),
                                    leading: Icon(
                                      hit != null
                                          ? CupertinoIcons.text_quote
                                          : heading
                                          ? CupertinoIcons.bookmark_fill
                                          : CupertinoIcons.doc_text,
                                      size: heading ? 18 : 16,
                                      color: selected ? _pine : _brass,
                                    ),
                                    minLeadingWidth: 16,
                                    horizontalTitleGap: 10,
                                    title: Text(
                                      leaf.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: selected ? _pine : _ink,
                                        fontSize: heading ? 18 : 16,
                                        fontWeight: heading
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                      ),
                                    ),
                                    subtitle: hit == null
                                        ? null
                                        : Text(
                                            contentExcerpt(hit.content, q),
                                            style: const TextStyle(color: _ink),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                    trailing: hit != null
                                        ? const Icon(
                                            CupertinoIcons.chevron_right,
                                            size: 15,
                                            color: _brass,
                                          )
                                        : cards.isEmpty
                                        ? const Icon(
                                            CupertinoIcons.location,
                                            size: 16,
                                            color: _brass,
                                          )
                                        : TextButton(
                                            onPressed: () =>
                                                open(cards.first.id),
                                            child: Text(
                                              '读 ${cards.length} 篇',
                                              style: const TextStyle(
                                                color: _pine,
                                              ),
                                            ),
                                          ),
                                    onTap: () {
                                      if (hit != null) {
                                        open(hit.id);
                                      } else {
                                        Navigator.pop(context, leaf.target);
                                      }
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ] else ...[
                    Divider(
                      height: 1,
                      indent: 25,
                      endIndent: 25,
                      color: muted.withValues(alpha: .23),
                    ),
                    Expanded(
                      child: _ReadingPages(
                        pages: pages,
                        initial: at,
                        ink: ink,
                        muted: muted,
                        select: (index) => open(pages[index].$2.id),
                      ),
                    ),
                    Divider(height: 1, color: muted.withValues(alpha: .23)),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 5,
                      ),
                      child: Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => open(null),
                            icon: Icon(
                              CupertinoIcons.bookmark_fill,
                              size: 15,
                              color: muted,
                            ),
                            label: Text(
                              '${at + 1} / ${pages.length}',
                              style: TextStyle(color: ink),
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            key: const Key('从连读改稿'),
                            onPressed: () => Navigator.push(
                              context,
                              cardEditorRoute(context, current.$2),
                            ),
                            icon: Icon(
                              CupertinoIcons.pencil,
                              size: 20,
                              color: ink,
                            ),
                            label: Text('改稿', style: TextStyle(color: ink)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadingPages extends StatefulWidget {
  const _ReadingPages({
    required this.pages,
    required this.initial,
    required this.select,
    required this.ink,
    required this.muted,
  });
  final List<(_Leaf, Inspiration)> pages;
  final int initial;
  final ValueChanged<int> select;
  final Color ink, muted;

  @override
  State<_ReadingPages> createState() => _ReadingPagesState();
}

class _ReadingPagesState extends State<_ReadingPages> {
  late final PageController controller = PageController(
    initialPage: widget.initial,
    keepPage: false,
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: controller,
    itemCount: widget.pages.length,
    onPageChanged: widget.select,
    itemBuilder: (context, index) {
      final (leaf, card) = widget.pages[index];
      return ListView(
        key: PageStorageKey(card.id),
        padding: const EdgeInsets.fromLTRB(27, 28, 27, 36),
        children: [
          Text(
            leaf.heading ? '章中灵感' : '正文',
            style: TextStyle(
              letterSpacing: 4,
              color: widget.muted,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 18),
          SelectableText(
            card.content,
            style: TextStyle(
              fontSize: 19,
              height: 1.96,
              letterSpacing: .65,
              color: widget.ink,
            ),
          ),
          const SizedBox(height: 30),
          Text(
            index + 1 < widget.pages.length ? '左滑读下一篇  ›' : '·  卷  终  ·',
            textAlign: TextAlign.center,
            style: TextStyle(color: widget.muted, fontSize: 14),
          ),
        ],
      );
    },
  );
}

class _EmptyBook extends StatelessWidget {
  const _EmptyBook();
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(30, 34, 30, 24),
    children: const [
      Icon(CupertinoIcons.leaf_arrow_circlepath, size: 42, color: _pine),
      SizedBox(height: 20),
      Text(
        '从引子开始',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 24, color: _ink),
      ),
      SizedBox(height: 28),
      Text(
        '双击左侧空白，长出一章。\n双击右侧空白，为对应的章添一节。\n\n上下滑动枝牌，翻看其他章或节。\n轻点进入，长按可改名或剪枝。\n\n随手记下的灵感会留在卷轴里。长按一条，拖到枝牌上，就收进了这部作品。',
        style: TextStyle(height: 1.9, color: _ink, fontSize: 16),
      ),
    ],
  );
}
