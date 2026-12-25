import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' as d;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../section/card_editor_page.dart' show DraftEditorState;
import 'reel.dart';

const _sea = Color(0xff081828);
const _white = Color(0xfffff3d9);
const _honey = Color(0xffffd18b);
const _foam = Color(0xff87dcd9);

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
      backgroundColor: const Color(0xff10283b),
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          children: [
            const Text('借灵感', style: TextStyle(fontSize: 21, color: _honey)),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('点一句插入光标后，原件留在灵感里', style: TextStyle(color: _white)),
            ),
            Expanded(
              child: StreamBuilder<List<Inspiration>>(
                stream: pool,
                builder: (_, snapshot) {
                  if (snapshot.hasError) {
                    return const Center(
                      child: Text('未能读取灵感', style: TextStyle(color: _white)),
                    );
                  }
                  final items = snapshot.data;
                  if (items == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (items.isEmpty) {
                    return const Center(
                      child: Text('还没有收藏的灵感', style: TextStyle(color: _foam)),
                    );
                  }
                  return ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(
                      indent: 26,
                      endIndent: 26,
                      color: Colors.white12,
                    ),
                    itemBuilder: (_, i) => ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 5,
                      ),
                      title: Text(
                        items[i].content,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _white, height: 1.65),
                      ),
                      trailing: const Icon(
                        CupertinoIcons.plus,
                        size: 18,
                        color: _foam,
                      ),
                      onTap: () => Navigator.pop(sheet, items[i].content),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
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
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        backgroundColor: const Color(0xff112c40),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        title: const Text(
          '试写另一句',
          style: TextStyle(fontSize: 21, color: _honey),
        ),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              original,
              style: const TextStyle(color: _foam, height: 1.65, fontSize: 16),
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('平行句'),
              initialValue: original,
              autofocus: true,
              onChanged: (value) => variant = value,
              style: const TextStyle(fontSize: 18, height: 1.6, color: _white),
              minLines: 2,
              maxLines: 6,
              cursorColor: _honey,
              decoration: const InputDecoration(
                border: InputBorder.none,
                hintText: '另一种写法…',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('保留原句', style: TextStyle(color: _white)),
          ),
          TextButton(
            onPressed: () {
              if (variant.trim().isNotEmpty) Navigator.pop(context, variant);
            },
            child: const Text('采用', style: TextStyle(color: _honey)),
          ),
        ],
      ),
    );
    if (mounted && chosen != null && text == draft && chosen != original) {
      _replace(range, chosen);
    }
  }

  Widget _header() => Row(
    children: [
      IconButton(
        tooltip: '切换字号',
        onPressed: () => setState(
          () => _size = _size == 19
              ? 22
              : _size == 22
              ? 16
              : 19,
        ),
        icon: const Icon(
          CupertinoIcons.textformat_size,
          color: _white,
          size: 22,
        ),
      ),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 17,
                letterSpacing: 1,
                color: _white,
              ),
            ),
            ListenableBuilder(
              listenable: controller,
              builder: (_, _) {
                final status = saveFailed
                    ? '保存失败'
                    : draft.isEmpty && _id == null
                    ? '待落笔'
                    : !_hasText.hasMatch(draft)
                    ? '空白不覆盖原稿'
                    : draft == savedText
                    ? '已保存'
                    : '编辑中';
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${_rhythm.count} 字   ·   $status',
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.65,
                      color: _foam,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
      TextButton(
        onPressed: _done,
        child: const Text('完成', style: TextStyle(color: _honey, fontSize: 17)),
      ),
    ],
  );

  Widget _tools() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      Flexible(
        child: TextButton(
          onPressed: _borrow,
          child: const FittedBox(
            child: Text('借灵感', style: TextStyle(color: _honey, fontSize: 16)),
          ),
        ),
      ),
      IconButton(
        tooltip: '插入对白',
        icon: const Icon(CupertinoIcons.quote_bubble),
        onPressed: _quote,
      ),
      ValueListenableBuilder(
        valueListenable: _undo,
        builder: (_, state, _) => IconButton(
          tooltip: '撤销',
          icon: const Icon(CupertinoIcons.arrow_uturn_left),
          onPressed: state.canUndo ? _undo.undo : null,
        ),
      ),
      Flexible(
        child: TextButton(
          onPressed: _rhythm.lines.isEmpty ? null : _tryLine,
          style: TextButton.styleFrom(
            foregroundColor: _foam,
            disabledForegroundColor: Colors.white38,
          ),
          child: const FittedBox(
            child: Text('试写', style: TextStyle(fontSize: 16)),
          ),
        ),
      ),
      ListenableBuilder(
        listenable: editorFocus,
        builder: (_, _) => IconButton(
          tooltip: editorFocus.hasFocus ? '收起键盘' : '继续输入',
          icon: Icon(
            editorFocus.hasFocus
                ? CupertinoIcons.keyboard_chevron_compact_down
                : CupertinoIcons.keyboard,
          ),
          onPressed: editorFocus.hasFocus ? editorFocus.unfocus : _reveal,
        ),
      ),
    ],
  );

  Widget _wave() => ListenableBuilder(
    listenable: controller,
    builder: (_, _) {
      final lines = _rhythm.lines;
      final active = _rhythm.at(_selection.extentOffset);
      return Row(
        children: [
          SizedBox(
            width: 76,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                lines.isEmpty ? '句子节奏' : '${active + 1} / ${lines.length} 句',
                style: const TextStyle(color: _foam, fontSize: 14),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) {
                void jump(double x) {
                  if (lines.isEmpty || _rhythm.source != draft) return;
                  final p = (x / box.maxWidth * lines.length).floor().clamp(
                    0,
                    lines.length - 1,
                  );
                  if (_selection.extentOffset == lines[p].start &&
                      editorFocus.hasFocus) {
                    return;
                  }
                  controller.selection = TextSelection.collapsed(
                    offset: lines[p].start,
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
                      painter: _Wake(lines, active),
                      size: Size(box.maxWidth, 42),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 14),
        ],
      );
    },
  );

  Widget _editor(BoxConstraints box) => IgnorePointer(
    ignoring: _leaving,
    child: Column(
      children: [
        _header(),
        if (widget.previous != null && !saveFailed && box.maxHeight > 330)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 15, 24, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.previous!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xff9fb7c5),
                  height: 1.55,
                  fontSize: 16,
                  fontStyle: FontStyle.italic,
                ),
              ),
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
            cursorColor: _honey,
            style: TextStyle(
              color: _white,
              fontSize: _size,
              height: 1.93,
              letterSpacing: 0.5,
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              contentPadding: EdgeInsets.fromLTRB(24, 20, 24, 20),
              hintText: '写下一个画面…',
              hintStyle: TextStyle(color: Color(0xff91a7b5)),
            ),
          ),
        ),
        if (box.maxHeight > 170)
          TextFieldTapRegion(
            child: IconTheme(
              data: const IconThemeData(color: _white, size: 21),
              child: Column(
                children: [
                  if (box.maxHeight > (saveFailed ? 320 : 250)) _wave(),
                  _tools(),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return PopScope<int>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: _sea,
        body: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: Image(
                image: AssetImage(sceneAsset(widget.backdrop)),
                fit: BoxFit.cover,
                opacity: const AlwaysStoppedAnimation(0.15),
                excludeFromSemantics: true,
              ),
            ),
            Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: LayoutBuilder(builder: (_, box) => _editor(box)),
                  ),
                ),
              ),
            ),
          ],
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
  const _Wake(this.lines, this.active);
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
      paint.color = lines.isEmpty
          ? Colors.white24
          : i == active
          ? _honey
          : i < active
          ? _foam
          : Colors.white38;
      final length = lines.isEmpty ? 0 : lines[i].end - lines[i].start;
      final strength = math.min(11, math.sqrt(length) * 1.85);
      final y = 0.6 + strength * math.sin(math.pi * (pos - i));
      canvas.drawLine(Offset(x, center - y), Offset(x, center + y), paint);
    }
    if (lines.isNotEmpty) {
      canvas.drawCircle(Offset(current, 4), 2.5, paint..color = _honey);
    }
  }

  @override
  bool shouldRepaint(_Wake old) => old.active != active || old.lines != lines;
}
