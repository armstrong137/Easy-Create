import 'package:flutter/widgets.dart';

import '../../data/repositories/novel_repository.dart';

/// 书名与章节名共用的提交状态；输入框随弹窗路由一起释放。
class TitleSaveDialog extends StatefulWidget {
  const TitleSaveDialog({
    super.key,
    this.initial,
    required this.write,
    required this.builder,
  });

  final String? initial;
  final Future<void> Function(String) write;
  final Widget Function(
    TextEditingController controller,
    VoidCallback? submit,
    String? error,
  ) builder;

  @override
  State<TitleSaveDialog> createState() => _TitleSaveDialogState();
}

class _TitleSaveDialogState extends State<TitleSaveDialog> {
  late final controller = TextEditingController(text: widget.initial);
  bool saving = false;
  String? error;

  Future<void> submit() async {
    if (saving) return;
    final title = controller.text.trim();
    if (title.isEmpty || title == widget.initial) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.write(title);
    } catch (cause) {
      if (mounted) {
        setState(() {
          saving = false;
          error = cause is TitleChangedOrDeleted
              ? '标题已更改或记录已删除。可复制输入，取消后重新打开。'
              : '保存失败，内容已保留，请重试';
        });
      }
      return;
    }
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent == true) {
      Navigator.pop(context);
    } else if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: widget.builder(controller, saving ? null : submit, error),
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}
