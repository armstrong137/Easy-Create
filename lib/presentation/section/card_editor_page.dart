import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../../core/carpet_constants.dart';
import 'inspiration_card.dart' show kSectionParchment, kInk;

/// 主区与卡包共享纸页展开转场，减少动画时直接进入正文。
Route<void> cardEditorRoute(BuildContext context, Inspiration inspiration) {
  final reduceMotion = MediaQuery.disableAnimationsOf(context);
  return PageRouteBuilder<void>(
    transitionDuration: Duration(milliseconds: reduceMotion ? 0 : 380),
    reverseTransitionDuration: Duration(milliseconds: reduceMotion ? 0 : 280),
    pageBuilder: (_, _, _) => CardEditorPage(inspiration: inspiration),
    transitionsBuilder: (_, animation, _, child) {
      final progress = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return AnimatedBuilder(
        animation: progress,
        child: child,
        builder: (_, page) {
          final remaining = 1 - progress.value;
          return FadeTransition(
            opacity: progress,
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..translateByDouble(0, 36 * remaining, 0, 1)
                ..rotateX(-0.08 * remaining),
              child: page,
            ),
          );
        },
      );
    },
  );
}

/// 全文编辑器：点开单卡查看/编辑全文，无字数上限（可写完整小说）
///
/// 长文本策略：单 TextField maxLines:null + expands 即可支撑数万字
/// （Flutter 文本编辑惰性绘制，仅渲染可视行）。
/// 保存：停笔、失焦、切后台及返回时自动保存（写作类 App 惯例，不设显式保存按钮）。
/// 视觉（2026-07-04）：羊皮纸暖调 + iOS 极简头部（替代 Material AppBar）。
class CardEditorPage extends ConsumerStatefulWidget {
  const CardEditorPage({super.key, required this.inspiration});

  final Inspiration inspiration;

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
  @override
  String get initialText => widget.inspiration.content;

  @override
  Future<void> writeDraft(String text) => ref
      .read(inspirationRepositoryProvider)
      .updateContent(widget.inspiration.id, text, expectedContent: _saved);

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
    final source = widget.inspiration.chapterId == null ? '这一节' : '这一章';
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
          .removeFromSection(widget.inspiration.id, from: widget.inspiration),
    );
  }

  TextStyle _s({double size = 17, FontWeight? weight, Color? color}) =>
      TextStyle(
        fontFamily: 'LXGWWenKai',
        fontSize: size,
        fontWeight: weight,
        color: color,
      );

  @override
  Widget build(BuildContext context) {
    return guardDraft(
      Scaffold(
        backgroundColor: kSectionParchment,
        body: Column(
          children: [
            // iOS 极简头部：返回 + 标题 + 放回魔毯
            SafeArea(
              bottom: false,
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    GestureDetector(
                      key: const Key('编辑器返回'),
                      behavior: HitTestBehavior.translucent,
                      onTap: () => Navigator.of(context).maybePop(),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14),
                        child: Icon(CupertinoIcons.back, color: kInk, size: 26),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '灵感全文',
                        textAlign: TextAlign.center,
                        style: _s(
                          size: 17,
                          weight: FontWeight.w600,
                          color: kInk,
                        ),
                      ),
                    ),
                    if (widget.inspiration.sectionId != null ||
                        widget.inspiration.chapterId != null)
                      GestureDetector(
                        key: const Key('放回魔毯按钮'),
                        behavior: HitTestBehavior.translucent,
                        onTap: _leaving ? null : _removeFromSection,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Icon(
                            CupertinoIcons.tray_arrow_up,
                            color: kInk,
                            size: 24,
                          ),
                        ),
                      ),
                    // 为全局折叠卷轴留位，避免盖住放回操作。
                    const SizedBox(width: kCollapsedScrollWidth + 16),
                  ],
                ),
              ),
            ),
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
            Expanded(
              child: TextField(
                key: const Key('全文编辑框'),
                readOnly: _removing,
                controller: controller,
                onChanged: scheduleSave,
                focusNode: editorFocus,
                maxLines: null, // 无上限
                expands: true,
                keyboardType: TextInputType.multiline,
                textAlignVertical: TextAlignVertical.top,
                cursorColor: kInk,
                style: const TextStyle(
                  fontFamily: 'LXGWWenKai',
                  fontSize: 16,
                  height: 1.9,
                  color: kInk,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.fromLTRB(22, 8, 22, 22),
                  hintText: '在这里尽情写，没有字数上限…',
                  hintStyle: TextStyle(
                    fontFamily: 'LXGWWenKai',
                    color: Color(0x663A2A18),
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
