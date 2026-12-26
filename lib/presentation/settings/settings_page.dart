import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../nightfall/return_to_night.dart';
import '../shared/paper_horizon.dart';
import '../shared/quick_capture/capture_button_prefs.dart';

/// 羊皮纸暖底
const _parchment = Color(0xfffaf6ec);

/// 米白卡片
const _cream = Color(0xFFFFFDF5);

/// 墨色
const _ink = Color(0xFF3A2A18);

/// 宋体样式
TextStyle _kai({
  double size = 16,
  FontWeight weight = FontWeight.w500,
  Color color = _ink,
}) => TextStyle(
  fontFamily: appFontFamily,
  fontFamilyFallback: brandFallback,
  fontSize: size,
  fontWeight: weight,
  color: color,
);

/// 速记偏好与当前版本的操作说明。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onLeft = ref.watch(captureOnLeftProvider);

    return Scaffold(
      backgroundColor: _parchment,
      body: Stack(
        children: [
          const Positioned(left: 0, right: 0, bottom: 0, child: PaperHorizon()),
          SafeArea(
            child: Column(
              children: [
                _header(context),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 100),
                    children: [
                      const SizedBox(height: 12),
                      if (ReturnToNight.maybeOf(context) case final leave?)
                        TextButton.icon(
                          icon: const Icon(Icons.sailing_outlined),
                          label: Text('返回新版书库', style: _kai()),
                          onPressed: leave,
                        ),
                      // 速记按钮位置：右（默认）/ 左
                      _SettingRow(
                        title: '速记按钮位置',
                        subtitle: '轻点写字，长按说话',
                        trailing: CupertinoSlidingSegmentedControl<bool>(
                          groupValue: onLeft,
                          backgroundColor: const Color(0x14000000),
                          thumbColor: _cream,
                          children: {
                            false: Padding(
                              key: const Key('速记靠右'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text('靠右', style: _kai(size: 14)),
                            ),
                            true: Padding(
                              key: const Key('速记靠左'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text('靠左', style: _kai(size: 14)),
                            ),
                          },
                          onValueChanged: (v) => ref
                              .read(captureOnLeftProvider.notifier)
                              .setOnLeft(v ?? false),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(26, 28, 20, 12),
                        child: Text(
                          '创作手册',
                          style: _kai(size: 22, weight: FontWeight.w600),
                        ),
                      ),
                      for (final (icon, label, body) in const [
                        (
                          CupertinoIcons.globe,
                          '星图书架',
                          '点星球打开作品，球外左右滑动换书。轻点左上角的书架，可按书名查找。',
                        ),
                        (
                          CupertinoIcons.leaf_arrow_circlepath,
                          '魔树生长',
                          '双击左侧空白长出引子与章节，双击右侧上半或下半给对应章节添小节。上下滑动翻看更多枝牌，轻点进入，长按改名或剪枝。点书名缩放。',
                        ),
                        (
                          CupertinoIcons.sparkles,
                          '收藏灵感',
                          '轻点钢笔速记，长按说话。在卷轴中长按文字，拖出卷轴后松到枝牌上。轻点卷轴外部即可收回。',
                        ),
                        (
                          CupertinoIcons.book,
                          '展卷与改稿',
                          '轻点魔树下方的展卷，搜索正文或连读全书。左右翻篇，点月亮切换夜色。目录右上角可复制全书，未挂靠的灵感需单独保留。',
                        ),
                        (
                          CupertinoIcons.pencil,
                          '专注写作',
                          '进入小节可以直接写作。用底部的字号和全屏按钮调整排版与专注模式。作品保存在本机，换机或卸载前请先另存。',
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: ExpansionTile(
                            shape: const Border(),
                            collapsedShape: const Border(),
                            leading: Icon(
                              icon,
                              size: 21,
                              color: const Color(0xff244e43),
                            ),
                            title: Text(label, style: _kai()),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              18,
                              0,
                              18,
                              18,
                            ),
                            children: [
                              Text(
                                body,
                                style: _kai(size: 15).copyWith(height: 1.8),
                              ),
                            ],
                          ),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 35),
                        child: Text(
                          'Easy Create  2.0  ·  星卷',
                          textAlign: TextAlign.center,
                          style: _kai(size: 14, color: const Color(0xff765c36)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// iOS 极简头部：返回箭头 + 居中标题
  Widget _header(BuildContext context) => SizedBox(
    height: 52,
    child: Row(
      children: [
        GestureDetector(
          key: const Key('设置返回'),
          behavior: HitTestBehavior.translucent,
          onTap: () => Navigator.of(context).maybePop(),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: Icon(CupertinoIcons.back, color: _ink, size: 26),
          ),
        ),
        Expanded(
          child: Text(
            '设置',
            textAlign: TextAlign.center,
            style: _kai(size: 17, weight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 54), // 平衡返回箭头
      ],
    ),
  );
}

/// 一行设置项：米白圆角卡，左标题+副标题、右控件
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _cream,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x1A3A2A18)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: _kai(size: 16, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: _kai(size: 12, color: const Color(0x993A2A18)),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}
