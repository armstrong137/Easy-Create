import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../outline/outline_page.dart'
    show
        chapterInspirationsProvider,
        outlineProvider,
        sectionInspirationsProvider;
import '../shared/title_save_dialog.dart';
import 'palette.dart';

class NightChart extends ConsumerStatefulWidget {
  const NightChart({
    super.key,
    required this.book,
    this.chapterId,
    this.sectionId,
  });
  final Novel book;
  final int? chapterId;
  final int? sectionId;

  @override
  ConsumerState<NightChart> createState() => _NightChartState();
}

class _NightChartState extends ConsumerState<NightChart> {
  ScrollController? _scroll;
  bool _creating = false;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  Future<void> _add([Chapter? parent]) async {
    if (_creating) return;
    setState(() => _creating = true);
    final repo = ref.read(novelRepositoryProvider);
    try {
      final place = parent == null
          ? ((await repo.createChapter(novelId: widget.book.id)).id, 0)
          : (parent.id, (await repo.createSection(chapterId: parent.id)).id);
      if (mounted) Navigator.pop(context, place);
    } catch (_) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('添加失败，请重试')));
    }
  }

  void _rename(Chapter chapter, Section? section) {
    final repo = ref.read(novelRepositoryProvider);
    final initial = section?.title ?? chapter.title;
    final colors = Folio.of(context);
    showCupertinoDialog<void>(
      context: context,
      builder: (dialog) => TitleSaveDialog(
        initial: initial,
        write: (title) => section == null
            ? repo.renameChapter(chapter.id, title, expectedTitle: initial)
            : repo.renameSection(section.id, title, expectedTitle: initial),
        builder: (controller, submit, error) => CupertinoAlertDialog(
          title: Text(section == null ? '重命名章节' : '重命名小节'),
          content: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Material(
              color: colors.paper,
              borderRadius: BorderRadius.circular(9),
              child: TextField(
                controller: controller,
                autofocus: true,
                enabled: submit != null,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => submit?.call(),
                style: TextStyle(color: colors.ink, fontSize: 16),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  isDense: true,
                  errorText: error,
                  errorMaxLines: 3,
                ),
              ),
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: submit == null ? null : () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: submit,
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Folio.of(context);
    return PopScope<(int, int)>(
      canPop: !_creating,
      child: AbsorbPointer(
        absorbing: _creating,
        child: Scaffold(
          backgroundColor: colors.bg,
          resizeToAvoidBottomInset: false,
          appBar: CupertinoNavigationBar(
            backgroundColor: colors.bg,
            border: null,
            automaticallyImplyLeading: false,
            leading: CupertinoNavigationBarBackButton(
              color: colors.tint,
              onPressed: () => Navigator.pop(context),
            ),
            middle: Text(
              '目录',
              style: TextStyle(color: colors.ink, fontWeight: FontWeight.w600),
            ),
            trailing: CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed: () => _add(),
              child: _creating
                  ? const CupertinoActivityIndicator()
                  : Text(
                      '添加新章',
                      style: TextStyle(fontSize: 16, color: colors.tint),
                    ),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: _chart(colors),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chart(Folio colors) {
    final id = widget.book.id;
    final outline = ref.watch(outlineProvider(id));
    final chapters = ref.watch(chapterInspirationsProvider(id));
    final sections = ref.watch(sectionInspirationsProvider(id));
    if (outline.hasError || chapters.hasError || sections.hasError) {
      return Center(
        child: TextButton(
          onPressed: () {
            ref.invalidate(outlineProvider(id));
            ref.invalidate(chapterInspirationsProvider(id));
            ref.invalidate(sectionInspirationsProvider(id));
          },
          child: const Text('读取目录失败，轻点重试'),
        ),
      );
    }
    if (!outline.hasValue || !chapters.hasValue || !sections.hasValue) {
      return const Center(child: CupertinoActivityIndicator());
    }
    final groups = outline.requireValue;
    if (groups.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.book, size: 50, color: colors.secondary),
            const SizedBox(height: 14),
            Text(
              '还没有章节',
              style: TextStyle(
                color: colors.ink,
                fontSize: 21,
                fontWeight: FontWeight.w600,
              ),
            ),
            CupertinoButton(
              onPressed: () => _add(),
              child: Text('添加引子', style: TextStyle(color: colors.tint)),
            ),
          ],
        ),
      );
    }
    // 每章依次是直属片段、各小节和新增入口，避免把小节重复计入章。
    final rows = <(Chapter, Section?, bool)>[
      for (final g in groups) ...[
        (g.chapter, null, false),
        for (final part in g.sections) (g.chapter, part, false),
        (g.chapter, null, true),
      ],
    ];
    final current = rows.indexWhere(
      (row) =>
          !row.$3 &&
          row.$1.id == widget.chapterId &&
          (row.$2?.id ?? 0) == (widget.sectionId ?? 0),
    );
    final pieces = [
      ...chapters.requireValue.values,
      ...sections.requireValue.values,
    ].fold<int>(0, (sum, cards) => sum + cards.length);
    final length = math.max(
      62.0,
      MediaQuery.textScalerOf(context).scale(18) * 2.35 + 20,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(23, 14, 23, 4),
          child: Text(
            widget.book.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: contentTextStyle(
              text: widget.book.title,
              fontSize: 30,
              color: colors.ink,
              fontWeight: FontWeight.w700,
              letterSpacing: .35,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
          child: Text(
            '${groups.length} 章  ·  ${rows.length - groups.length * 2} 节  ·  $pieces 个片段',
            style: TextStyle(color: colors.secondary, fontSize: 14),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, area) {
              // 固定行高和组间距，打开长目录时无需先创建屏外章节就可定位到当前节。
              const gap = 14.0;
              final offset = (current + .5) * length - area.maxHeight / 2;
              final max = math.max(0.0, rows.length * length - area.maxHeight);
              _scroll ??= ScrollController(
                initialScrollOffset: offset.clamp(0.0, max).toDouble(),
              );
              return ListView.builder(
                controller: _scroll,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: rows.length,
                itemExtent: length,
                itemBuilder: (context, i) {
                  final (chapter, section, add) = rows[i];
                  final count = section == null
                      ? chapters.requireValue[chapter.id]?.length
                      : sections.requireValue[section.id]?.length;
                  final heading = section == null && !add;
                  const corner = Radius.circular(18);
                  final shape = BorderRadius.vertical(
                    top: heading ? corner : Radius.zero,
                    bottom: add ? corner : Radius.zero,
                  );
                  return Container(
                    margin: EdgeInsets.only(bottom: add ? gap : 0),
                    decoration: BoxDecoration(
                      color: colors.paper,
                      borderRadius: shape,
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (!heading)
                          Positioned(
                            top: 0,
                            left: 48,
                            right: 0,
                            child: Divider(
                              height: .5,
                              thickness: .5,
                              color: colors.line,
                            ),
                          ),
                        if (add)
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            onPressed: () => _add(chapter),
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.add_circled,
                                  size: 20,
                                  color: colors.tint,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  '添加小节',
                                  style: TextStyle(
                                    color: colors.tint,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          _entry(
                            colors,
                            chapter,
                            section,
                            count ?? 0,
                            i == current,
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _entry(
    Folio colors,
    Chapter chapter,
    Section? section,
    int count,
    bool active,
  ) {
    final title = section?.title ?? chapter.title;
    final heading = section == null;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            selected: active,
            child: CupertinoButton(
              onPressed: () =>
                  Navigator.pop(context, (chapter.id, section?.id ?? 0)),
              padding: const EdgeInsets.only(left: 16),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    child: Icon(
                      active
                          ? CupertinoIcons.bookmark_fill
                          : heading
                          ? CupertinoIcons.book
                          : CupertinoIcons.doc_text,
                      size: heading ? 20 : 17,
                      color: active ? colors.tint : colors.secondary,
                    ),
                  ),
                  SizedBox(width: heading ? 12 : 24),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: heading ? 18 : 16,
                        height: 1.2,
                        fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
                        color: active ? colors.tint : colors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$count 段',
                    style: TextStyle(fontSize: 14, color: colors.secondary),
                  ),
                ],
              ),
            ),
          ),
        ),
        Tooltip(
          message: '改名 · $title',
          child: CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 48),
            onPressed: () => _rename(chapter, section),
            child: Icon(
              CupertinoIcons.pencil,
              size: 20,
              color: colors.secondary,
            ),
          ),
        ),
      ],
    );
  }
}
