import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../core/carpet_constants.dart';
import 'inspiration_card.dart' show kSectionParchment, kInk, kPine, kCardEdge;

/// 全局工具只在用户主动进入专注模式时隐去。
final writerFocusMode = ValueNotifier<bool>(false);

/// 主区与卡包共享纸页展开转场，减少动画时直接进入正文。
Route<void> cardEditorRoute(BuildContext context, Inspiration inspiration) =>
    _editorRoute(context, CardEditorPage(inspiration: inspiration));

Route<void> newSectionDraftRoute(BuildContext context, int sectionId) =>
    _editorRoute(context, CardEditorPage.inSection(sectionId: sectionId));

Route<void> _editorRoute(BuildContext context, CardEditorPage page) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return PageRouteBuilder<void>(
    transitionDuration: Duration(milliseconds: reduceMotion ? 0 : 280),
    reverseTransitionDuration: Duration(milliseconds: reduceMotion ? 0 : 220),
    pageBuilder: (_, _, _) => RepaintBoundary(child: page),
    transitionsBuilder: (_, animation, _, child) {
      final t = Curves.fastOutSlowIn.transform(animation.value);
      final remaining = 1 - t;
      return Opacity(
        opacity: t,
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..translateByDouble(0, 36 * remaining, 0, 1)
            ..rotateX(-0.08 * remaining),
          child: child,
        ),
      );
    },
  );
}

/// 已有灵感和新建小节手稿共用编辑器与自动保存逻辑。
class CardEditorPage extends ConsumerStatefulWidget {
  const CardEditorPage({super.key, required Inspiration this.inspiration})
    : sectionId = null;

  const CardEditorPage.inSection({super.key, required int this.sectionId})
    : inspiration = null;

  final Inspiration? inspiration;
  final int? sectionId;

  @override
  ConsumerState<CardEditorPage> createState() => _CardEditorPageState();
}

/// 正文和小节标题每次写完都重新读取输入，避免慢写覆盖新稿。
abstract class DraftEditorState<T extends ConsumerStatefulWidget>
    extends ConsumerState<T>
    with WidgetsBindingObserver {
  String get initialText;
  String get draft => controller.text;
  String get savedText => _saved;
  bool get saveFailed => _failed;
  Future<void> writeDraft(String text);

  late final controller = TextEditingController(text: initialText);
  final editorFocus = FocusNode();
  late String _saved = initialText;
  Future<bool>? _writing;
  Timer? _timer, _saveDeadline;
  bool _leaving = false;
  bool _removing = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    editorFocus.addListener(_saveOnFocusLoss);
  }

  void _saveOnFocusLoss() {
    if (!editorFocus.hasFocus) saveDraft();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) saveDraft();
  }

  void scheduleSave(String _) {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 700), saveDraft);
    // 连续打字时不重置最晚保存时间，避免整段正文一直留在输入框里。
    _saveDeadline ??= Timer(const Duration(seconds: 2), saveDraft);
  }

  void _cancelScheduledSave() {
    _timer?.cancel();
    _saveDeadline?.cancel();
    _saveDeadline = null;
  }

  Future<bool> saveDraft() {
    _cancelScheduledSave();
    if (_removing) return Future.value(false);
    return _writing ??= _flush().whenComplete(() => _writing = null);
  }

  Future<bool> _flush() async {
    while (mounted) {
      final text = draft;
      if (text == _saved || text.trim().isEmpty) {
        if (_failed) setState(() => _failed = false);
        return true;
      }
      try {
        await writeDraft(text);
        _saved = text;
      } catch (_) {
        if (mounted) setState(() => _failed = true);
        return false;
      }
    }
    return false;
  }

  Future<void> leave({Future<void> Function()? afterSave}) async {
    if (_leaving) return;
    _leaving = true;
    try {
      if (!await saveDraft() || !mounted) return;
      if (afterSave != null) {
        setState(() => _removing = true);
        try {
          await afterSave();
        } catch (_) {
          if (mounted) {
            setState(() => _removing = false);
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('放回失败，请重试')));
          }
          return;
        }
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      _leaving = false;
    }
  }

  Widget guardDraft(Widget child) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) leave();
    },
    child: child,
  );

  Widget get saveWarning => _failed
      ? TextButton(onPressed: saveDraft, child: const Text('保存失败，点此重试'))
      : const SizedBox.shrink();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelScheduledSave();
    editorFocus.dispose();
    controller.dispose();
    super.dispose();
  }
}

class _CardEditorPageState extends DraftEditorState<CardEditorPage> {
  late Inspiration? _card = widget.inspiration;
  late final _status = ValueNotifier<String>(_card == null ? '尚未落笔' : '已保存');
  late final _count = ValueNotifier<int>(_countText(initialText));
  static final _spaces = RegExp(r'\s+');
  int _countText(String text) => text.replaceAll(_spaces, '').characters.length;
  Timer? _countTimer;
  bool _focused = false;

  @override
  String get initialText => widget.inspiration?.content ?? '';

  @override
  void scheduleSave(String text) {
    super.scheduleSave(text);
    _countTimer?.cancel();
    // 输入法连续组字时只统计最后一次结果，移动光标不重复遍历全文。
    _countTimer = Timer(const Duration(milliseconds: 140), () {
      _count.value = _countText(draft);
    });
    _status.value = text.trim().isEmpty
        ? (_card == null ? '尚未落笔' : '空白不覆盖原稿')
        : text == savedText && _writing == null
        ? '已保存'
        : '编辑中';
  }

  @override
  Future<void> writeDraft(String text) async {
    _status.value = '保存中';
    final notes = ref.read(inspirationRepositoryProvider);
    final card = _card;
    if (card == null) {
      // 首次非空才建卡。若该小节刚被删除，事务回滚，不遗留半张灵感。
      final sectionId = widget.sectionId!;
      _card = await ref.read(appDatabaseProvider).transaction(() async {
        final created = await notes.addInspiration(text);
        await notes.assignToSection(created.id, sectionId);
        return created.copyWith(sectionId: Value(sectionId));
      });
      if (mounted) setState(() {});
    } else {
      await notes.updateContent(card.id, text, expectedContent: savedText);
    }
    if (mounted) {
      _status.value = draft == text
          ? '已保存'
          : draft.trim().isEmpty
          ? '空白不覆盖原稿'
          : '编辑中';
    }
  }

  @override
  void dispose() {
    _countTimer?.cancel();
    _status.dispose();
    _count.dispose();
    if (_focused) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => writerFocusMode.value = false,
      );
    }
    super.dispose();
  }

  // 原卡被删除、被其他窗口改写或持续写入失败时，允许保留独立副本。
  Future<void> _saveCopy() async {
    if (_leaving || draft.trim().isEmpty) return;
    _leaving = true;
    _cancelScheduledSave();
    setState(() => _removing = true);
    try {
      await _writing;
      if (!mounted) return;
      await ref.read(inspirationRepositoryProvider).addInspiration(draft);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('另存失败，正文仍保留在这里')));
      }
    } finally {
      _leaving = false;
      if (mounted) setState(() => _removing = false);
    }
  }

  Future<void> _removeFromSection() async {
    final card = _card!;
    final source = card.chapterId == null ? '这一节' : '这一章';
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text('把这张卡放回灵感卷轴？', style: _s(weight: FontWeight.w600)),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('卡片会从$source移到灵感卷轴顶部，正文会保留。', style: _s(size: 13)),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('取消', style: _s()),
          ),
          CupertinoDialogAction(
            key: const Key('放回魔毯确认按钮'),
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              '放回卷轴',
              style: _s(color: CupertinoColors.destructiveRed),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await leave(
      afterSave: () => ref
          .read(inspirationRepositoryProvider)
          .removeFromSection(card.id, from: card),
    );
  }

  TextStyle _s({double size = 17, FontWeight? weight, Color? color}) =>
      TextStyle(
        fontFamily: appFontFamily,
        fontFamilyFallback: brandFallback,
        fontSize: size,
        fontWeight: weight,
        color: color,
      );

  Future<void> _chooseLayout() async {
    final current = ref.read(_layoutProvider);
    final choice = await showModalBottomSheet<_Layout>(
      context: context,
      backgroundColor: kSectionParchment,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '正文排版',
                style: _s(weight: FontWeight.w600, color: kInk),
              ),
              for (final layout in _Layout.values)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 28),
                  title: Text(
                    layout.name,
                    style: _s(size: layout.size, color: kPine),
                  ),
                  trailing: current == layout
                      ? const Icon(CupertinoIcons.check_mark, color: kPine)
                      : null,
                  onTap: () => Navigator.pop(context, layout),
                ),
            ],
          ),
        ),
      ),
    );
    if (mounted && choice != null) {
      ref.read(_layoutProvider.notifier).choose(choice);
    }
  }

  Widget _header() => SizedBox(
    height: MediaQuery.textScalerOf(context).scale(44).clamp(54, 84),
    child: Row(
      children: [
        IconButton(
          key: const Key('编辑器返回'),
          tooltip: '返回',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(CupertinoIcons.back, color: kPine, size: 22),
        ),
        Expanded(
          child: _focused
              ? const SizedBox.shrink()
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.sectionId != null || _card?.sectionId != null
                            ? '小节手稿'
                            : '灵感全文',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _s(weight: FontWeight.w600, color: kInk),
                      ),
                      if (!_failed)
                        ValueListenableBuilder<String>(
                          valueListenable: _status,
                          builder: (_, value, _) => Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _s(size: 12, color: kPine),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        if (!_focused && (_card?.chapterId != null || _card?.sectionId != null))
          IconButton(
            key: const Key('放回魔毯按钮'),
            tooltip: '放回卷轴',
            onPressed: _leaving ? null : _removeFromSection,
            icon: const Icon(
              CupertinoIcons.tray_arrow_up,
              color: kPine,
              size: 20,
            ),
          ),
        if (!_focused) const SizedBox(width: kCollapsedScrollWidth + 16),
        if (_focused) _focusButton(),
      ],
    ),
  );

  Widget _focusButton() => IconButton(
    tooltip: _focused ? '退出专注' : '专注写作',
    onPressed: () {
      setState(() => _focused = !_focused);
      writerFocusMode.value = _focused;
    },
    icon: Icon(
      _focused ? CupertinoIcons.fullscreen_exit : CupertinoIcons.fullscreen,
      color: kPine,
      size: 21,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final layout = ref.watch(_layoutProvider);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return guardDraft(
      Scaffold(
        backgroundColor: kSectionParchment,
        body: SafeArea(
          child: Column(
            children: [
              _header(),
              if (_failed)
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    saveWarning,
                    TextButton(
                      onPressed: _leaving ? null : _saveCopy,
                      child: const Text('另存到卷轴并返回'),
                    ),
                  ],
                ),
              if (!_focused)
                const Divider(
                  indent: 24,
                  endIndent: 24,
                  color: kCardEdge,
                  height: 1,
                ),
              Expanded(
                key: const Key('正文书页'),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: TextField(
                      key: const Key('全文编辑框'),
                      autofillHints: null,
                      autofocus: widget.sectionId != null,
                      readOnly: _removing,
                      controller: controller,
                      onChanged: scheduleSave,
                      focusNode: editorFocus,
                      maxLines: null,
                      expands: true,
                      keyboardType: TextInputType.multiline,
                      textAlignVertical: TextAlignVertical.top,
                      cursorColor: kPine,
                      style: _s(
                        size: layout.size,
                        color: kInk,
                      ).copyWith(height: layout.height, letterSpacing: 0.5),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.fromLTRB(24, 18, 24, 22),
                        hintText: '写下第一句…',
                        hintStyle: TextStyle(
                          fontFamily: appFontFamily,
                          fontFamilyFallback: brandFallback,
                          color: Color(0x803A2A18),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!_focused && !_failed)
                TextFieldTapRegion(
                  child: Padding(
                    // 两边都给可切换左右手的速记笔留出空间。
                    padding: EdgeInsets.symmetric(
                      horizontal: keyboard ? 16 : 80,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: ValueListenableBuilder<int>(
                            valueListenable: _count,
                            builder: (_, count, _) => FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '$count 字',
                                style: _s(size: 14, color: kPine),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: '正文排版',
                          onPressed: _chooseLayout,
                          icon: const Icon(
                            CupertinoIcons.textformat_size,
                            color: kPine,
                            size: 21,
                          ),
                        ),
                        _focusButton(),
                        if (keyboard)
                          IconButton(
                            tooltip: '收起键盘',
                            onPressed: editorFocus.unfocus,
                            icon: const Icon(
                              CupertinoIcons.keyboard_chevron_compact_down,
                              color: kPine,
                              size: 22,
                            ),
                          ),
                      ],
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

enum _Layout {
  small('紧凑', 16, 1.65),
  regular('标准', 18, 1.85),
  large('舒展', 21, 2);

  const _Layout(this.name, this.size, this.height);
  final String name;
  final double size;
  final double height;
}

// 同一次创作中切换卡片，沿用刚选择的排版。
final _layoutProvider = NotifierProvider<_LayoutChoice, _Layout>(
  _LayoutChoice.new,
);

class _LayoutChoice extends Notifier<_Layout> {
  @override
  _Layout build() => _Layout.regular;
  void choose(_Layout layout) => state = layout;
}
