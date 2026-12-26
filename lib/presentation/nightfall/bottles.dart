import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../home/home_page.dart' show inspirationPoolProvider;
import 'palette.dart';

class NightBottles extends ConsumerStatefulWidget {
  const NightBottles({
    super.key,
    this.destination,
    this.chapterId,
    this.sectionId,
    this.capture = false,
  });

  final String? destination;
  final int? chapterId;
  final int? sectionId;
  final bool capture;

  @override
  ConsumerState<NightBottles> createState() => _NightBottlesState();
}

class _NightBottlesState extends ConsumerState<NightBottles> {
  String? _query;

  Future<void> _open({Inspiration? note, List<Inspiration>? pool}) async {
    FocusScope.of(context).unfocus();
    final delivered = await Navigator.of(context).push<int>(
      CupertinoPageRoute<int>(
        fullscreenDialog: note == null,
        builder: (_) => _Letter(target: widget, original: note, pool: pool),
      ),
    );
    if (mounted && delivered != null) Navigator.pop(context, delivered);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.capture) return _Letter(target: widget);
    final f = Folio.of(context);
    final notes = ref.watch(inspirationPoolProvider);
    final search = _query != null;
    return Scaffold(
      backgroundColor: f.bg,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (search)
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 14, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          autofocus: true,
                          onChanged: (value) => setState(
                            () => _query = value.trim().toLowerCase(),
                          ),
                          textInputAction: TextInputAction.search,
                          style: TextStyle(color: f.ink, fontSize: 17),
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                              borderSide: BorderSide.none,
                            ),
                            filled: true,
                            fillColor: f.paper,
                            prefixIcon: Icon(
                              CupertinoIcons.search,
                              color: f.secondary,
                              size: 19,
                            ),
                            prefixIconConstraints:
                                const BoxConstraints.tightFor(width: 37),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 8,
                            ),
                            hintText: '搜索灵感',
                            hintStyle: TextStyle(color: f.secondary),
                          ),
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.only(left: 12),
                        onPressed: () => setState(() => _query = null),
                        foregroundColor: f.tint,
                        child: const Text('取消'),
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: CustomScrollView(
                key: ValueKey(search),
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (!search)
                    CupertinoSliverNavigationBar(
                      largeTitle: Text('灵感', style: TextStyle(color: f.ink)),
                      backgroundColor: f.bg.withValues(alpha: .93),
                      border: null,
                      transitionBetweenRoutes: false,
                      leading: CupertinoNavigationBarBackButton(
                        color: f.tint,
                        onPressed: () => Navigator.maybePop(context),
                      ),
                      trailing: Tooltip(
                        message: '搜索灵感',
                        child: CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: () => setState(() => _query = ''),
                          child: Icon(
                            CupertinoIcons.search,
                            size: 23,
                            color: f.tint,
                          ),
                        ),
                      ),
                    ),
                  notes.when(
                    loading: () => const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CupertinoActivityIndicator()),
                    ),
                    error: (_, _) => SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: CupertinoButton(
                          onPressed: () =>
                              ref.invalidate(inspirationPoolProvider),
                          child: const Text('暂时无法读取，轻点重试'),
                        ),
                      ),
                    ),
                    data: (pool) => _list(f, pool),
                  ),
                ],
              ),
            ),
            if (!search)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 15),
                child: CupertinoButton(
                  color: f.tint,
                  foregroundColor: f.dark ? f.bg : Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 23,
                    vertical: 13,
                  ),
                  borderRadius: BorderRadius.circular(30),
                  onPressed: () => _open(),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.square_pencil, size: 20),
                      SizedBox(width: 7),
                      Text(
                        '记下灵感',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _list(Folio f, List<Inspiration> pool) {
    final query = _query;
    final notes = query == null || query.isEmpty
        ? pool
        : pool
              .where((note) => note.content.toLowerCase().contains(query))
              .toList();
    if (notes.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: query == null
              ? CupertinoButton(
                  onPressed: () => _open(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _Notepapers(width: 156),
                      const SizedBox(height: 20),
                      Text(
                        '还没有灵感',
                        style: TextStyle(
                          color: f.ink,
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        '轻点这里，写下第一条。',
                        style: TextStyle(fontSize: 15, color: f.secondary),
                      ),
                    ],
                  ),
                )
              : Text(
                  '没有找到灵感',
                  style: TextStyle(color: f.secondary, fontSize: 17),
                ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
      sliver: SliverList.builder(
        itemCount: notes.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (query == null && pool.length >= 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 17),
                    child: CupertinoButton(
                      color: f.paper,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      borderRadius: BorderRadius.circular(21),
                      onPressed: () => _open(pool: pool),
                      child: Row(
                        children: [
                          const _Notepapers(width: 68),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '两瓶相遇',
                                  style: TextStyle(
                                    color: f.ink,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 17,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '随机组合两条灵感',
                                  style: TextStyle(
                                    color: f.secondary,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(CupertinoIcons.shuffle, color: f.tint, size: 21),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 6, 10),
                  child: Row(
                    children: [
                      Text(
                        query == null ? '全部灵感' : '搜索结果',
                        style: TextStyle(
                          color: f.ink,
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        '${notes.length}',
                        style: TextStyle(color: f.secondary, fontSize: 17),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }
          final note = notes[index - 1];
          final date = note.updatedAt.toLocal();
          final now = DateTime.now();
          final time =
              '${date.hour.toString().padLeft(2, "0")}:${date.minute.toString().padLeft(2, "0")}';
          final stamp = DateUtils.isSameDay(now, date)
              ? '今天  $time'
              : '${date.year == now.year ? "" : "${date.year}年"}${date.month}月${date.day}日  $time';
          final excerpt = contentExcerpt(note.content, query ?? '').trim();
          const corner = Radius.circular(18);
          return DecoratedBox(
            decoration: BoxDecoration(
              color: f.paper,
              borderRadius: BorderRadius.vertical(
                top: index == 1 ? corner : Radius.zero,
                bottom: index == notes.length ? corner : Radius.zero,
              ),
            ),
            child: Column(
              children: [
                CupertinoButton(
                  key: ValueKey('拾取灵感${note.id}'),
                  onPressed: () => _open(note: note),
                  padding: const EdgeInsets.fromLTRB(17, 14, 13, 13),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              excerpt,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: contentTextStyle(
                                text: excerpt,
                                color: f.ink,
                                fontSize: 17,
                                height: 1.46,
                                letterSpacing: .2,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              stamp,
                              style: TextStyle(
                                color: f.secondary,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Icon(
                        CupertinoIcons.chevron_right,
                        color: f.secondary.withValues(alpha: .65),
                        size: 15,
                      ),
                    ],
                  ),
                ),
                if (index < notes.length)
                  Divider(height: .5, thickness: .5, indent: 17, color: f.line),
              ],
            ),
          );
        },
      ),
    );
  }
}

// 用两页有轻微倾角的便笺表示可重新组合的原稿。
class _Notepapers extends StatelessWidget {
  const _Notepapers({required this.width});
  final double width;

  @override
  Widget build(BuildContext context) {
    final f = Folio.of(context);
    Widget note(bool first) {
      final base = first ? const Color(0xffb4d5ff) : const Color(0xffffecac);
      final ink = first ? const Color(0xff2365ac) : const Color(0xff92541b);
      return Transform.rotate(
        angle: first ? -.21 : .14,
        child: Container(
          width: 47,
          height: 59,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [base, Color.lerp(base, Colors.white, .45)!],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: f.dark ? 0.27 : 0.12),
                offset: const Offset(0, 3),
                blurRadius: 6,
              ),
            ],
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: Colors.white.withValues(alpha: .5),
              width: .6,
            ),
          ),
          padding: const EdgeInsets.fromLTRB(7, 9, 7, 5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 3,
                width: first ? 20 : 15,
                color: ink.withValues(alpha: .55),
              ),
              const SizedBox(height: 4),
              for (final length in [31.0, 28.0, 31.0, 19.0])
                Container(
                  height: 1.25,
                  width: length,
                  margin: const EdgeInsets.only(top: 5),
                  color: ink.withValues(alpha: .3),
                ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      height: width * .82,
      child: FittedBox(
        child: SizedBox(
          width: 90,
          height: 74,
          child: Stack(
            children: [
              Positioned(left: 8, top: 5, child: note(true)),
              Positioned(right: 9, top: 9, child: note(false)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Letter extends ConsumerStatefulWidget {
  const _Letter({required this.target, this.original, this.pool});

  final NightBottles target;
  final Inspiration? original;
  final List<Inspiration>? pool;

  @override
  ConsumerState<_Letter> createState() => _LetterState();
}

class _LetterState extends ConsumerState<_Letter> {
  late final TextEditingController _text;
  late String _initial;
  bool _saving = false;
  bool _dirty = false;
  int? _first;
  int? _second;

  bool get _mix => widget.pool != null;

  @override
  void initState() {
    super.initState();
    _initial = widget.original?.content ?? '';
    _text = TextEditingController(text: _initial);
    if (_mix) _shuffle();
  }

  // 抽两张不同的原稿。换一组时避免原地重复，两张时交换开头和结尾。
  void _shuffle() {
    final pool = widget.pool!;
    final random = Random();
    int except(int? previous, int length) {
      if (previous == null) return random.nextInt(length);
      final roll = random.nextInt(length - 1);
      return roll < previous ? roll : roll + 1;
    }

    final start = except(_first, pool.length);
    var end = except(start, pool.length);
    if (pool.length > 2 && start == _second && end == _first) {
      end = (end + 1) % pool.length;
      if (end == start) end = (end + 1) % pool.length;
    }
    _first = start;
    _second = end;
    final opening = pool[start].content;
    _initial = '$opening\n\n\n\n${pool[end].content}';
    _text.value = TextEditingValue(
      text: _initial,
      selection: TextSelection.collapsed(offset: opening.length + 2),
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (_saving) return;
    if (_dirty) {
      final discard = await showCupertinoDialog<bool>(
        context: context,
        builder: (context) => CupertinoAlertDialog(
          title: const Text('放弃还没有保存的文字？'),
          actions: [
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.pop(context),
              child: const Text('继续写'),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('放弃'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> _save({bool send = false}) async {
    if (_saving) return;
    final draft = _text.text;
    if (draft.trim().isEmpty) {
      _message('请先写点什么');
      return;
    }
    setState(() => _saving = true);
    final notes = ref.read(inspirationRepositoryProvider);
    final target = widget.target;
    try {
      // 先写后送共用事务，目标消失时回滚，避免重复写入或误改原稿。
      final id = await ref.read(appDatabaseProvider).transaction(() async {
        final original = widget.original;
        final id = original?.id ?? (await notes.addInspiration(draft)).id;
        if (original != null) {
          await notes.updateContent(
            id,
            draft,
            expectedContent: original.content,
          );
        }
        if (send) {
          final section = target.sectionId;
          if (section != null) {
            await notes.assignToSection(id, section);
          } else {
            await notes.assignToChapter(id, target.chapterId!);
          }
        }
        return id;
      });
      if (!mounted) return;
      if (!send) _message(_mix ? '已另存为新灵感，原稿已保留' : '灵感已保存');
      Navigator.pop(context, send ? id : null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _message(send ? '送入失败，文字仍在这里' : '未能保存，请保留文字再试');
    }
  }

  void _message(String text) {
    final f = Folio.of(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(26, 0, 26, 84),
          backgroundColor: f.ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          content: Text(
            text,
            style: TextStyle(color: f.paper),
            textAlign: TextAlign.center,
          ),
          duration: const Duration(milliseconds: 1350),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final f = Folio.of(context);
    final target = widget.target;
    final canSend =
        target.destination != null &&
        (target.chapterId != null || target.sectionId != null);
    final title = _mix
        ? '两瓶相遇'
        : widget.original == null
        ? '记下灵感'
        : '灵感';
    return PopScope<int>(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: Scaffold(
        backgroundColor: f.paper,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 65,
                      child: CupertinoButton(
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.only(left: 6),
                        onPressed: _saving ? null : _leave,
                        child: Tooltip(
                          message: '关闭',
                          child: Icon(
                            widget.original == null
                                ? CupertinoIcons.xmark
                                : CupertinoIcons.back,
                            color: f.ink,
                            size: 21,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: f.ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(
                      width: 65,
                      child: CupertinoButton(
                        padding: EdgeInsets.zero,
                        alignment: Alignment.centerRight,
                        foregroundColor: f.tint,
                        onPressed: _saving ? null : () => _save(),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            _saving
                                ? '保存中'
                                : _mix
                                ? '另存'
                                : '保存',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 17,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_mix)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 14, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '组合后会保留原稿',
                          style: TextStyle(color: f.secondary, fontSize: 14),
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        foregroundColor: f.tint,
                        onPressed: _dirty || _saving
                            ? null
                            : () => setState(_shuffle),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CupertinoIcons.shuffle, size: 17),
                            SizedBox(width: 5),
                            Text('换一组', style: TextStyle(fontSize: 15)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: TextField(
                  key: const Key('瓶中正文'),
                  controller: _text,
                  autofocus: widget.original == null,
                  readOnly: _saving,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  cursorColor: f.tint,
                  style: TextStyle(
                    fontFamily: appFontFamily,
                    fontFamilyFallback: brandFallback,
                    fontSize: 19,
                    height: 1.72,
                    letterSpacing: .25,
                    color: f.ink,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.fromLTRB(22, 16, 22, 12),
                    hintText: '写点什么…',
                    hintStyle: TextStyle(color: f.secondary, fontSize: 19),
                  ),
                  onChanged: (value) {
                    final dirty = value != _initial;
                    if (dirty != _dirty) setState(() => _dirty = dirty);
                  },
                ),
              ),
              if (canSend)
                TextFieldTapRegion(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: f.line, width: .5)),
                    ),
                    child: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 14,
                      ),
                      foregroundColor: f.tint,
                      onPressed: _saving ? null : () => _save(send: true),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            CupertinoIcons.arrow_turn_up_right,
                            size: 19,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '送入  ${target.destination}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
