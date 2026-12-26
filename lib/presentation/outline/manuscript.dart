import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../shared/paper_horizon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../domain/entities/outline_chapter.dart';
import '../nightfall/palette.dart';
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
    this.folio = false,
    this.editCard,
  });
  final int novelId;
  final String title;
  final LeafTarget? current;
  final bool folio;
  final ValueChanged<Inspiration>? editCard;

  @override
  ConsumerState<Manuscript> createState() => _ManuscriptState();
}

class _ManuscriptState extends ConsumerState<Manuscript> {
  String query = '';
  int? reading;
  bool? night;
  final search = TextEditingController();
  Future<void> _copy(List<_Leaf> leaves) async {
    const title = Text('复制全书');
    const description = Text('把书名、章名、小节和其中全部文字复制到系统剪贴板。章上单独挂靠的灵感会标注为章中灵感。');
    final copy = widget.folio
        ? await showCupertinoDialog<bool>(
            context: context,
            builder: (ctx) => CupertinoAlertDialog(
              title: title,
              content: description,
              actions: [
                CupertinoDialogAction(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('取消'),
                ),
                CupertinoDialogAction(
                  isDefaultAction: true,
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('复制'),
                ),
              ],
            ),
          )
        : await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: title,
              content: description,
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
    if (widget.folio) {
      showCupertinoDialog<void>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(message),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(ctx),
              child: const Text('好'),
            ),
          ],
        ),
      );
      return;
    }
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
    night = ref.read(sharedPreferencesProvider).getBool('reader.night');
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final system = widget.folio ? Folio.of(context) : null;
    final novel = widget.novelId;
    final outline = ref.watch(outlineProvider(novel));
    final chapters = ref.watch(chapterInspirationsProvider(novel));
    final sections = ref.watch(sectionInspirationsProvider(novel));
    if (outline.hasError || chapters.hasError || sections.hasError) {
      final error = Center(
        child: TextButton(
          onPressed: () {
            ref.invalidate(outlineProvider(novel));
            ref.invalidate(chapterInspirationsProvider(novel));
            ref.invalidate(sectionInspirationsProvider(novel));
          },
          child: const Text('未能读到书稿，轻点重试'),
        ),
      );
      return system == null
          ? error
          : Scaffold(backgroundColor: system.paper, body: error);
    }
    if (!outline.hasValue || !chapters.hasValue || !sections.hasValue) {
      if (system != null) {
        return Scaffold(
          backgroundColor: system.paper,
          body: const Center(child: CupertinoActivityIndicator()),
        );
      }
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

    // 目录始终跟随应用，只有主动切换过阅读模式才覆盖正文的明暗。
    final dark = (at >= 0 ? night : null) ?? system?.dark ?? false;
    final folio = system == null ? null : Folio(dark);
    final ink = folio?.ink ?? (dark ? const Color(0xffe8e1cc) : _ink);
    final muted = folio?.secondary ?? (dark ? const Color(0xffc4b389) : _brass);
    final action = folio?.tint ?? ink;
    final line = folio?.line ?? muted.withValues(alpha: .23);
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
    final panel = PopScope(
      canPop: at < 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && at >= 0) open(null);
      },
      child: Material(
        color: folio?.paper ?? (dark ? const Color(0xff172924) : _paper),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (folio == null && MediaQuery.viewInsetsOf(context).bottom == 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: at < 0 ? 0 : 64,
                child: PaperHorizon(night: dark),
              ),
            SafeArea(
              top: widget.folio,
              child: Column(
                children: [
                  if (folio == null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: 35,
                      height: 4,
                      decoration: BoxDecoration(
                        color: muted.withValues(alpha: .35),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                  Padding(
                    padding: widget.folio
                        ? const EdgeInsets.symmetric(horizontal: 6)
                        : const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: at < 0 ? '收起书稿' : '返回目录',
                          color: action,
                          onPressed: () =>
                              at < 0 ? Navigator.pop(context) : open(null),
                          icon: Icon(
                            widget.folio
                                ? CupertinoIcons.chevron_back
                                : at < 0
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
                              fontSize: widget.folio ? 17 : 18,
                              color: ink,
                              letterSpacing: widget.folio ? 0 : 1.3,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (at >= 0)
                          IconButton(
                            tooltip: dark ? '日间阅读' : '夜间阅读',
                            color: action,
                            onPressed: () {
                              setState(() => night = !dark);
                              prefs.setBool('reader.night', !dark);
                            },
                            icon: Icon(
                              dark
                                  ? CupertinoIcons.sun_max
                                  : CupertinoIcons.moon,
                              size: 21,
                            ),
                          )
                        else if (leaves.isNotEmpty)
                          IconButton(
                            tooltip: '复制全书',
                            onPressed: () => _copy(leaves),
                            color: action,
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
                      Expanded(
                        child: folio != null
                            ? _EmptyFolio(folio: folio)
                            : const _EmptyBook(),
                      )
                    else ...[
                      Padding(
                        padding: widget.folio
                            ? const EdgeInsets.fromLTRB(18, 5, 18, 12)
                            : const EdgeInsets.fromLTRB(22, 0, 22, 10),
                        child: TextField(
                          controller: search,
                          autofillHints: null,
                          textInputAction: TextInputAction.search,
                          onChanged: (s) => setState(() => query = s),
                          style: TextStyle(
                            fontSize: widget.folio ? 17 : 16,
                            color: ink,
                          ),
                          decoration: InputDecoration(
                            hintText: '搜章名、小节或正文',
                            hintStyle: TextStyle(
                              color:
                                  folio?.secondary ?? const Color(0xff776e60),
                            ),
                            filled: true,
                            fillColor: folio?.wash ?? const Color(0xffefeade),
                            contentPadding: widget.folio
                                ? const EdgeInsets.symmetric(vertical: 9)
                                : null,
                            prefixIconConstraints: widget.folio
                                ? const BoxConstraints.tightFor(
                                    width: 38,
                                    height: 38,
                                  )
                                : null,
                            suffixIconConstraints: widget.folio
                                ? const BoxConstraints.tightFor(
                                    width: 40,
                                    height: 38,
                                  )
                                : null,
                            isDense: true,
                            border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(
                                widget.folio ? 11 : 15,
                              ),
                            ),
                            prefixIcon: Icon(
                              CupertinoIcons.search,
                              size: widget.folio ? 17 : 19,
                              color: folio?.secondary ?? _pine,
                            ),
                            suffixIcon: query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: '清空搜索',
                                    icon: Icon(
                                      CupertinoIcons.xmark_circle_fill,
                                      color: folio?.secondary ?? _pine,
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
                          padding: widget.folio
                              ? const EdgeInsets.fromLTRB(18, 0, 18, 8)
                              : const EdgeInsets.fromLTRB(22, 2, 22, 10),
                          child: FilledButton(
                            key: const Key('连读书稿'),
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  folio?.tint.withValues(alpha: .1) ?? _pine,
                              foregroundColor: folio?.tint ?? _paper,
                              padding: widget.folio
                                  ? const EdgeInsets.symmetric(horizontal: 16)
                                  : null,
                              textStyle: widget.folio
                                  ? const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    )
                                  : null,
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                            onPressed: () =>
                                open(pages[saved < 0 ? 0 : saved].$2.id),
                            child: Row(
                              children: [
                                Icon(
                                  widget.folio
                                      ? CupertinoIcons.book_fill
                                      : CupertinoIcons.book,
                                  size: 20,
                                ),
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
                                  style: TextStyle(
                                    color:
                                        folio?.secondary ??
                                        const Color(0xffe8d5a6),
                                    fontSize: widget.folio ? 14 : null,
                                    fontWeight: widget.folio
                                        ? FontWeight.w400
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Expanded(
                        child: rows.isEmpty
                            ? Center(
                                child: Text(
                                  '没有找到匹配的文字',
                                  style: TextStyle(
                                    color: folio?.secondary ?? _ink,
                                    fontSize: widget.folio ? 16 : null,
                                  ),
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
                                    shape: folio != null && i + 1 < rows.length
                                        ? Border(
                                            bottom: BorderSide(
                                              color: line,
                                              width: 0,
                                            ),
                                          )
                                        : null,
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
                                      color: selected
                                          ? (folio?.tint ?? _pine)
                                          : muted,
                                    ),
                                    minLeadingWidth: 16,
                                    horizontalTitleGap: 10,
                                    title: Text(
                                      leaf.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: selected
                                            ? (folio?.tint ?? _pine)
                                            : ink,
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
                                            style: TextStyle(
                                              color: ink,
                                              fontSize: widget.folio
                                                  ? 15
                                                  : null,
                                              height: widget.folio
                                                  ? 1.45
                                                  : null,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                    trailing: hit != null
                                        ? Icon(
                                            CupertinoIcons.chevron_right,
                                            size: 15,
                                            color: muted,
                                          )
                                        : cards.isEmpty
                                        ? Icon(
                                            widget.folio
                                                ? CupertinoIcons.chevron_right
                                                : CupertinoIcons.location,
                                            size: widget.folio ? 14 : 16,
                                            color: muted,
                                          )
                                        : TextButton(
                                            onPressed: () =>
                                                open(cards.first.id),
                                            child: Text(
                                              '读 ${cards.length} 篇',
                                              style: TextStyle(
                                                color: folio?.tint ?? _pine,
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
                      thickness: widget.folio ? 0 : null,
                      indent: widget.folio ? 0 : 25,
                      endIndent: widget.folio ? 0 : 25,
                      color: line,
                    ),
                    Expanded(
                      child: _ReadingPages(
                        pages: pages,
                        initial: at,
                        folio: widget.folio,
                        ink: ink,
                        muted: muted,
                        select: (index) => open(pages[index].$2.id),
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: widget.folio ? 0 : null,
                      color: line,
                    ),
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
                              widget.folio
                                  ? CupertinoIcons.list_bullet
                                  : CupertinoIcons.bookmark_fill,
                              size: widget.folio ? 20 : 15,
                              color: folio?.tint ?? muted,
                            ),
                            label: Text(
                              '${at + 1} / ${pages.length}',
                              style: TextStyle(color: folio?.secondary ?? ink),
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            key: const Key('从连读改稿'),
                            onPressed: () {
                              final edit = widget.editCard;
                              if (edit != null) {
                                edit(current.$2);
                              } else {
                                Navigator.push(
                                  context,
                                  cardEditorRoute(context, current.$2),
                                );
                              }
                            },
                            icon: Icon(
                              widget.folio
                                  ? CupertinoIcons.square_pencil
                                  : CupertinoIcons.pencil,
                              size: 20,
                              color: action,
                            ),
                            label: Text(
                              '改稿',
                              style: TextStyle(
                                color: action,
                                fontSize: widget.folio ? 16 : null,
                              ),
                            ),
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
    if (folio == null) return panel;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(backgroundColor: folio.paper, body: panel),
    );
  }
}

class _ReadingPages extends StatefulWidget {
  const _ReadingPages({
    required this.pages,
    required this.initial,
    required this.folio,
    required this.select,
    required this.ink,
    required this.muted,
  });
  final List<(_Leaf, Inspiration)> pages;
  final int initial;
  final bool folio;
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
        padding: widget.folio
            ? const EdgeInsets.fromLTRB(24, 24, 24, 40)
            : const EdgeInsets.fromLTRB(27, 28, 27, 36),
        children: [
          Text(
            leaf.heading ? '章中灵感' : '正文',
            style: TextStyle(
              letterSpacing: widget.folio ? 0 : 4,
              fontWeight: widget.folio ? FontWeight.w500 : null,
              color: widget.muted,
              fontSize: 13,
            ),
          ),
          SizedBox(height: widget.folio ? 12 : 18),
          SelectableText(
            card.content,
            style: widget.folio
                ? contentTextStyle(
                    text: card.content,
                    fontSize: 19,
                    fontWeight: FontWeight.w400,
                    height: 1.8,
                    letterSpacing: .3,
                    color: widget.ink,
                  )
                : TextStyle(
                    fontSize: 19,
                    height: 1.96,
                    letterSpacing: .65,
                    color: widget.ink,
                  ),
          ),
          const SizedBox(height: 30),
          Text(
            index + 1 < widget.pages.length
                ? '左滑读下一篇  ›'
                : widget.folio
                ? '已读完'
                : '·  卷  终  ·',
            textAlign: TextAlign.center,
            style: TextStyle(color: widget.muted, fontSize: 14),
          ),
        ],
      );
    },
  );
}

class _EmptyFolio extends StatelessWidget {
  const _EmptyFolio({required this.folio});
  final Folio folio;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.book, color: folio.secondary, size: 42),
          const SizedBox(height: 16),
          Text(
            '还没有章节',
            style: TextStyle(
              color: folio.ink,
              fontSize: 22,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            '添加章节后，就能在这里检索和通读全书。',
            textAlign: TextAlign.center,
            style: TextStyle(color: folio.secondary, fontSize: 16, height: 1.4),
          ),
        ],
      ),
    ),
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
