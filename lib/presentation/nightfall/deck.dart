import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../core/content_font.dart';
import 'reel.dart';

const midnight = Color(0xff081828);
const ivory = Color(0xfffff3d9);
const amber = Color(0xffffd18b);

/// 封面与书稿使用同一组操控。扫过海面翻幕，点落款改稿，长按灵感直接速记。
class Deck extends StatelessWidget {
  const Deck({
    super.key,
    required this.scene,
    required this.title,
    required this.index,
    required this.total,
    required this.ideas,
    required this.library,
    required this.addBook,
    required this.chart,
    required this.actions,
    required this.move,
    required this.open,
    required this.write,
    required this.play,
    required this.bottles,
    this.shot,
    this.demo = false,
  });
  final int scene, index, total, ideas;
  final bool demo;
  final String title;
  final Shot? shot;
  final VoidCallback library, addBook, chart, actions, open, write, play;
  final ValueChanged<int> move;
  final ValueChanged<bool> bottles;
  @override
  Widget build(BuildContext context) {
    final quiet = MediaQuery.disableAnimationsOf(context);
    final duration = Duration(milliseconds: quiet ? 0 : 360);
    final frame = shot?.card;
    final subtitle = demo ? openings[scene].name : shot?.stop.title ?? '引子';
    final excerpt = demo
        ? openings[scene].lines.first
        : frame == null
        ? '轻点写下第一句'
        : frame.content.characters
              .take(80)
              .join()
              .trim()
              .replaceAll(RegExp(r'\s+'), ' ');
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: LayoutBuilder(
        builder: (context, box) {
          final h = box.maxHeight;
          final small = h - MediaQuery.paddingOf(context).vertical < 700;
          final artHeight = math.min(h, box.maxWidth * 1.94);
          final compact = h < 510;
          double distance = 0;
          return Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xff031125)),
              Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: box.maxWidth,
                  height: artHeight,
                  child: AnimatedSwitcher(
                    duration: duration,
                    switchInCurve: Curves.easeOut,
                    child: Image.asset(
                      sceneAsset(scene),
                      key: ValueKey(scene),
                      width: box.maxWidth,
                      height: artHeight,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -.35),
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          const ColoredBox(color: midnight),
                    ),
                  ),
                ),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x84011020),
                      Color(0x26021429),
                      Color(0x00021429),
                      Color(0x00021121),
                      Color(0xd3021121),
                      Color(0xff041121),
                    ],
                    stops: [0, .16, .32, .57, .78, 1],
                  ),
                ),
              ),
              if (!quiet)
                IgnorePointer(
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(scene),
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 2300),
                      builder: (_, t, _) => CustomPaint(painter: _Lights(t)),
                    ),
                  ),
                ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => distance = 0,
                onHorizontalDragUpdate: (d) => distance += d.delta.dx,
                onHorizontalDragEnd: (d) {
                  final speed = d.primaryVelocity ?? 0;
                  if (distance.abs() > 30 || speed.abs() > 225) {
                    move((speed.abs() > 225 ? speed : distance) > 0 ? -1 : 1);
                  }
                },
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) < -185) actions();
                },
              ),
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(13, small ? 2 : 10, 13, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _Tool(
                            icon: CupertinoIcons.book,
                            label: '书库',
                            tap: library,
                          ),
                          const ExcludeSemantics(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.auto_awesome_outlined,
                                  size: 13,
                                  color: amber,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  '夜 航',
                                  style: TextStyle(
                                    fontSize: 15,
                                    letterSpacing: 3,
                                    color: amber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _Tool(
                            icon: demo
                                ? CupertinoIcons.add
                                : CupertinoIcons.list_bullet,
                            label: demo ? '新书' : '目录',
                            tap: demo ? addBook : chart,
                          ),
                        ],
                      ),
                    ),
                    if (!compact) SizedBox(height: small ? 3 : h * .032),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: demo ? play : actions,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedSwitcher(
                              duration: duration,
                              child: Text(
                                title,
                                key: ValueKey(title),
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: compact
                                      ? 22
                                      : small
                                      ? 29
                                      : 36,
                                  color: ivory,
                                  letterSpacing: demo ? 2 : 3,
                                  height: 1.32,
                                  fontFamily: contentFontFamily(title),
                                  shadows: const [
                                    Shadow(blurRadius: 12, color: Colors.black),
                                  ],
                                ),
                              ),
                            ),
                            if (!compact)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (demo) const _Line(),
                                    Flexible(
                                      child: Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: demo
                                              ? 'EasyCreateBrand'
                                              : null,
                                          fontStyle: demo
                                              ? FontStyle.italic
                                              : null,
                                          fontSize: demo ? 20 : 16,
                                          letterSpacing: demo ? 0.6 : 1.2,
                                          color: demo ? amber : ivory,
                                        ),
                                      ),
                                    ),
                                    if (demo)
                                      const _Line()
                                    else
                                      const Icon(
                                        CupertinoIcons.chevron_down,
                                        size: 15,
                                        color: amber,
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (!demo && !compact)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 18, bottom: 6),
                          child: IconButton.filledTonal(
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(0x96031524),
                              foregroundColor: ivory,
                            ),
                            tooltip: '分镜与全书',
                            onPressed: actions,
                            icon: const Icon(CupertinoIcons.ellipsis, size: 22),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 23),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: open,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 42),
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: Duration(milliseconds: quiet ? 0 : 220),
                              child: Text(
                                excerpt,
                                key: ValueKey((index, excerpt)),
                                textAlign: TextAlign.center,
                                maxLines: compact ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: small ? 16 : 18,
                                  color: ivory,
                                  letterSpacing: .6,
                                  height: 1.65,
                                  shadows: const [
                                    Shadow(blurRadius: 6, color: Colors.black),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (!compact)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            onPressed: index > 0 || demo
                                ? () => move(-1)
                                : null,
                            tooltip: '上一幕',
                            icon: const Icon(
                              CupertinoIcons.chevron_left,
                              size: 15,
                            ),
                          ),
                          if (demo)
                            for (int i = 0; i < 3; i++)
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => move(i - index),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 16,
                                  ),
                                  child: AnimatedContainer(
                                    duration: duration,
                                    height: 5,
                                    width: i == index ? 22 : 5,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(4),
                                      color: i == index
                                          ? amber
                                          : Colors.white38,
                                    ),
                                  ),
                                ),
                              )
                          else
                            TextButton(
                              onPressed: actions,
                              child: Text(
                                '第 ${index + 1} 幕  /  $total',
                                style: const TextStyle(
                                  color: amber,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          IconButton(
                            onPressed: index + 1 < total || demo
                                ? () => move(1)
                                : null,
                            tooltip: '下一幕',
                            icon: const Icon(
                              CupertinoIcons.chevron_right,
                              size: 15,
                            ),
                          ),
                        ],
                      ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        small ? 2 : 8,
                        16,
                        small ? 12 : 24,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _Dock(
                            icon: CupertinoIcons.lightbulb,
                            label: '灵感',
                            count: ideas,
                            tap: () => bottles(false),
                            hold: () => bottles(true),
                          ),
                          Flexible(
                            child: FilledButton.icon(
                              onPressed: write,
                              style: FilledButton.styleFrom(
                                backgroundColor: amber,
                                foregroundColor: midnight,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                minimumSize: Size(
                                  small ? 130 : 154,
                                  small ? 49 : 56,
                                ),
                              ),
                              icon: const Icon(CupertinoIcons.pen, size: 22),
                              label: Text(
                                demo
                                    ? '开始写作'
                                    : frame == null
                                    ? '写第一句'
                                    : '写下一幕',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 17,
                                  letterSpacing: .6,
                                ),
                              ),
                            ),
                          ),
                          _Dock(
                            icon: CupertinoIcons.play_circle,
                            label: '放映',
                            tap: play,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.label, required this.tap});
  final IconData icon;
  final String label;
  final VoidCallback tap;
  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: tap,
    icon: Icon(icon, size: 20),
    style: TextButton.styleFrom(
      foregroundColor: ivory,
      minimumSize: const Size(80, 48),
    ),
    label: Text(label, style: const TextStyle(fontSize: 14)),
  );
}

class _Line extends StatelessWidget {
  const _Line();
  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: .7,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0x88ffd18b),
  );
}

class _Dock extends StatelessWidget {
  const _Dock({
    required this.icon,
    required this.label,
    required this.tap,
    this.hold,
    this.count = 0,
  });
  final IconData icon;
  final String label;
  final VoidCallback tap;
  final VoidCallback? hold;
  final int count;
  @override
  Widget build(BuildContext context) => InkResponse(
    onTap: tap,
    onLongPress: hold,
    child: SizedBox(
      width: 64,
      height: 58,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Badge.count(
            count: count,
            isLabelVisible: count > 0,
            backgroundColor: const Color(0xffb64848),
            textColor: Colors.white,
            child: Icon(icon, size: 25, color: ivory),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: ivory,
              fontSize: 13,
              letterSpacing: 1,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Lights extends CustomPainter {
  const _Lights(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (int i = 0; i < 24; i++) {
      final p = (t * 1.4 - i % 7 * .062).clamp(0.0, 1.0);
      if (p == 0 || p == 1) continue;
      final x = size.width * ((i * .618) % 1 + .025 * math.sin(p * 4 + i));
      final y = size.height * (.67 - .22 * p - .24 * ((i * .37) % 1));
      final a = math.sin(math.pi * p);
      canvas.drawCircle(
        Offset(x, y),
        1.5 * a,
        paint..color = amber.withValues(alpha: a),
      );
      canvas.drawCircle(
        Offset(x, y),
        5 * a,
        paint..color = amber.withValues(alpha: a * .16),
      );
    }
  }

  @override
  bool shouldRepaint(_Lights old) => t != old.t;
}
