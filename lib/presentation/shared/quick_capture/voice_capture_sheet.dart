import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'capture_save.dart';
import 'capture_sheet_style.dart';
import 'speech_service.dart';

/// 弹出语音速记层：系统识别 → 用户确认 → 存入灵感池（魔毯）
Future<void> showVoiceCaptureSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    barrierColor: kCaptureSheetBarrierColor,
    backgroundColor: Colors.transparent, // 透出羊皮纸圆角外壳
    builder: (_) => const RepaintBoundary(child: _VoiceCaptureSheet()),
  );
}

class _VoiceCaptureSheet extends ConsumerStatefulWidget {
  const _VoiceCaptureSheet();

  @override
  ConsumerState<_VoiceCaptureSheet> createState() => _VoiceCaptureSheetState();
}

class _VoiceCaptureSheetState extends ConsumerState<_VoiceCaptureSheet>
    with CaptureSave {
  /// 存字段而非 dispose 里 ref.read（Riverpod 3 禁止 dispose 中用 ref）
  late final SpeechService _speech = ref.read(speechServiceProvider);

  /// null = 初始化中；false = 不可用；true = 可用
  bool? _available;

  /// 当前已识别文字（partial 结果实时刷新）
  String _recognized = '';

  /// 是否正在聆听
  bool _listening = false;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// 初始化引擎并开始聆听
  Future<void> _start() async {
    try {
      _speech.onError = _unavailable;
      final ok = await _speech.init();
      if (!mounted || _available == false) return;
      if (!ok) return _unavailable();
      setState(() {
        _available = true;
        _listening = true;
      });
      await _speech.listen((text, isFinal) {
        if (!mounted || _stopped || saving || saveFailed) return;
        setState(() {
          if (text.trim().isNotEmpty) _recognized = text;
          if (isFinal) _listening = false;
        });
      });
    } catch (_) {
      _unavailable();
    }
  }

  void _unavailable() {
    if (!mounted || _stopped) return;
    setState(() {
      _listening = false;
      _available = _recognized.isNotEmpty;
    });
  }

  Future<void> _stop() async {
    if (_stopped) return;
    _stopped = true;
    _listening = false;
    try {
      await _speech.stop();
    } catch (_) {
      // 停止识别失败不能阻止已确认的文字落库，退出时再尝试停止。
      _stopped = false;
    }
  }

  void _save() {
    if (saving) return;
    _stop();
    saveCapture(_recognized);
  }

  @override
  void dispose() {
    // 弹层被划掉/取消时确保停止聆听
    _speech.onError = null;
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return captureShell(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_available == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: CupertinoActivityIndicator(color: captureInk, radius: 14),
            )
          else if (_available == false)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                key: const Key('语音不可用提示'),
                '语音识别不可用，请检查麦克风权限和离线语言包',
                textAlign: TextAlign.center,
                style: captureText(size: 14, color: const Color(0xCC3A2A18)),
              ),
            )
          else ...[
            // 聆听时显示松墨色波形。
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _listening
                      ? CupertinoIcons.waveform
                      : CupertinoIcons.mic_slash,
                  size: 20,
                  color: _listening ? capturePine : const Color(0x803A2A18),
                ),
                const SizedBox(width: 8),
                Text(
                  _listening ? '聆听中…' : '识别结束',
                  style: captureText(
                    size: 18,
                    weight: FontWeight.w700,
                    color: capturePine,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '优先使用设备识别，系统或浏览器可能联网',
              textAlign: TextAlign.center,
              style: captureText(size: 13, color: const Color(0xAD3A2A18)),
            ),
            const SizedBox(height: 16),
            // 实时识别文字（羊皮纸暖底卡）
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 88),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: captureCream,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0x77C9A050)),
              ),
              child: Text(
                key: const Key('语音识别文字'),
                _recognized.isEmpty ? '请开始说话…' : _recognized,
                style: captureText(
                  size: 16,
                  color: _recognized.isEmpty
                      ? const Color(0x663A2A18)
                      : captureInk,
                ),
              ),
            ),
            const SizedBox(height: 18),
            CapturePillButton(
              key: const Key('语音保存按钮'),
              label: saving ? '正在保存…' : '存入灵感卷轴',
              enabled: !saving && _recognized.trim().isNotEmpty,
              onPressed: _save,
            ),
          ],
        ],
      ),
    );
  }
}
