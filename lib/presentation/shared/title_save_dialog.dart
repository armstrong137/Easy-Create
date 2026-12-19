import 'package:flutter/widgets.dart';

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
    bool failed,
  ) builder;

  @override
  State<TitleSaveDialog> createState() => _TitleSaveDialogState();
}

class _TitleSaveDialogState extends State<TitleSaveDialog> {
  late final controller = TextEditingController(text: widget.initial);
  bool saving = false;
  bool failed = false;

  Future<void> submit() async {
    if (saving) return;
    final title = controller.text.trim();
    if (title.isEmpty || title == widget.initial) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = true;
      failed = false;
    });
    try {
      await widget.write(title);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          failed = true;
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
    child: widget.builder(controller, saving ? null : submit, failed),
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}
