import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/providers.dart';
import 'capture_sheet_style.dart';

/// 只提交一次用户确认的文本，失败时留在原弹层重试。
mixin CaptureSave<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool saving = false;
  bool saveFailed = false;

  Widget captureShell({required Widget child}) => PopScope(
    canPop: !saving,
    // 底部弹层下滑会直接 pop，保存期间在内层接住拖动。
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: saving ? (_) {} : null,
      child: CaptureSheetShell(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (saveFailed)
              Text(
                '保存失败，内容已保留，请重试',
                style: captureText(color: const Color(0xFF963B26)),
              ),
            child,
          ],
        ),
      ),
    ),
  );

  Future<void> saveCapture(String text) async {
    final content = text.trim();
    if (saving || content.isEmpty) return;
    setState(() {
      saving = true;
      saveFailed = false;
    });
    try {
      await ref.read(inspirationRepositoryProvider).addInspiration(content);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          saveFailed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent == true) {
      Navigator.of(context).pop();
    } else if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }
}
