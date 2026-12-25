import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'capture_save.dart';
import 'capture_sheet_style.dart';

/// 弹出文字速记输入层：输入灵感 → 存入全局灵感池（魔毯）
Future<void> showTextCaptureSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true, // 跟随键盘上移
    barrierColor: kCaptureSheetBarrierColor,
    backgroundColor: Colors.transparent, // 透出羊皮纸圆角外壳
    builder: (_) => const RepaintBoundary(child: _TextCaptureSheet()),
  );
}

class _TextCaptureSheet extends ConsumerStatefulWidget {
  const _TextCaptureSheet();

  @override
  ConsumerState<_TextCaptureSheet> createState() => _TextCaptureSheetState();
}

class _TextCaptureSheetState extends ConsumerState<_TextCaptureSheet>
    with CaptureSave {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final space =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final lines = ((space - 166) / 26).floor().clamp(1, 6);
    return captureShell(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_outlined,
                size: 19,
                color: captureGold,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '记下这一刻',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: captureText(
                    size: 20,
                    weight: FontWeight.w700,
                    color: capturePine,
                  ),
                ),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (_, value, _) {
                  final count = value.text.trim().characters.length;
                  return Text(
                    '$count 字',
                    key: const Key('速记字数'),
                    style: captureText(
                      size: 13,
                      color: const Color(0xAD3A2A18),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('灵感输入框'),
            autofillHints: null,
            controller: _controller,
            readOnly: saving,
            autofocus: true,
            maxLines: lines,
            minLines: lines.clamp(1, 3),
            cursorColor: capturePine,
            style: captureText(size: 17).copyWith(height: 1.5),
            decoration: InputDecoration(
              hintText: '一个画面，一句对白…',
              hintStyle: captureText(size: 16, color: const Color(0x993A2A18)),
              filled: true,
              fillColor: captureCream,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0x55C9A050)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xB3C9A050)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          CapturePillButton(
            key: const Key('灵感保存按钮'),
            label: saving ? '正在保存…' : '存入灵感卷轴',
            enabled: !saving,
            onPressed: () => saveCapture(_controller.text),
          ),
        ],
      ),
    );
  }
}
