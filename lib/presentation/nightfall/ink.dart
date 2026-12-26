import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' as d;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../section/card_editor_page.dart' show DraftEditorState;
import 'palette.dart';

class NightInk extends ConsumerStatefulWidget {
  const NightInk({
    super.key,
    required this.title,
    required this.chapterId,
    this.sectionId,
    this.card,
    this.backdrop = 0,
    this.previous,
  });

  final String title;
  final int chapterId;
  final int? sectionId;
  final Inspiration? card;
  final int backdrop;
  final String? previous;

  @override
  ConsumerState<NightInk> createState() => _NightInkState();
}

// 沿用原稿的串行保存、连续输入截止时间、失焦及退后台保存。
class _NightInkState extends DraftEditorState<NightInk> {
  @override
  String get initialText => widget.card?.content ?? '';
  late int? _id = widget.card?.id;
  static final _hasText = RegExp(r'\S');
  late _Rhythm _rhythm = _Rhythm(initialText);
  final _undo = UndoHistoryController();
  Timer? _pause;
  bool _leaving = false;
  bool _copying = false;
  double _size = 19;

  @override
  void scheduleSave(String text) {
    super.scheduleSave(text);
    // 只在输入稍停时扫描全文，移动光标只查已记录的句界。
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 160), () {
      setState(() => _rhythm = _Rhythm(draft));
    });
  }

  @override
  Future<void> writeDraft(String text) async {
    final db = ref.read(appDatabaseProvider);
    final repo = ref.read(inspirationRepositoryProvider);
    final id = _id;
    final table = db.inspirations;
    final section = widget.sectionId;
    final chapter = section == null ? widget.chapterId : null;
    _id = await db.transaction(() async {
      if (id != null) {
        final row =
            await (db.selectOnly(table)
                  ..addColumns([table.chapterId, table.sectionId])
                  ..where(table.id.equals(id)))
                .getSingle();
        if (row.read(table.chapterId) != chapter ||
            row.read(table.sectionId) != section) {
          throw StateError('稿件已移到别处');
        }
        await repo.updateContent(id, text, expectedContent: savedText);
        return id;
      }
      // 拖入灵感时原版会置顶，直接续写应接在本章或本节最后。
      final last = table.cardOrder.max();
      final query = db.selectOnly(table)
        ..addColumns([last])
        ..where(
          section == null
              ? table.chapterId.equals(widget.chapterId)
              : table.sectionId.equals(section),
        );
      final order = (await query.getSingle()).read(last) ?? -1;
      final now = DateTime.now();
      return db
          .into(table)
          .insert(
            InspirationsCompanion.insert(
              content: text,
              chapterId: d.Value(chapter),
              sectionId: d.Value(section),
              createdAt: now,
              updatedAt: now,
              cardOrder: order + 1,
            ),
          );
    });
    if (mounted) setState(() {});
  }

  @override
  Future<bool> saveDraft() =>
      _copying ? Future.value(false) : super.saveDraft();

  Future<void> _done({bool copy = false}) async {
    if (_leaving) return;
    setState(() {
      _leaving = true;
      _copying = copy;
    });
    try {
      if (copy) {
        if (draft.trim().isEmpty) return;
        await ref.read(inspirationRepositoryProvider).addInspiration(draft);
      } else if (!await saveDraft()) {
        return;
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop<int>(context, copy ? null : _id);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('未能另存，原文仍在这里')));
      }
    } finally {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        setState(() {
          _copying = false;
          _leaving = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _pause?.cancel();
    _undo.dispose();
    super.dispose();
  }

  TextSelection get _selection => controller.selection.isValid
      ? controller.selection
      : TextSelection.collapsed(offset: draft.length);

  void _reveal() {
    editorFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && editorFocus.hasFocus) {
        editorFocus.context
            ?.findAncestorStateOfType<EditableTextState>()
            ?.bringIntoView(_selection.extent);
      }
    });
  }

  void _replace(TextRange range, String words, {int behind = 0}) {
    controller.value = TextEditingValue(
      text: draft.replaceRange(range.start, range.end, words),
      selection: TextSelection.collapsed(
        offset: range.start + words.length - behind,
      ),
    );
    scheduleSave(draft);
    _reveal();
  }

  void _quote() {
    final selection = _selection;
    _replace(
      selection,
      '“${selection.textInside(draft)}”',
      behind: selection.isCollapsed ? 1 : 0,
    );
  }

  Future<void> _borrow() async {
    final before = draft;
    final position = _selection.end;
    final pool = ref.read(inspirationRepositoryProvider).watchPool();
    final pick = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Folio.of(context).paper,
      showDragHandle: true,
      builder: (sheet) {
        final p = Folio.of(sheet);
        return SafeArea(
          top: false,
          child: FractionallySizedBox(
            heightFactor: .64,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(23, 0, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '借灵感',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                      ),
                      _icon(
                        '关闭',
                        CupertinoIcons.xmark_circle_fill,
                        () => Navigator.pop(sheet),
                        color: p.secondary,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(23, 0, 12, 16),
                  child: Text(
                    '插入光标处，原件保留。',
                    style: TextStyle(color: p.secondary, fontSize: 14),
                  ),
                ),
                Expanded(
                  child: StreamBuilder<List<Inspiration>>(
                    stream: pool,
                    builder: (_, snapshot) {
                      if (snapshot.hasError) {
                        return Center(
                          child: Text(
                            '暂时无法读取灵感',
                            style: TextStyle(color: p.secondary),
                          ),
                        );
                      }
                      final items = snapshot.data;
                      if (items == null) {
                        return const Center(
                          child: CupertinoActivityIndicator(),
                        );
                      }
                      if (items.isEmpty) {
                        return Center(
                          child: Text(
                            '还没有灵感',
                            style: TextStyle(color: p.secondary),
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => Divider(
                          indent: 23,
                          color: p.line,
                          thickness: .5,
                          height: 1,
                        ),
                        itemBuilder: (_, i) => CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 23,
                            vertical: 16,
                          ),
                          onPressed: () =>
                              Navigator.pop(sheet, items[i].content),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  items[i].content,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: _prose(17, p.ink),
                                ),
                              ),
                              const SizedBox(width: 18),
                              Icon(
                                CupertinoIcons.add_circled,
                                size: 23,
                                color: p.tint,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (mounted && pick != null) {
      _replace(
        TextRange.collapsed(before == draft ? position : _selection.end),
        pick,
      );
    }
  }

  Future<void> _tryLine() async {
    final text = draft;
    final beat = _rhythm.source == text ? _rhythm : _Rhythm(text);
    if (beat.lines.isEmpty) return;
    final range = beat.lines[beat.at(_selection.extentOffset)];
    final original = range.textInside(text);
    var variant = original;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Folio.of(context).paper,
      showDragHandle: false,
      builder: (sheet) {
        final p = Folio.of(sheet);
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheet).bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 14, 8),
                  child: Row(
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.pop(sheet),
                        child: Text(
                          '保留原句',
                          style: TextStyle(fontSize: 16, color: p.tint),
                        ),
                      ),
                      const Spacer(),
                      _action('采用', () {
                        if (variant.trim().isNotEmpty) {
                          Navigator.pop(sheet, variant);
                        }
                      }),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(23, 5, 23, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '原句',
                          style: TextStyle(
                            color: p.secondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(original, style: _prose(17, p.secondary)),
                        Divider(height: 30, thickness: .5, color: p.line),
                        Text(
                          '试写',
                          style: TextStyle(
                            color: p.tint,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextFormField(
                          key: const Key('平行句'),
                          initialValue: original,
                          autofocus: true,
                          onChanged: (value) => variant = value,
                          style: _prose(19, p.ink),
                          minLines: 2,
                          maxLines: null,
                          cursorColor: p.tint,
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.only(top: 6),
                            hintText: '另一种写法',
                            hintStyle: TextStyle(color: p.secondary),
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
      },
    );
    if (mounted && chosen != null && text == draft && chosen != original) {
      _replace(range, chosen);
    }
  }

  TextStyle _prose(double size, Color color) => TextStyle(
    fontFamily: appFontFamily,
    fontFamilyFallback: brandFallback,
    fontSize: size,
    color: color,
    height: 1.78,
    letterSpacing: .2,
  );

  Widget _icon(
    String label,
    IconData symbol,
    VoidCallback? tap, {
    Color? color,
  }) {
    final p = Folio.of(context);
    return Tooltip(
      message: label,
      child: CupertinoButton(
        minimumSize: const Size.square(44),
        padding: EdgeInsets.zero,
        onPressed: tap,
        child: Icon(
          symbol,
          size: 21,
          color: tap == null
              ? p.secondary.withValues(alpha: .38)
              : color ?? p.ink,
        ),
      ),
    );
  }

  Widget _action(String label, VoidCallback tap) => CupertinoButton(
    minimumSize: const Size(64, 44),
    padding: EdgeInsets.zero,
    onPressed: tap,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Folio.of(context).tint,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Folio.of(context).dark ? Colors.black : Colors.white,
          ),
        ),
      ),
    ),
  );

  Widget _header() {
    final p = Folio.of(context);
    return TextFieldTapRegion(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 16, 4),
        child: Row(
          children: [
            _icon(
              '切换字号',
              CupertinoIcons.textformat_size,
              () => setState(
                () => _size = _size == 19
                    ? 22
                    : _size == 22
                    ? 16
                    : 19,
              ),
            ),
            const Spacer(),
            ValueListenableBuilder(
              valueListenable: _undo,
              builder: (_, state, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _icon(
                    '撤销',
                    CupertinoIcons.arrow_uturn_left,
                    state.canUndo ? _undo.undo : null,
                    color: p.ink,
                  ),
                  _icon(
                    '重做',
                    CupertinoIcons.arrow_uturn_right,
                    state.canRedo ? _undo.redo : null,
                    color: p.ink,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 9),
            _action('完成', _done),
          ],
        ),
      ),
    );
  }

  Widget _title(bool compact) {
    final p = Folio.of(context);
    final heading = Text(
      widget.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: compact ? 19 : 31,
        height: 1.25,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
    );
    final info = ListenableBuilder(
      listenable: controller,
      builder: (_, _) {
        final status = saveFailed
            ? '保存失败'
            : draft.isEmpty && _id == null
            ? ''
            : !_hasText.hasMatch(draft)
            ? '空白不覆盖原稿'
            : draft == savedText
            ? '已保存'
            : '编辑中';
        return Text(
          ['${_rhythm.count} 字', if (status.isNotEmpty) status].join('  ·  '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            color: saveFailed
                ? CupertinoColors.systemRed.resolveFrom(context)
                : p.secondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      },
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(23, compact ? 2 : 14, 23, compact ? 0 : 8),
      child: compact
          ? Row(
              children: [
                Expanded(child: heading),
                const SizedBox(width: 10),
                Flexible(child: info),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [heading, const SizedBox(height: 6), info],
            ),
    );
  }

  Widget _tools() {
    final p = Folio.of(context);
    Widget button(String name, IconData icon, VoidCallback? tap) {
      final color = tap == null ? p.secondary.withValues(alpha: .48) : p.ink;
      return Expanded(
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          onPressed: tap,
          minimumSize: const Size.square(44),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Icon(icon, color: color, size: 19),
                const SizedBox(width: 6),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 3, 14, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.paper,
          border: Border.all(width: .5, color: p.line),
          borderRadius: BorderRadius.circular(30),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.dark ? .18 : .075),
              blurRadius: 18,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 9),
          child: Row(
            children: [
              button('借灵感', CupertinoIcons.lightbulb, _borrow),
              _icon('插入对白', CupertinoIcons.quote_bubble, _quote),
              button(
                '试写',
                CupertinoIcons.pencil_ellipsis_rectangle,
                _rhythm.lines.isEmpty ? null : _tryLine,
              ),
              Container(width: .5, height: 20, color: p.line),
              const SizedBox(width: 3),
              ListenableBuilder(
                listenable: editorFocus,
                builder: (_, _) => _icon(
                  editorFocus.hasFocus ? '收起键盘' : '继续输入',
                  editorFocus.hasFocus
                      ? CupertinoIcons.keyboard_chevron_compact_down
                      : CupertinoIcons.keyboard,
                  editorFocus.hasFocus ? editorFocus.unfocus : _reveal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wave() => ListenableBuilder(
    listenable: controller,
    builder: (_, _) {
      final p = Folio.of(context);
      final lines = _rhythm.lines;
      final active = _rhythm.at(_selection.extentOffset);
      return Row(
        children: [
          SizedBox(
            width: 84,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                lines.isEmpty ? '句子节奏' : '${active + 1} / ${lines.length} 句',
                style: TextStyle(
                  color: p.secondary,
                  fontSize: 13,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) {
                void jump(double x) {
                  if (lines.isEmpty || _rhythm.source != draft) return;
                  final index = (x / box.maxWidth * lines.length).floor().clamp(
                    0,
                    lines.length - 1,
                  );
                  if (_selection.extentOffset == lines[index].start &&
                      editorFocus.hasFocus) {
                    return;
                  }
                  controller.selection = TextSelection.collapsed(
                    offset: lines[index].start,
                  );
                  _reveal();
                }

                return Semantics(
                  label: '拖动波形定位句子',
                  child: GestureDetector(
                    key: const Key('句子波形'),
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => jump(d.localPosition.dx),
                    onHorizontalDragUpdate: (d) => jump(d.localPosition.dx),
                    child: CustomPaint(
                      painter: _Wake(lines, active, p),
                      size: Size(box.maxWidth, 40),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 23),
        ],
      );
    },
  );

  Widget _editor(BoxConstraints box) {
    final p = Folio.of(context);
    final height = box.maxHeight;
    final compact = height < 420;
    return IgnorePointer(
      ignoring: _leaving,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          if (height > 180) _title(compact),
          if (widget.previous != null && !saveFailed && height > 390)
            Container(
              margin: const EdgeInsets.fromLTRB(23, 10, 23, 0),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: p.line, width: 2)),
              ),
              child: Text(
                widget.previous!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _prose(16, p.secondary),
              ),
            ),
          if (saveFailed)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(onPressed: saveDraft, child: const Text('重试保存')),
                TextButton(
                  onPressed: () => _done(copy: true),
                  child: const Text('另存灵感'),
                ),
              ],
            ),
          Expanded(
            child: TextField(
              key: const Key('夜航正文'),
              autofocus: _id == null,
              controller: controller,
              focusNode: editorFocus,
              undoController: _undo,
              onChanged: scheduleSave,
              readOnly: _leaving,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              keyboardType: TextInputType.multiline,
              keyboardAppearance: Theme.of(context).brightness,
              cursorColor: p.tint,
              style: _prose(_size, p.ink),
              decoration: InputDecoration(
                border: InputBorder.none,
                contentPadding: EdgeInsets.fromLTRB(
                  23,
                  compact ? 8 : 14,
                  23,
                  12,
                ),
                hintText: widget.previous == null ? '写下第一句…' : '接着写…',
                hintStyle: _prose(_size, p.secondary),
              ),
            ),
          ),
          if (height > 190)
            TextFieldTapRegion(
              child: Column(
                children: [
                  if (_rhythm.lines.isNotEmpty &&
                      height > (saveFailed ? 330 : 250))
                    _wave(),
                  _tools(),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<int>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: Scaffold(
        backgroundColor: Folio.of(context).paper,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 740),
              child: LayoutBuilder(builder: (_, box) => _editor(box)),
            ),
          ),
        ),
      ),
    );
  }
}

// 保留原文的 UTF-16 下标，试写只替换句内文字，不吞并缩进、空格和换行。
class _Rhythm {
  _Rhythm(this.source) {
    var start = 0;
    void collect(int end) {
      final part = source.substring(start, end);
      final trimmed = part.trim();
      if (trimmed.isNotEmpty) {
        final offset = start + part.length - part.trimLeft().length;
        lines.add(TextRange(start: offset, end: offset + trimmed.length));
      }
      start = end;
    }

    for (final match in _breaks.allMatches(source)) {
      collect(match.end);
    }
    collect(source.length);
  }

  final String source;
  static final _breaks = RegExp(r'''(?:[。！？!?…]+|\.+(?=\s|$))[」』’”"）)]*|\n''');
  final lines = <TextRange>[];
  late final int count = source
      .replaceAll(RegExp(r'\s+'), '')
      .characters
      .length;

  int at(int offset) {
    int low = 0, high = lines.length;
    while (low + 1 < high) {
      final mid = (low + high) ~/ 2;
      if (lines[mid].start <= offset) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return low;
  }
}

class _Wake extends CustomPainter {
  const _Wake(this.lines, this.active, this.palette);
  final Folio palette;
  final List<TextRange> lines;
  final int active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.height / 2;
    final paint = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final scale = math.max(1, lines.length);
    final current = (active + 0.5) / scale * size.width;
    for (double x = 2; x < size.width; x += 4) {
      final pos = x / size.width * scale;
      final i = pos.floor();
      paint.color = i == active
          ? palette.tint
          : palette.secondary.withValues(alpha: i < active ? .65 : .32);
      final length = lines.isEmpty ? 0 : lines[i].end - lines[i].start;
      final strength = math.min(8, math.sqrt(length) * 1.65);
      final y = 0.6 + strength * math.sin(math.pi * (pos - i));
      canvas.drawLine(Offset(x, center - y), Offset(x, center + y), paint);
    }
    if (lines.isNotEmpty) {
      canvas.drawCircle(Offset(current, 5), 2, paint..color = palette.tint);
    }
  }

  @override
  bool shouldRepaint(_Wake old) =>
      old.active != active ||
      old.lines != lines ||
      old.palette.dark != palette.dark;
}
