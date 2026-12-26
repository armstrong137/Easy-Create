import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';

const _scenes = ['whale', 'isle', 'train'];
final _end = RegExp(
  r'''(?:[。！？!?；;…]+|\.(?!\w)|[\r\n]+)[。！？!?….”’"』」）】》]*\s*''',
);

/// 仅按显示需要切句，保留原文和标点。长句优先在逗号、空格处换幕。
List<String> cinemaCaptions(String source) {
  final cues = <String>[];
  void append(String sentence) {
    if (sentence.length <= 22) {
      cues.add(sentence);
      return;
    }
    final chars = sentence.characters.toList();
    var start = 0;
    while (start < chars.length) {
      var width = 0;
      var pause = start;
      var end = start;
      while (end < chars.length) {
        final ch = chars[end];
        if (width >= 44 && !'，、：。！？…,.!?。”’」』）》'.contains(ch)) break;
        width += ch.codeUnitAt(0) < 128 ? 1 : 2;
        end++;
        if (width >= 20 && '，、：,: \t'.contains(ch)) pause = end;
      }
      if (end < chars.length && pause > start) end = pause;
      cues.add(chars.getRange(start, end).join());
      start = end;
    }
  }

  var start = 0;
  for (final stop in _end.allMatches(source)) {
    append(source.substring(start, stop.end));
    start = stop.end;
  }
  if (start < source.length) append(source.substring(start));
  return cues;
}

typedef _Cue = ({int card, String text, int scene});

/// 读取打开时的书稿快照，只有明确点按回稿才向上一页返回卡号。
class NightCinema extends StatefulWidget {
  const NightCinema({
    super.key,
    required this.title,
    required this.cards,
    required this.headings,
    this.startId,
    this.backdrop = 0,
    this.demo = false,
  });

  final String title;
  final List<Inspiration> cards;
  final Map<int, String> headings;
  final int? startId;
  final int backdrop;
  final bool demo;

  @override
  State<NightCinema> createState() => _NightCinemaState();
}

class _NightCinemaState extends State<NightCinema>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _cues = <_Cue>[];
  late final _clock = AnimationController(
    vsync: this,
    // 系统减弱动效时关闭淡入淡出，不能把阅读时钟一起加速。
    animationBehavior: AnimationBehavior.preserve,
  )..addStatusListener(_advance);

  int _index = 0;
  bool _playing = false;
  bool _seeking = false;
  bool _resume = false;
  double _speed = 1;
  _Cue get _cue => _cues[_index];
  bool get _finished => _index == _cues.length - 1 && _clock.isCompleted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    var scene = -1;
    for (final card in widget.cards) {
      var n = 0;
      for (final caption in cinemaCaptions(card.content)) {
        final text = caption.trim();
        if (text.isEmpty) continue;
        if (n++ % 6 == 0) scene++;
        _cues.add((card: card.id, text: text, scene: scene));
      }
    }
    if (_cues.isEmpty) return;
    final start = _cues.indexWhere((cue) => cue.card == widget.startId);
    if (start >= 0) _index = start;
    _firstScene = _cue.scene;
    _playing = true;
    _play();
  }

  late final int _firstScene;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _resume = false;
    if (_playing) _toggle();
  }

  void _play() {
    final length = _cue.text.characters.length;
    _clock.duration = Duration(
      milliseconds: ((1500 + length * 130).clamp(2400, 7200) / _speed).round(),
    );
    _clock.forward();
  }

  void _advance(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_playing) return;
    if (_finished) {
      setState(() => _playing = false);
    } else {
      _jump(_index + 1);
    }
  }

  void _jump(int index, [double progress = 0]) {
    if (index < 0 || index >= _cues.length) return;
    _clock.stop();
    setState(() {
      _index = index;
      _clock.value = progress;
      if (_playing) _play();
    });
  }

  void _toggle() {
    if (_finished) {
      _playing = true;
      _jump(0);
      return;
    }
    setState(() {
      _playing = !_playing;
      if (_playing) {
        _play();
      } else {
        _clock.stop();
      }
    });
  }

  void _seek(double position) {
    final index = position.floor().clamp(0, _cues.length - 1);
    _jump(index, position - index);
  }

  @override
  Widget build(BuildContext context) {
    final fade = _seeking || MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 350);
    final scene = _cues.isEmpty
        ? 0
        : (widget.demo
                  ? widget.backdrop
                  : _cue.scene - _firstScene + widget.backdrop) %
              _scenes.length;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: AnimatedSwitcher(
                duration: fade * 2,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                child: Image.asset(
                  'assets/textures/${_scenes[scene]}.png',
                  key: ValueKey(scene),
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.expand(),
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xb3000000),
                    Colors.transparent,
                    Color(0x15000000),
                    Color(0xc5000000),
                    Colors.black,
                  ],
                  stops: [0, .2, .43, .77, 1],
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 16, 6),
                    child: Row(
                      children: [
                        _control(
                          '退出放映',
                          CupertinoIcons.xmark,
                          () => Navigator.pop(context),
                          size: 18,
                          close: true,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (_cues.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 118),
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () =>
                                  Navigator.pop<int>(context, _cue.card),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      CupertinoIcons.square_pencil,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      widget.demo ? '从这里续写' : '回到原稿',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_cues.isEmpty)
                    const Expanded(
                      child: Center(
                        child: Text(
                          '还没有可以放映的文字',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    )
                  else ...[
                    Expanded(child: _screen(fade)),
                    _transport(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _screen(Duration fade) {
    final heading = widget.headings[_cue.card] ?? '';
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = (bounds.maxWidth - 52).clamp(1.0, 560.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapUp: (tap) {
            final x = tap.localPosition.dx / bounds.maxWidth;
            if (x < .25 && _index > 0) {
              _jump(_index - 1);
            } else if (x > .75 && _index < _cues.length - 1) {
              _jump(_index + 1);
            } else {
              _toggle();
            }
          },
          onHorizontalDragEnd: (drag) {
            final velocity = drag.primaryVelocity ?? 0;
            if (velocity.abs() > 80) _jump(_index - velocity.sign.toInt());
          },
          onLongPress: () => Navigator.pop<int>(context, _cue.card),
          child: Align(
            alignment: const Alignment(0, .77),
            child: AnimatedSwitcher(
              duration: fade,
              switchInCurve: const Interval(.45, 1, curve: Curves.easeOut),
              switchOutCurve: const Interval(.45, 1, curve: Curves.easeOut),
              child: FittedBox(
                key: ValueKey(_index),
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (heading.isNotEmpty) ...[
                        Text(
                          heading,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xccffffff),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            letterSpacing: .5,
                            shadows: [Shadow(blurRadius: 6)],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      Text(
                        _cue.text,
                        textAlign: TextAlign.center,
                        style: contentTextStyle(
                          text: _cue.text,
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                          fontSize:
                              (width /
                                      (_cue.text.characters.length <= 16
                                          ? _cue.text.characters.length.clamp(
                                                  13,
                                                  16,
                                                ) +
                                                0.6
                                          : 13))
                                  .clamp(19, 28),
                          height: 1.65,
                          letterSpacing: .7,
                          shadows: const [Shadow(blurRadius: 8)],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _control(
    String label,
    IconData icon,
    VoidCallback? action, {
    double size = 25,
    bool close = false,
  }) {
    final glyph = Icon(
      icon,
      size: size,
      color: action == null ? Colors.white30 : Colors.white,
    );
    return Tooltip(
      message: label,
      child: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: Size.square(size > 30 ? 60 : 48),
        onPressed: action,
        child: close
            ? DecoratedBox(
                decoration: const BoxDecoration(
                  color: Colors.white24,
                  shape: BoxShape.circle,
                ),
                child: Padding(padding: const EdgeInsets.all(9), child: glyph),
              )
            : glyph,
      ),
    );
  }

  Widget _transport() {
    final total = _cues.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 570),
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _clock,
                  builder: (context, _) => SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: _seeking ? 8 : 5,
                      trackShape: const RoundedRectSliderTrackShape(),
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white30,
                      overlayShape: SliderComponentShape.noOverlay,
                      thumbColor: Colors.white,
                      thumbShape: RoundSliderThumbShape(
                        enabledThumbRadius: _seeking ? 6 : 2.5,
                      ),
                    ),
                    child: Slider(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      value: _index + _clock.value,
                      max: total.toDouble(),
                      semanticFormatterCallback: (value) =>
                          '第 ${(value.floor() + 1).clamp(1, total)} 句，共 $total 句',
                      onChangeStart: (_) {
                        _resume = _playing;
                        _playing = false;
                        _seeking = true;
                        _clock.stop();
                      },
                      onChanged: _seek,
                      onChangeEnd: (_) {
                        setState(() {
                          _seeking = false;
                          _playing = _resume && !_finished;
                          if (_playing) _play();
                        });
                      },
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      setState(() {
                        _speed = _speed == 1.5 ? .75 : _speed + .25;
                        if (_playing) _play();
                      });
                    },
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _speed == 1 ? '1×' : '$_speed×',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                _control(
                  '上一句',
                  CupertinoIcons.backward_fill,
                  _index == 0 ? null : () => _jump(_index - 1),
                ),
                _control(
                  _finished
                      ? '重新放映'
                      : _playing
                      ? '暂停'
                      : '继续放映',
                  _finished
                      ? CupertinoIcons.arrow_counterclockwise
                      : _playing
                      ? CupertinoIcons.pause_fill
                      : CupertinoIcons.play_fill,
                  _toggle,
                  size: 37,
                ),
                _control(
                  '下一句',
                  CupertinoIcons.forward_fill,
                  _index == total - 1 ? null : () => _jump(_index + 1),
                ),
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${_index + 1} / $total',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 14,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
