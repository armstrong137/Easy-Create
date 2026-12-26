import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/content_font.dart';
import 'jacket.dart';
import 'palette.dart';
import 'reel.dart';

typedef Spine = ({String title, int scene});

class Deck extends StatelessWidget {
  const Deck({
    super.key,
    required this.covers,
    required this.selected,
    required this.select,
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
    this.demo = false,
    this.shot,
    this.waiting = false,
  });
  final List<Spine> covers;
  final int selected, index, total, ideas;
  final bool demo, waiting;
  final Shot? shot;
  final VoidCallback library, addBook, chart, actions, open, write, play;
  final ValueChanged<int> move, select;
  final ValueChanged<bool> bottles;

  @override
  Widget build(BuildContext context) {
    final p = Folio.of(context);
    final cover = covers[selected];
    final field = p.dark
        ? const [Color(0xff172336), Color(0xff102a26), Color(0xff342126)]
        : const [Color(0xffe0e9f3), Color(0xffdcece7), Color(0xfff4e3da)];
    final reduced = MediaQuery.disableAnimationsOf(context);
    final surface = p.dark ? const Color(0xff0c0c0e) : const Color(0xfffafafa);
    return Scaffold(
      backgroundColor: surface,
      resizeToAvoidBottomInset: false,
      body: AnimatedContainer(
        duration: Duration(milliseconds: reduced ? 0 : 460),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [surface, field[cover.scene], surface],
            stops: const [0, .43, .86],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth, h = box.maxHeight;
              final small = h < 670;
              final padding = small ? 16.0 : 22.0;
              final slim = h < 490;
              final body = Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding,
                      small ? 6 : 16,
                      padding,
                      small ? 4 : 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              '书库',
                              style: TextStyle(
                                color: p.ink,
                                fontSize: small ? 30 : 35,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.8,
                                height: 1.28,
                              ),
                            ),
                          ),
                        ),
                        _Button(
                          label: '全部作品',
                          icon: CupertinoIcons.square_grid_2x2,
                          tap: library,
                        ),
                        const SizedBox(width: 12),
                        _Button(
                          label: '新建作品',
                          icon: CupertinoIcons.plus,
                          tap: addBook,
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _Shelf(
                      covers: covers,
                      selected: selected,
                      select: select,
                      open: demo ? play : chart,
                    ),
                  ),
                  if (covers.length > 1)
                    Padding(
                      padding: EdgeInsets.only(
                        top: small ? 2 : 10,
                        bottom: small ? 5 : 18,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (int i = 0; i < covers.length; i++)
                            if (covers.length <= 7 || (i - selected).abs() <= 3)
                              Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: i == selected
                                      ? p.ink
                                      : p.ink.withValues(alpha: .18),
                                  shape: BoxShape.circle,
                                ),
                              ),
                        ],
                      ),
                    ),
                  if (!demo)
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: padding),
                      child: Row(
                        children: [
                          Expanded(
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              alignment: Alignment.centerLeft,
                              onPressed: chart,
                              child: Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.list_bullet,
                                    size: 20,
                                    color: p.ink,
                                  ),
                                  const SizedBox(width: 9),
                                  Flexible(
                                    child: Text(
                                      shot?.stop.title ?? '引子',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 18,
                                        color: p.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    CupertinoIcons.chevron_down,
                                    size: 12,
                                    color: p.secondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: '分镜与全书',
                            onPressed: actions,
                            icon: Icon(
                              CupertinoIcons.ellipsis,
                              size: 23,
                              color: p.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  IgnorePointer(
                    ignoring: waiting,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: demo ? 7 : padding,
                      ),
                      child: _Excerpt(
                        key: ValueKey(demo),
                        text: waiting
                            ? ''
                            : demo
                            ? openings[cover.scene].lines.first
                            : shot?.card?.content.characters
                                      .take(95)
                                      .join()
                                      .trim()
                                      .replaceAll(RegExp(r'\s+'), ' ') ??
                                  '轻点写下第一句',
                        index: index,
                        total: total,
                        move: move,
                        tap: open,
                        small: small,
                        demo: demo,
                      ),
                    ),
                  ),
                  if (!demo)
                    Padding(
                      padding: EdgeInsets.only(left: padding, right: padding),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '第 ${index + 1} 幕，共 $total 幕',
                              style: TextStyle(
                                fontSize: 14,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: p.secondary,
                              ),
                            ),
                          ),
                          _Arrow(next: false, enabled: index > 0, move: move),
                          _Arrow(
                            next: true,
                            enabled: index + 1 < total,
                            move: move,
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      padding,
                      small ? 10 : 21,
                      padding,
                      small ? 12 : 22,
                    ),
                    child: Row(
                      children: [
                        _Button(
                          label: '灵感',
                          icon: CupertinoIcons.lightbulb,
                          tap: () => bottles(false),
                          hold: () => bottles(true),
                          large: true,
                          count: ideas,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: CupertinoButton(
                            sizeStyle: CupertinoButtonSize.large,
                            padding: EdgeInsets.zero,
                            color: p.ink,
                            borderRadius: BorderRadius.circular(100),
                            onPressed: write,
                            child: SizedBox(
                              height: 55,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    CupertinoIcons.square_pencil,
                                    color: p.paper,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      demo
                                          ? '开始写作'
                                          : shot?.card == null
                                          ? '写第一句'
                                          : '写下一段',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.paper,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        _Button(
                          label: '放映',
                          icon: CupertinoIcons.play_fill,
                          tap: play,
                          large: true,
                        ),
                      ],
                    ),
                  ),
                ],
              );
              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: math.min(660, w)),
                  child: slim
                      ? SingleChildScrollView(
                          child: SizedBox(height: 575, child: body),
                        )
                      : body,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({
    required this.label,
    required this.icon,
    required this.tap,
    this.hold,
    this.large = false,
    this.count = 0,
  });
  final String label;
  final IconData icon;
  final VoidCallback tap;
  final VoidCallback? hold;
  final bool large;
  final int count;
  @override
  Widget build(BuildContext context) {
    final p = Folio.of(context);
    final d = large ? 55.0 : 44.0;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        button: true,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: tap,
          onLongPress: hold,
          child: Container(
            width: d,
            height: d,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.dark ? p.wash : p.paper.withValues(alpha: .87),
              border: Border.all(
                width: .7,
                color: p.dark ? Colors.white12 : Colors.white,
              ),
              boxShadow: const [
                BoxShadow(
                  blurRadius: 12,
                  offset: Offset(0, 3),
                  color: Color(0x120f192d),
                ),
                BoxShadow(blurRadius: 2, color: Color(0x0d172038)),
              ],
            ),
            child: Badge.count(
              count: count,
              isLabelVisible: count > 0,
              textColor: Colors.white,
              backgroundColor: const Color(0xffe53b32),
              child: Icon(
                icon,
                size: icon == CupertinoIcons.play_fill
                    ? 20
                    : large
                    ? 25
                    : 22,
                color: p.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.next, required this.enabled, required this.move});
  final bool next, enabled;
  final ValueChanged<int> move;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: next ? '下一幕' : '上一幕',
    onPressed: enabled ? () => move(next ? 1 : -1) : null,
    icon: Icon(
      next ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left,
      size: 17,
    ),
  );
}

class _Excerpt extends StatelessWidget {
  const _Excerpt({
    super.key,
    required this.text,
    required this.index,
    required this.total,
    required this.move,
    required this.tap,
    required this.small,
    required this.demo,
  });
  final int index, total;
  final String text;
  final VoidCallback tap;
  final bool small, demo;
  final ValueChanged<int> move;
  @override
  Widget build(BuildContext context) {
    final p = Folio.of(context);
    // 窄屏把试读句断在分句处，避免留下孤字。
    final split = demo && MediaQuery.sizeOf(context).width < 420
        ? text.replaceRange(
            const [9, 7, 8][index],
            const [9, 7, 8][index],
            '\n',
          )
        : text;
    double dx = 0;
    final area = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tap,
      onHorizontalDragStart: (_) => dx = 0,
      onHorizontalDragUpdate: (d) => dx += d.delta.dx,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (dx.abs() < 24 && v.abs() < 180) return;
        move((v.abs() >= 180 ? v : dx) > 0 ? -1 : 1);
      },
      child: SizedBox(
        height: small
            ? 59
            : demo
            ? 72
            : 68,
        child: AnimatedSwitcher(
          duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200,
          ),
          layoutBuilder: (child, old) => Stack(
            alignment: demo ? Alignment.center : Alignment.centerLeft,
            fit: StackFit.expand,
            children: [...old, ?child],
          ),
          child: Align(
            alignment: demo ? Alignment.center : Alignment.centerLeft,
            key: ValueKey((index, text)),
            child: Text(
              split,
              textAlign: demo ? TextAlign.center : TextAlign.start,
              textWidthBasis: TextWidthBasis.longestLine,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: contentTextStyle(
                text: text,
                fontSize: small ? 16 : 18,
                height: 1.7,
                letterSpacing: .15,
                color: demo ? p.ink : p.ink.withValues(alpha: .85),
              ),
            ),
          ),
        ),
      ),
    );
    if (!demo) return area;
    return Row(
      children: [
        _Arrow(next: false, enabled: true, move: move),
        Expanded(child: area),
        _Arrow(next: true, enabled: true, move: move),
      ],
    );
  }
}

class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.covers,
    required this.selected,
    required this.select,
    required this.open,
  });
  final List<Spine> covers;
  final int selected;
  final ValueChanged<int> select;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, b) {
      final width = math.min(
        b.maxWidth * .64,
        math.max(85.0, (b.maxHeight - 53) * .672),
      );
      final slot = math.max(width + b.maxWidth * .083, b.maxWidth * .58);
      return _Volumes(
        key: ValueKey((covers.length, b.maxWidth.round(), slot.round())),
        fraction: slot / b.maxWidth,
        width: width,
        selected: selected,
        covers: covers,
        select: select,
        open: open,
      );
    },
  );
}

class _Volumes extends StatefulWidget {
  const _Volumes({
    super.key,
    required this.fraction,
    required this.width,
    required this.selected,
    required this.covers,
    required this.select,
    required this.open,
  });
  final double fraction, width;
  final int selected;
  final List<Spine> covers;
  final ValueChanged<int> select;
  final VoidCallback open;
  @override
  State<_Volumes> createState() => _VolumesState();
}

class _VolumesState extends State<_Volumes> {
  int get length => widget.covers.length;
  int get first => length == 1 ? 0 : length * 500 + widget.selected;
  late final PageController _pages = PageController(
    initialPage: first,
    viewportFraction: widget.fraction,
    keepPage: false,
  );
  int get current =>
      _pages.hasClients ? (_pages.page ?? first.toDouble()).round() : first;
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (MediaQuery.disableAnimationsOf(context) || (i - current).abs() > 1) {
      _pages.jumpToPage(i);
    } else {
      _pages.animateToPage(
        i,
        duration: const Duration(milliseconds: 385),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void didUpdateWidget(_Volumes old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected || !_pages.hasClients) return;
    final here = current;
    if (here % length == widget.selected) return;
    var d = widget.selected - here % length;
    if (d.abs() > length / 2) d -= d.sign * length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.hasClients) _go(here + d);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return PageView.builder(
      controller: _pages,
      itemCount: length == 1 ? 1 : null,
      physics: length == 1
          ? const NeverScrollableScrollPhysics()
          : const BouncingScrollPhysics(),
      onPageChanged: (i) {
        if (widget.selected == i % length) return;
        HapticFeedback.selectionClick();
        widget.select(i % length);
      },
      itemBuilder: (context, i) {
        final c = widget.covers[i % length];
        return AnimatedBuilder(
          animation: _pages,
          child: RepaintBoundary(
            child: Jacket(title: c.title, scene: c.scene),
          ),
          builder: (context, child) {
            final page =
                _pages.hasClients && _pages.position.hasContentDimensions
                ? _pages.page ?? first.toDouble()
                : first.toDouble();
            final d = (i - page).clamp(-1.0, 1.0);
            final active = i == page.round();
            return ExcludeSemantics(
              excluding: !active,
              child: Semantics(
                label: active ? '打开作品' : null,
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => active ? widget.open() : _go(i),
                  child: Center(
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, .0009)
                        ..rotateY(reduce ? 0 : -d * .31)
                        ..scaleByDouble(
                          1 - .135 * d.abs(),
                          1 - .135 * d.abs(),
                          1,
                          1,
                        ),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SizedBox(width: widget.width, child: child),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
