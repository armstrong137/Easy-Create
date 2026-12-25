import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/content_font.dart';
import '../../data/database/app_database.dart';
import '../../data/providers.dart';
import '../home/home_page.dart' show inspirationPoolProvider;

const _sea = Color(0xff081828);
const _ivory = Color(0xfffff3d9);
const _amber = Color(0xffffd18b);
const _tide = Color(0xff87dcd9);

class NightBottles extends ConsumerStatefulWidget {
  const NightBottles({
    super.key,
    this.destination,
    this.chapterId,
    this.sectionId,
    this.capture = false,
  });

  final String? destination;
  final int? chapterId;
  final int? sectionId;
  final bool capture;

  @override
  ConsumerState<NightBottles> createState() => _NightBottlesState();
}

class _NightBottlesState extends ConsumerState<NightBottles> {
  String? _query;

  Future<void> _open({Inspiration? note, List<Inspiration>? pool}) async {
    FocusScope.of(context).unfocus();
    final delivered = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _Letter(target: widget, original: note, pool: pool),
      ),
    );
    if (mounted && delivered != null) Navigator.pop(context, delivered);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.capture) return _Letter(target: widget);
    final notes = ref.watch(inspirationPoolProvider);
    final search = _query != null;
    return Scaffold(
      backgroundColor: _sea,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                const BackButton(color: _ivory),
                Expanded(
                  child: search
                      ? TextField(
                          autofocus: true,
                          onChanged: (text) => setState(
                            () => _query = text.trim().toLowerCase(),
                          ),
                          style: const TextStyle(color: _ivory),
                          decoration: const InputDecoration(
                            hintText: '搜索灵感',
                            border: InputBorder.none,
                          ),
                        )
                      : const Text(
                          '漂流瓶',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _ivory,
                            fontSize: 20,
                            letterSpacing: 3,
                          ),
                        ),
                ),
                IconButton(
                  tooltip: search ? '收起搜索' : '搜索灵感',
                  icon: Icon(
                    search ? Icons.close_rounded : Icons.search_rounded,
                    color: _ivory,
                  ),
                  onPressed: () => setState(() => _query = search ? null : ''),
                ),
              ],
            ),
            Expanded(
              child: notes.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => Center(
                  child: TextButton(
                    onPressed: () => ref.invalidate(inspirationPoolProvider),
                    child: const Text('灵感暂时读不到，点击重试'),
                  ),
                ),
                data: _shore,
              ),
            ),
            if (!search)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _amber,
                    foregroundColor: _sea,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => _open(),
                  icon: const Icon(Icons.draw_outlined, size: 21),
                  label: const Text(
                    '记下灵感',
                    style: TextStyle(fontSize: 17, letterSpacing: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _shore(List<Inspiration> pool) {
    final query = _query;
    final notes = query == null || query.isEmpty
        ? pool
        : pool
              .where((note) => note.content.toLowerCase().contains(query))
              .toList();
    if (query != null && notes.isEmpty) {
      return const Center(
        child: Text('没有找到灵感', style: TextStyle(color: _ivory)),
      );
    }
    return ListView.builder(
      key: ValueKey(query),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: notes.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          if (notes.isEmpty) return _horizon(pool);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (query == null) _horizon(pool),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
                child: Text(
                  '${query == null ? "全部灵感" : "找到灵感"}  ·  ${notes.length}',
                  style: const TextStyle(color: _tide, letterSpacing: 1.5),
                ),
              ),
            ],
          );
        }
        final note = notes[index - 1];
        final date = note.createdAt.toLocal();
        return InkWell(
          key: ValueKey('拾取灵感${note.id}'),
          onTap: () => _open(note: note),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.symmetric(vertical: 17),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0x22b5dbdf))),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 48,
                  child: Text(
                    '${date.month} / ${date.day}',
                    style: const TextStyle(
                      color: Color(0xffa6bcc7),
                      fontSize: 13,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    contentExcerpt(note.content, query ?? ''),
                    style: contentTextStyle(
                      text: note.content,
                      fontSize: 17,
                      color: _ivory,
                      height: 1.55,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0x88fff3d9),
                  size: 19,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _horizon(List<Inspiration> pool) {
    final ready = pool.length >= 2;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned.fill(
          child: Image.asset('assets/textures/isle.png', fit: BoxFit.cover),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_sea, Colors.transparent, Color(0x77081828), _sea],
                stops: [0, .22, .55, 1],
              ),
            ),
          ),
        ),
        Column(
          children: [
            SizedBox(
              height:
                  MediaQuery.sizeOf(context).height *
                  (pool.isEmpty ? .30 : .11),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () => ready ? _open(pool: pool) : _open(),
              child: RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 870),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) => CustomPaint(
                    size: const Size(224, 72),
                    painter: _Drift(t, ready),
                  ),
                ),
              ),
            ),
            if (ready)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xdd0b2336),
                  foregroundColor: _amber,
                  side: const BorderSide(color: Color(0x88ffd18b)),
                  minimumSize: const Size(154, 48),
                ),
                icon: const Icon(Icons.auto_awesome_outlined, size: 19),
                onPressed: () => _open(pool: pool),
                label: const Text(
                  '两瓶相遇',
                  style: TextStyle(fontSize: 17, letterSpacing: 1.5),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Text(
                ready
                    ? '随机拾起两条灵感，写出它们的联系'
                    : pool.isEmpty
                    ? '海面还很安静。\n把第一个念头装进瓶子吧。'
                    : '再记一条灵感，让两瓶相遇',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _ivory,
                  height: 1.8,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// 只在入场时让玻璃瓶随潮靠拢，停稳后不再刷新。
class _Drift extends CustomPainter {
  const _Drift(this.t, this.pair);
  final double t;
  final bool pair;

  @override
  void paint(Canvas canvas, Size size) {
    final flask = Path()
      ..moveTo(-4, -21)
      ..lineTo(-4, -12)
      ..cubicTo(-4, -8, -11, -10, -11, -3)
      ..lineTo(-11, 15)
      ..quadraticBezierTo(-11, 21, -5, 21)
      ..lineTo(5, 21)
      ..quadraticBezierTo(11, 21, 11, 15)
      ..lineTo(11, -3)
      ..cubicTo(11, -10, 4, -8, 4, -12)
      ..lineTo(4, -21)
      ..close();
    for (final sign in pair ? [-1.0, 1.0] : [1.0]) {
      final tint = sign > 0 ? _amber : _tide;
      final brush = Paint();
      canvas.save();
      final x = pair ? sign * (25 + (1 - t) * 54) : 0.0;
      canvas.translate(size.width / 2 + x, 30 + 6 * sin(t * pi * 2 + sign));
      canvas.rotate(sign * (.44 + .26 * (1 - t)));
      canvas.drawCircle(
        Offset.zero,
        35,
        Paint()
          ..shader = RadialGradient(
            colors: [tint.withAlpha(116), tint.withAlpha(0)],
          ).createShader(const Rect.fromLTWH(-35, -35, 70, 70)),
      );
      canvas.drawPath(flask, brush..color = const Color(0xdd052639));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -26, 8, 6),
          const Radius.circular(1),
        ),
        brush..color = const Color(0xffdc925b),
      );
      canvas.drawLine(
        const Offset(-6, -21),
        const Offset(6, -21),
        brush
          ..color = tint
          ..strokeWidth = 3,
      );
      canvas.drawPath(
        flask,
        brush
          ..strokeWidth = 1.4
          ..style = PaintingStyle.stroke,
      );
      canvas.drawLine(
        const Offset(-8, -1),
        const Offset(-8, 12),
        brush..color = tint.withAlpha(140),
      );
      canvas.rotate(-.3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-5, -5, 10, 19),
          const Radius.circular(2),
        ),
        brush
          ..color = _ivory
          ..style = PaintingStyle.fill,
      );
      canvas.drawLine(
        const Offset(-6, 4),
        const Offset(6, 4),
        brush..color = const Color(0xffb76132),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Drift old) => t != old.t || pair != old.pair;
}

class _Letter extends ConsumerStatefulWidget {
  const _Letter({required this.target, this.original, this.pool});

  final NightBottles target;
  final Inspiration? original;
  final List<Inspiration>? pool;

  @override
  ConsumerState<_Letter> createState() => _LetterState();
}

class _LetterState extends ConsumerState<_Letter> {
  late final TextEditingController _text;
  late String _initial;
  bool _saving = false;
  bool _dirty = false;
  int? _first;
  int? _second;

  bool get _mix => widget.pool != null;

  @override
  void initState() {
    super.initState();
    _initial = widget.original?.content ?? '';
    _text = TextEditingController(text: _initial);
    if (_mix) _shuffle();
  }

  // 抽两张不同的原稿。换一组时避免原地重复，两张时交换开头和结尾。
  void _shuffle() {
    final pool = widget.pool!;
    final random = Random();
    int except(int? previous, int length) {
      if (previous == null) return random.nextInt(length);
      final roll = random.nextInt(length - 1);
      return roll < previous ? roll : roll + 1;
    }

    final start = except(_first, pool.length);
    var end = except(start, pool.length);
    if (pool.length > 2 && start == _second && end == _first) {
      end = (end + 1) % pool.length;
      if (end == start) end = (end + 1) % pool.length;
    }
    _first = start;
    _second = end;
    final opening = pool[start].content;
    _initial = '$opening\n\n\n\n${pool[end].content}';
    _text.value = TextEditingValue(
      text: _initial,
      selection: TextSelection.collapsed(offset: opening.length + 2),
    );
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (_saving) return;
    if (_dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('放弃还没有保存的文字？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('继续写'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('放弃'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> _save({bool send = false}) async {
    if (_saving) return;
    final draft = _text.text;
    if (draft.trim().isEmpty) {
      _message('请先写点什么');
      return;
    }
    setState(() => _saving = true);
    final notes = ref.read(inspirationRepositoryProvider);
    final target = widget.target;
    try {
      // 先写后送共用事务，目标消失时回滚，避免重复写入或误改原稿。
      final id = await ref.read(appDatabaseProvider).transaction(() async {
        final original = widget.original;
        final id = original?.id ?? (await notes.addInspiration(draft)).id;
        if (original != null) {
          await notes.updateContent(
            id,
            draft,
            expectedContent: original.content,
          );
        }
        if (send) {
          final section = target.sectionId;
          if (section != null) {
            await notes.assignToSection(id, section);
          } else {
            await notes.assignToChapter(id, target.chapterId!);
          }
        }
        return id;
      });
      if (!mounted) return;
      if (!send) _message(_mix ? '已另存为新灵感，原稿已保留' : '灵感已保存');
      Navigator.pop(context, send ? id : null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _message(send ? '送入失败，文字仍在这里' : '未能保存，请保留文字再试');
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(24, 0, 24, 84),
          backgroundColor: const Color(0xff194052),
          content: Text(
            text,
            style: const TextStyle(color: _ivory),
            textAlign: TextAlign.center,
          ),
          duration: const Duration(milliseconds: 1350),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final canSend =
        target.destination != null &&
        (target.chapterId != null || target.sectionId != null);
    return PopScope<int>(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave();
      },
      child: Scaffold(
        backgroundColor: _sea,
        body: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: _ivory),
                    tooltip: '关闭',
                    onPressed: _leave,
                  ),
                  Expanded(
                    child: Text(
                      _mix
                          ? '两瓶相遇'
                          : widget.original != null
                          ? '瓶中信'
                          : '记下灵感',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _ivory,
                        fontSize: 19,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _saving ? null : () => _save(),
                    child: Text(
                      _saving
                          ? '保存中'
                          : _mix
                          ? '另存'
                          : '保存',
                      style: const TextStyle(color: _amber, fontSize: 16),
                    ),
                  ),
                ],
              ),
              if (_mix)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 12, 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          '在两段之间写下转折，原稿会保留',
                          style: TextStyle(color: _tide, fontSize: 14),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _dirty || _saving
                            ? null
                            : () => setState(_shuffle),
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                        label: const Text('换一组'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: TextField(
                  key: const Key('瓶中正文'),
                  controller: _text,
                  autofocus: widget.original == null,
                  readOnly: _saving,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  cursorColor: _amber,
                  style: const TextStyle(
                    color: _ivory,
                    fontSize: 20,
                    height: 1.85,
                    letterSpacing: 1,
                  ),
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.fromLTRB(25, 16, 25, 12),
                    hintText: '刚刚，你想到了什么？',
                    hintStyle: TextStyle(color: Color(0xff9bafbb)),
                    border: InputBorder.none,
                  ),
                  onChanged: (value) {
                    final dirty = value != _initial;
                    if (dirty != _dirty) setState(() => _dirty = dirty);
                  },
                ),
              ),
              if (canSend)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _save(send: true),
                    style: FilledButton.styleFrom(
                      foregroundColor: _sea,
                      backgroundColor: _amber,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      '送入  ${target.destination}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
