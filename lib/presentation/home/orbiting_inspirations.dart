import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';

/// 环绕星球飞行的灵感文字（轻量 2.5D 卫星轨道）。
///
/// 只展示最近 [maxItems] 条：文字会按稳定随机轨道从不同方向绕行，
/// 且每条灵感固定顺/逆时针方向，避免每次 build 都跳位置。
class OrbitingInspirations extends StatefulWidget {
  const OrbitingInspirations({
    super.key,
    required this.items,
    required this.orbitWidth,
    required this.child,
    this.enabled = true,
    this.fade = false,
  });

  /// 魔毯灵感（新的在前），内部只取前 maxItems 条。
  final List<Inspiration> items;

  /// 轨道横向直径（约星球直径的 1.5 倍，比例和谐）。
  final double orbitWidth;

  /// 被环绕的星球。
  final Widget child;

  /// 是否运行动画。3D 场景未稳定或放大观察时暂停，避免抢首帧。
  final bool enabled;

  /// 淡出环绕文字（星球放大观察时让位）。
  final bool fade;

  /// 最多环绕几条，避免灵感增多后压垮星球帧率。
  static const maxItems = 5;

  @override
  State<OrbitingInspirations> createState() => _OrbitingInspirationsState();
}

class _OrbitingInspirationsState extends State<OrbitingInspirations>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _moving => widget.enabled && !widget.fade && widget.items.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 46),
    );
    if (_moving) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant OrbitingInspirations oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_moving == _controller.isAnimating) return;
    if (_moving) {
      _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleItems = widget.items
        .take(OrbitingInspirations.maxItems)
        .toList(growable: false);

    final seeds = visibleItems.map(_orbitSeed).toList(growable: false);
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final back = <Widget>[];
        final front = <Widget>[];
        for (var i = 0; !widget.fade && i < visibleItems.length; i++) {
          final item = visibleItems[i];
          final seed = seeds[i];
          final direction = _orbitDirection(seed);
          final speed = 0.72 + _unit(seed, 17) * 0.56;
          final phase = _unit(seed, 29) * math.pi * 2;
          final theta =
              phase + _controller.value * math.pi * 2 * direction * speed;
          final x = math.cos(theta);
          final z = math.sin(theta);
          final depth = (z + 1) / 2;
          final scale = 0.70 + 0.36 * depth;
          final opacity = 0.30 + 0.70 * depth;
          final tilt = 0.09 + _unit(seed, 43) * 0.13;
          final bob = math.sin(theta * 1.7 + phase) * widget.orbitWidth * 0.025;

          final text = RepaintBoundary(
            child: Transform.translate(
              offset: Offset(
                x * widget.orbitWidth * (0.43 + _unit(seed, 61) * 0.10),
                -z * widget.orbitWidth * tilt + bob,
              ),
              child: Transform.scale(
                scale: scale,
                child: _OrbitText(content: item.content, opacity: opacity),
              ),
            ),
          );

          (z > 0 ? front : back).add(text);
        }

        Widget layer(List<Widget> texts) =>
            Stack(alignment: Alignment.center, children: texts);

        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [layer(back), child!, layer(front)],
        );
      },
    );
  }
}

int _orbitSeed(Inspiration item) {
  var hash = item.id * 1000003 + item.content.length * 9176;
  for (final code in item.content.codeUnits.take(32)) {
    hash = 0x1fffffff & (hash * 33 + code);
  }
  return hash;
}

double _orbitDirection(int seed) => seed.isEven ? 1 : -1;

double _unit(int seed, int salt) {
  final mixed = 0x1fffffff & (seed * 1103515245 + salt * 12345);
  return mixed / 0x1fffffff;
}

/// 单条环绕文字：中文章牌宋体 / 英文品牌斜体 + 轻量白色阴影轮廓，超长省略。
class _OrbitText extends StatelessWidget {
  const _OrbitText({required this.content, required this.opacity});

  final String content;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    // 方案 A：深空背景上用**白字 + 淡蓝辉光**。旧实现是黑字加白色描边，等于
    // 在暗底上"黑底描白边"，天生发糊（用户实测不喜欢）。
    final style = contentTextStyle(
      text: content,
      fontSize: 16,
      height: 1.25,
      color: Colors.white.withValues(alpha: opacity * 0.86),
      shadows: [
        Shadow(
          color: const Color(0xFF9AC0FF).withValues(alpha: opacity * 0.45),
          blurRadius: 10,
        ),
        Shadow(
          color: Colors.black.withValues(alpha: opacity * 0.35),
          blurRadius: 3,
        ),
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 150),
      child: Text(
        content,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}
