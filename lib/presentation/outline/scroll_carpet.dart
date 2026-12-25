/// 卷轴灵感魔毯的视觉外壳（P4 方案二「卷轴灵感」，2026-07-16 整体化返工）。
///
/// 设计红线（用户目标图）：魔毯展开后是**一整条**魔法卷轴——两端鎏金轴头、
/// 侧穗流苏、底部流苏边、中央宝石、四周波斯织纹框，整体悬浮在真实星空里，
/// 纸面只是中间一块可书写、可滚动的窗口。灵感墨迹写进羊皮纸本体，禁止白卡片。
///
/// 实现：`scroll_full.png` 是完整透明背景卷轴物件（含滚轴/织物边/羊皮纸/
/// 流苏/宝石），Flutter 只把活标题和灵感墨迹叠进素材预留区域；避免把控件
/// 画成蓝色牌子或把纸面挖成硬黑洞。
library;

import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/carpet_constants.dart';

import '../../core/content_font.dart';

const kExpandedScrollWidth = 356.0;

/// 卷轴原画按设备像素密度解码，折叠和展开各复用一张贴图。
/// 避免在没有多级纹理的网页画布上直接缩小十倍，金丝和流苏会闪烁。
class ScrollAsset extends AssetImage {
  const ScrollAsset.collapsed()
    : _width = kCollapsedScrollWidth,
      super('assets/textures/scroll_carpet/scroll_collapsed.png');
  const ScrollAsset.open()
    : _width = kExpandedScrollWidth,
      super('assets/textures/scroll_carpet/scroll_full.png');
  final double _width;

  @override
  Future<AssetBundleImageKey> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(
        AssetBundleImageKey(
          bundle: configuration.bundle ?? rootBundle,
          name: assetName,
          scale: configuration.devicePixelRatio ?? 1,
        ),
      );

  @override
  ImageStreamCompleter loadImage(
    AssetBundleImageKey key,
    ImageDecoderCallback decode,
  ) {
    final width = (_width * key.scale).round();
    return super.loadImage(
      key,
      (buffer, {getTargetSize}) => decode(
        buffer,
        getTargetSize: (w, h) => ui.TargetImageSize(width: math.min(w, width)),
      ),
    );
  }
}

/// 墨色（与羊皮纸匹配）
const kScrollInk = Color(0xFF3A2A18);

/// 鎏金（标题/分隔纹/进度线）
const kScrollGold = Color(0xFFE8C87A);

/// 相框素材宽高比（透明资产 1134×1285）——布局按此定尺寸，纸面窗口/标题牌
/// 都以本比例内的**归一化坐标**定位，随相框等比缩放。
const kScrollFrameAspect = 1134.0 / 1285.0;

/// 灵感墨迹可写区域在完整羊皮纸中的归一化矩形。
const kScrollHoleLeft = 0.205;
const kScrollHoleTop = 0.305;
const kScrollHoleRight = 0.795;
const kScrollHoleBottom = 0.805;

/// 标题牌归一化矩形，活标题只绘制鎏金字，底板由资产里的织物牌承担。
const kScrollTitleLeft = 0.285;
const kScrollTitleTop = 0.065;
const kScrollTitleRight = 0.715;
const kScrollTitleBottom = 0.151;

/// 整条卷轴（照片级完整素材）。[child] 渲染进羊皮纸安全区，[title]/[onClose]
/// 绘制活标题与收起按钮，[progressLine] 叠右侧进度线。
class ScrollFrame extends StatelessWidget {
  const ScrollFrame({
    super.key,
    required this.count,
    required this.glow,
    required this.onClose,
    required this.child,
    this.search,
    this.onSearch,
    this.progress,
    this.progressOpacity = kAlwaysCompleteAnimation,
    this.titleOpacity = kAlwaysCompleteAnimation,
  });

  /// 灵感条数（织入活标题牌）
  final int count;

  /// 高级效果：标题/进度金点带微光
  final bool glow;

  final VoidCallback onClose;
  final VoidCallback? onSearch;
  final Widget? search;

  /// 纸面窗口内容（墨迹/滚动/拖拽层）
  final Widget child;

  /// 滚动控制器（null = 无溢出不显示进度线）
  final ScrollController? progress;

  /// 进度线透明度（展开分镜里最后淡入）
  final Animation<double> progressOpacity;

  /// 标题牌透明度（展开分镜里随滚轴现身淡入）
  final Animation<double> titleOpacity;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: kScrollFrameAspect,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth, h = c.maxHeight;
          Rect frac(double l, double t, double r, double b) =>
              Rect.fromLTRB(l * w, t * h, r * w, b * h);
          final hole = frac(
            kScrollHoleLeft,
            kScrollHoleTop,
            kScrollHoleRight,
            kScrollHoleBottom,
          );
          final title = frac(
            kScrollTitleLeft,
            kScrollTitleTop,
            kScrollTitleRight,
            kScrollTitleBottom,
          );
          return Stack(
            children: [
              // ① 完整照片级卷轴物件：含羊皮纸、滚轴、织纹、流苏、宝石。
              const Positioned.fill(
                child: IgnorePointer(
                  child: Image(
                    image: ScrollAsset.open(),
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
              // ② 纸面墨迹层：覆盖在资产羊皮纸上，不再另铺一张矩形纸。
              if (search != null)
                Positioned(
                  top: h * .24,
                  left: w * .235,
                  right: w * .265,
                  height: 40,
                  child: search!,
                ),
              Positioned.fromRect(
                rect: search == null
                    ? hole
                    : Rect.fromLTRB(
                        hole.left,
                        h * .24 + 42,
                        hole.right,
                        hole.bottom,
                      ),
                child: ClipRect(child: child),
              ),
              // ③ 右侧墨迹进度线（叠在纸面窗口右缘内）
              if (progress != null)
                Positioned(
                  left: hole.right - 14,
                  top: hole.top + 10,
                  height: hole.height - 20,
                  width: 10,
                  child: IgnorePointer(
                    child: FadeTransition(
                      opacity: progressOpacity,
                      child: ListenableBuilder(
                        listenable: progress!,
                        builder: (context, _) {
                          final position = progress!.positions.singleOrNull;
                          final t =
                              position != null &&
                                  position.hasContentDimensions &&
                                  position.maxScrollExtent > 0
                              ? position.pixels / position.maxScrollExtent
                              : 0.0;
                          return CustomPaint(
                            key: const Key('卷轴进度线'),
                            painter: InkProgressPainter(t: t, glow: glow),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              // ④ 活标题：只绘制鎏金字，底板来自素材里的织物牌
              Positioned.fromRect(
                rect: title,
                child: IgnorePointer(
                  child: FadeTransition(
                    opacity: titleOpacity,
                    child: Transform.rotate(
                      angle: .066,
                      child: _TitleCartouche(count: count, glow: glow),
                    ),
                  ),
                ),
              ),
              // 两颗轴头保留细金边和较大的触摸范围。
              if (onSearch != null)
                Positioned(
                  left: w * .173 - 22,
                  top: title.center.dy - 22,
                  child: _ScrollButton(
                    key: const Key('卷轴检索按钮'),
                    label: search == null ? '搜索灵感' : '退出搜索',
                    icon: search == null
                        ? Icons.search_rounded
                        : Icons.arrow_back_rounded,
                    onTap: onSearch!,
                  ),
                ),
              Positioned(
                right: w * .19 - 22,
                top: title.center.dy - 22,
                child: _ScrollButton(
                  key: const Key('魔毯收起按钮'),
                  label: '收起卷轴',
                  icon: Icons.close_rounded,
                  onTap: onClose,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 活标题：鎏金字直接压在资产里的织物牌上，不再画额外矩形底板。
class _TitleCartouche extends StatelessWidget {
  const _TitleCartouche({required this.count, required this.glow});

  final int count;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '灵感卷轴 · $count',
          key: const Key('卷轴织物标题'),
          style: TextStyle(
            fontFamily: appFontFamily,
            fontFamilyFallback: brandFallback,
            color: kScrollGold,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
            shadows: [
              const Shadow(
                color: Color(0xF20A0906),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
              const Shadow(color: Color(0x99E8C87A), blurRadius: 7),
              if (glow) const Shadow(color: Color(0xAAE8C87A), blurRadius: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScrollButton extends StatelessWidget {
  const _ScrollButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final VoidCallback onTap;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0xE3232929),
                shape: BoxShape.circle,
                border: Border.all(color: kScrollGold, width: .8),
              ),
              child: Icon(icon, color: kScrollGold, size: 18),
            ),
          ),
        ),
      ),
    );
  }
}

/// 缩小可见圆钮，整块透明留白仍可拖动。
class InkHandle extends StatelessWidget {
  const InkHandle({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    color: Colors.transparent,
    alignment: Alignment.center,
    child: Container(
      width: 17,
      height: 17,
      decoration: BoxDecoration(
        color: const Color(0x80fff3db),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x665f4228), width: .7),
      ),
      child: const Icon(
        Icons.drag_handle_rounded,
        size: 13,
        color: Color(0xc0604027),
      ),
    ),
  );
}

/// 金色分隔纹：轻装饰单金线 + 中央小菱饰（灵感条目之间，不像表格线）
class GoldDivider extends StatelessWidget {
  const GoldDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 10,
      width: double.infinity,
      child: CustomPaint(painter: _GoldDividerPainter()),
    );
  }
}

class _GoldDividerPainter extends CustomPainter {
  const _GoldDividerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final cx = size.width / 2;
    final rect = Rect.fromLTWH(0, cy - 1, size.width, 2);
    final line = Paint()
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        colors: [Color(0x00C9A050), Color(0x8CC9A050), Color(0x00C9A050)],
      ).createShader(rect);
    canvas.drawLine(
      Offset(size.width * 0.16, cy),
      Offset(size.width * 0.84, cy),
      line,
    );
    void diamond(double r, Paint p) {
      final path = Path()
        ..moveTo(cx, cy - r)
        ..lineTo(cx + r, cy)
        ..lineTo(cx, cy + r)
        ..lineTo(cx - r, cy)
        ..close();
      canvas.drawPath(path, p);
    }

    diamond(3.6, Paint()..color = const Color(0x73795A22));
    diamond(2.6, Paint()..color = const Color(0xCCE0BE72));
  }

  @override
  bool shouldRepaint(_GoldDividerPainter oldDelegate) => false;
}

/// 右侧墨迹进度线：淡金竖线 + 随滚动移动的金点；滚到底金点微亮
class InkProgressPainter extends CustomPainter {
  const InkProgressPainter({required this.t, required this.glow});

  final double t;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    final line = Paint()
      ..strokeWidth = 1.4
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x33C9A050), Color(0x88C9A050), Color(0x33C9A050)],
      ).createShader(Rect.fromLTWH(x - 1, 0, 2, size.height));
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    final clamped = t.clamp(0.0, 1.0);
    final y = clamped * size.height;
    final atEnd = clamped >= 0.99;
    if (glow) {
      canvas.drawCircle(
        Offset(x, y),
        atEnd ? 8 : 6,
        Paint()
          ..color = atEnd ? const Color(0x66E8C87A) : const Color(0x40E8C87A)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }
    canvas.drawCircle(
      Offset(x, y),
      atEnd ? 3.6 : 3,
      Paint()..color = atEnd ? const Color(0xFFF2DC9E) : kScrollGold,
    );
  }

  @override
  bool shouldRepaint(InkProgressPainter old) => old.t != t || old.glow != glow;
}
