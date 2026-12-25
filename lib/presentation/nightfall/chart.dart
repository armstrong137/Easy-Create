import 'dart:math' as math;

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

const _sky = Color(0xff081828);
const _gold = Color(0xffffd18b);
const _foam = Color(0xff87dcd9);
const _paper = Color(0xfffff3d9);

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
    showDialog<void>(
      context: context,
      builder: (dialog) => TitleSaveDialog(
        initial: initial,
        write: (title) => section == null
            ? repo.renameChapter(chapter.id, title, expectedTitle: initial)
            : repo.renameSection(section.id, title, expectedTitle: initial),
        builder: (controller, submit, error) => AlertDialog(
          scrollable: true,
          backgroundColor: const Color(0xff102a3b),
          title: Text(
            section == null ? '章节改名' : '小节改名',
            style: const TextStyle(color: _paper),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            enabled: submit != null,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => submit?.call(),
            style: const TextStyle(color: _paper),
            decoration: InputDecoration(errorText: error, errorMaxLines: 3),
          ),
          actions: [
            TextButton(
              onPressed: submit == null ? null : () => Navigator.pop(dialog),
              child: const Text('取消'),
            ),
            FilledButton(onPressed: submit, child: const Text('保存')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<(int, int)>(
      canPop: !_creating,
      child: AbsorbPointer(
        absorbing: _creating,
        child: Scaffold(
          backgroundColor: _sky,
          resizeToAvoidBottomInset: false,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const BackButton(color: _paper),
                        Expanded(
                          child: Text(
                            widget.book.title,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: contentTextStyle(
                              text: widget.book.title,
                              color: _paper,
                              fontSize: 21,
                            ),
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    Expanded(child: _chart()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
                      child: FilledButton.icon(
                        onPressed: () => _add(),
                        style: FilledButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: _sky,
                          minimumSize: const Size.fromHeight(52),
                        ),
                        icon: const Icon(Icons.add_rounded),
                        label: Text(
                          _creating ? '正在添加' : '添加新章',
                          style: const TextStyle(
                            fontSize: 17,
                            letterSpacing: 2,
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

  Widget _chart() {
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
      return const Center(child: CircularProgressIndicator());
    }
    final groups = outline.requireValue;
    if (groups.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sailing_outlined, size: 52, color: _gold),
            SizedBox(height: 16),
            Text('从引子开启第一段航程', style: TextStyle(color: _paper, fontSize: 18)),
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
      56.0,
      MediaQuery.textScalerOf(context).scale(20) * 2.3 + 12,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 18),
          child: Text(
            '${groups.length} 章   ·   ${rows.length - groups.length * 2} 节   ·   $pieces 个片段',
            style: const TextStyle(
              color: _foam,
              fontSize: 15,
              letterSpacing: 1,
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, area) {
              final offset = (current + .5) * length - area.maxHeight / 2;
              final max = math.max(0.0, rows.length * length - area.maxHeight);
              _scroll ??= ScrollController(
                initialScrollOffset: offset.clamp(0.0, max).toDouble(),
              );
              return ListView.builder(
                controller: _scroll,
                itemExtent: length,
                itemCount: rows.length,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemBuilder: (context, i) {
                  final (chapter, section, add) = rows[i];
                  final active = i == current;
                  final title = section?.title ?? chapter.title;
                  final cards = section == null
                      ? chapters.requireValue[chapter.id]
                      : sections.requireValue[section.id];
                  return Material(
                    color: active
                        ? const Color(0xff153441)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            selected: active,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: add
                                  ? () => _add(chapter)
                                  : () => Navigator.pop(context, (
                                      chapter.id,
                                      section?.id ?? 0,
                                    )),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: section == null && !add ? 52 : 76,
                                    height: double.infinity,
                                    child: CustomPaint(
                                      painter: _RouteMark(
                                        chapter: section == null && !add,
                                        active: active,
                                        first: i == 0,
                                        last: i == rows.length - 1,
                                        add: add,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: add
                                        ? const Text(
                                            '添加小节',
                                            style: TextStyle(
                                              color: _foam,
                                              fontSize: 15,
                                            ),
                                          )
                                        : Text(
                                            title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: contentTextStyle(
                                              text: title,
                                              fontSize: section == null
                                                  ? 20
                                                  : 17,
                                              color: active ? _gold : _paper,
                                            ),
                                          ),
                                  ),
                                  if (!add)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: Text(
                                        '${cards?.length ?? 0} 段',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: active
                                              ? _gold
                                              : const Color(0xffa7bbc6),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (!add)
                          IconButton(
                            tooltip: '改名 · $title',
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 17,
                              color: Color(0xffa7bbc6),
                            ),
                            onPressed: () => _rename(chapter, section),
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
}

class _RouteMark extends CustomPainter {
  const _RouteMark({
    required this.chapter,
    required this.active,
    required this.first,
    required this.last,
    required this.add,
  });
  final bool chapter, active, first, last, add;
  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final pen = Paint()
      ..color = const Color(0x5570c5c3)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(26, first ? y : 0),
      Offset(26, last ? y : size.height),
      pen,
    );
    if (!chapter) {
      canvas.drawPath(
        Path()
          ..moveTo(26, y - 11)
          ..quadraticBezierTo(26, y, 37, y)
          ..lineTo(48, y),
        pen..style = PaintingStyle.stroke,
      );
    }
    final center = Offset(chapter ? 26 : 55, y);
    pen.color = active || chapter ? _gold : _foam;
    if (add) {
      pen.strokeWidth = 1.6;
      canvas.drawLine(
        center - const Offset(6, 0),
        center + const Offset(6, 0),
        pen,
      );
      canvas.drawLine(
        center - const Offset(0, 6),
        center + const Offset(0, 6),
        pen,
      );
      return;
    }
    if (active) {
      canvas.drawCircle(center, 14, Paint()..color = const Color(0x33ffd18b));
    }
    if (chapter || active) {
      canvas.drawCircle(center, 9, pen..style = PaintingStyle.stroke);
    }
    canvas.drawCircle(
      center,
      active ? 5 : 3.5,
      pen..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_RouteMark old) =>
      chapter != old.chapter ||
      active != old.active ||
      first != old.first ||
      last != old.last ||
      add != old.add;
}
