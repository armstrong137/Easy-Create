import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:novel_app/main.dart' as app;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_app/core/carpet_constants.dart';
import 'package:novel_app/data/database/app_database.dart' show Inspiration;
import 'package:novel_app/presentation/home/home_page.dart' show HomePage;
import 'package:novel_app/presentation/outline/label_layout.dart';
import 'package:novel_app/presentation/outline/magic_carpet.dart'
    show carpetDragging;
import 'package:novel_app/presentation/outline/outline_page.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:novel_app/presentation/outline/manuscript.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'book.dart';
import 'branches.dart';
import 'sprouting.dart';

const _song = TextStyle(
  fontFamily: 'ChapterSong',
  fontFamilyFallback: ['ChapterSongHan', 'EasyCreateBrand'],
  fontWeight: FontWeight.w600,
);
const _type = TextTheme(
  displayLarge: _song,
  displayMedium: _song,
  displaySmall: _song,
  headlineLarge: _song,
  headlineMedium: _song,
  headlineSmall: _song,
  titleLarge: _song,
  titleMedium: _song,
  titleSmall: _song,
  bodyLarge: _song,
  bodyMedium: _song,
  bodySmall: _song,
  labelLarge: _song,
  labelMedium: _song,
  labelSmall: _song,
);

Future<void> main() => app.runWithLibrary(const TouchApp());

class TouchApp extends StatelessWidget {
  const TouchApp({super.key}) : home = null;
  const TouchApp.library({super.key, this.home = const HomePage()});
  final Widget? home;

  static Widget _tree(OutlineTreeData? data) => Theme(
    data: ThemeData(
      textTheme: _type,
      primaryTextTheme: _type,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff704420),
        primary: const Color(0xff765021),
      ),
    ),
    child: TouchTree(key: ValueKey(data?.controller.novelId), data: data),
  );

  @override
  Widget build(BuildContext context) {
    final shell = app.NovelApp(
      captureFace: const CustomPaint(
        size: Size.square(46),
        painter: _PenFace(),
      ),
      home: home ?? _tree(null),
    );
    if (home == null) return shell;
    return ProviderScope(
      overrides: [outlineTreeBuilderProvider.overrideWithValue(_tree)],
      child: shell,
    );
  }
}

String numeral(int n) {
  const digits = '零一二三四五六七八九';
  if (n < 10) return digits[n];
  if (n < 100) {
    return '${n < 20 ? '' : digits[n ~/ 10]}十${n % 10 == 0 ? '' : digits[n % 10]}';
  }
  return n.toString();
}

class TouchTree extends StatefulWidget {
  const TouchTree({super.key, this.data});
  final OutlineTreeData? data;
  @override
  State<TouchTree> createState() => _TouchTreeState();
}

class _TouchTreeState extends State<TouchTree> with TickerProviderStateMixin {
  final boardKey = GlobalKey();
  final pressed = ValueNotifier<BranchId?>(null);
  final labels = <BranchId, PlacedLabel>{};

  void syncOutline({required bool initial}) {
    final data = widget.data;
    if (data == null) return;
    final previous = labels.keys.toSet();
    labels.clear();
    book.syncChapters(
      data.outline.map((c) => c.chapter.id),
      data.controller.focusedChapterId,
    );
    for (final row in data.outline) {
      final c = row.chapter.id;
      labels[(c, 0)] = PlacedLabel(text: row.chapter.title, chapterId: c);
      book
          .sectionsOf(c)
          .sync(
            row.sections.map((s) => s.id),
            data.controller.focusedSectionId(c),
          );
      for (final s in row.sections) {
        labels[(c, s.id)] = PlacedLabel(text: s.title, sectionId: s.id);
      }
    }
    if (initial) {
      if (labels.isNotEmpty) finishIntro();
      return;
    }
    if (previous.isNotEmpty && labels.isEmpty && sapling == null) load();
    for (final id in previous.difference(labels.keys.toSet())) {
      births.remove(id)?.dispose();
    }
    for (final id in labels.keys.where((id) => !previous.contains(id))) {
      grow(id);
    }
  }

  @override
  void didUpdateWidget(covariant TouchTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    syncOutline(initial: false);
  }

  void syncFocus() {
    final controller = widget.data?.controller;
    if (controller == null || chapter == 0) return;
    controller.focusChapter(chapter, animate: false);
    if (section != 0) controller.focusSection(chapter, section, animate: false);
  }

  Iterable<(int, BranchId)> get seats sync* {
    if (mode == 'A') {
      for (var i = 0; i < slots.length; i++) {
        yield (i, i < 2 ? (i + 1, 0) : ((i - 2) ~/ 2 + 1, (i - 2) % 2 + 1));
      }
      return;
    }
    yield* book.placements;
  }

  Future<void> choose(BranchId id, {bool focusOnly = false}) async {
    if (mode == 'A') return;
    mark(id.$2 == 0 ? '点章' : '点节');
    if (widget.data case final data?) {
      final label = labels[id];
      if (label == null) return;
      setState(() {
        book.chapters.select(id.$1);
        if (id.$2 != 0) book.sections!.select(id.$2);
        syncFocus();
      });
      if (!focusOnly) data.open(label);
      return;
    }
    if (!focusOnly && id.$2 == 0 && id.$1 == chapter) {
      var value = chapterName;
      final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('章节名称'),
          content: TextFormField(
            style: _song,
            initialValue: value,
            autofocus: true,
            onChanged: (s) => value = s,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, value.trim()),
              child: const Text('保存'),
            ),
          ],
        ),
      );
      if (mounted && name != null && name.isNotEmpty) {
        setState(() => names[id.$1] = name);
      }
      return;
    }
    setState(() {
      if (id.$2 == 0) {
        book.chapters.select(id.$1);
      } else {
        book.chapters.select(id.$1);
        book.sections!.select(id.$2);
      }
    });
    if (!focusOnly && id.$2 != 0) write();
  }

  BranchId? cardAt(Offset point) {
    final box = boardKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final local = box.globalToLocal(point);
    for (final (i, id) in seats) {
      if (progress(id).value > .65 &&
          slots[i].paper.inflate(11).contains(local)) {
        return id;
      }
    }
    return null;
  }

  Future<void> confirmDelete(BranchId id) async {
    if (mode == 'A' || progress(id).value < 1) return;
    if (widget.data case final data?) {
      final label = labels[id];
      if (label != null) data.hold(label);
      return;
    }
    final owner = chapterTitle(id.$1);
    final isChapter = id.$2 == 0;
    final title = isChapter ? owner : sectionTitle(id);
    final ink = _song.copyWith(color: const Color(0xff503420));
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xfffff0d4),
        title: Text('删除《$title》？', style: ink),
        content: Text(
          isChapter
              ? '所属作品：《永夜》。本章的 ${book.sectionsOf(id.$1).count} 个小节及其试写将一并删除。'
              : '所属章：《$owner》。该小节及其试写将一并删除。',
          style: ink,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('取消', style: ink),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('确认删除', style: ink),
          ),
        ],
      ),
    );
    if (!mounted || yes != true) return;
    setState(() {
      book.remove(id);
      if (isChapter) names.remove(id.$1);
      drafts.removeWhere(
        (key, _) => isChapter
            ? key.startsWith('${id.$1}/')
            : key == '${id.$1}/${id.$2}',
      );
      for (final key
          in births.keys
              .where((key) => key == id || (isChapter && key.$1 == id.$1))
              .toList()) {
        births.remove(key)!.dispose();
      }
    });
    mark(isChapter ? '删除章' : '删除节');
  }

  int? blankOwner;
  final doubleTargets = <bool, BranchId?>{};

  final book = Book();
  final names = <int, String>{};
  String mode = 'C';
  void selectMode(String next) {
    for (final c in births.values) {
      c.dispose();
    }
    births.clear();
    finishIntro();
    setState(() {
      mode = next;
      meter = false;
      overview = false;
    });
    mark('进入模式');
  }

  final births = <BranchId, AnimationController>{};
  final drafts = <String, String>{},
      frames = <Map<String, int>>[],
      actions = <Map<String, Object>>[];
  final text = TextEditingController();
  late final AnimationController intro;
  late final List<AnimationController> swings;
  bool showIntro = true;
  void finishIntro() {
    showIntro = false;
    intro.stop();
  }

  ui.Image? bare, reference, sapling, soil;
  List<ui.Image> branches = const [];
  static const _trunkEnd = .48;
  BranchId? firstBirth;
  bool fromBud = false;
  int get chapter => book.chapters.selected;
  int get section => book.sections?.selected ?? 0;
  bool meter = false, overview = false;
  String? editing, loadError;
  String chapterTitle(int id) {
    if (widget.data != null) return labels[(id, 0)]!.text;
    final ordinal = mode == 'A' ? id : book.chapters.ordinal(id);
    final label = ordinal == 1 ? '引子' : '第${numeral(ordinal - 1)}章';
    return mode == 'A' ? label : names[id] ?? label;
  }

  String sectionTitle(BranchId id) {
    if (widget.data != null) return labels[id]!.text;
    final number = mode == 'A' ? id.$2 : book.sectionsOf(id.$1).ordinal(id.$2);
    return '第${numeral(number)}节';
  }

  String get chapterName => chapter == 0 ? '' : chapterTitle(chapter);
  String get sectionName =>
      section == 0 ? '' : sectionTitle((chapter, section));
  Widget _withCount(BranchId id, Widget label) {
    final count = widget.data?.inspirationCount(labels[id]!) ?? 0;
    if (count == 0) return label;
    final left = id.$2 == 0;
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        label,
        Positioned(
          top: -25,
          left: left ? -33 : null,
          right: left ? null : -33,
          child: IgnorePointer(
            child: Container(
              key: ValueKey(('灵感数', id)),
              alignment: Alignment.center,
              constraints: const BoxConstraints(minWidth: 36),
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: const Color(0xffed3935),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xfffff4e4), width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x263a160c),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                '$count',
                semanticsLabel: '$count 条灵感',
                style: const TextStyle(
                  inherit: false,
                  fontSize: 25,
                  height: 1,
                  fontFamily: 'Roboto',
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Animation<double> progress(BranchId id) {
    final birth = births[id];
    if (birth == null) return kAlwaysCompleteAnimation;
    return id == firstBirth
        ? birth.drive(CurveTween(curve: const Interval(_trunkEnd, 1)))
        : birth;
  }

  @override
  void initState() {
    super.initState();
    // 即使首帧资源还没有解码就离开，也要能够安全释放动画。
    intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2360),
    );
    swings = List.generate(
      3,
      (_) => AnimationController.unbounded(vsync: this),
    );
    syncOutline(initial: true);
    mark('进入模式');
    if (widget.data == null) {
      SchedulerBinding.instance.addTimingsCallback(timings);
    }
    load();
  }

  Future<ui.Image> read(String name) {
    // 共用 Flutter 有容量上限的图片缓存。页面仅持有本次监听收到的图像句柄。
    final stream = ExactAssetImage(
      'assets/$name.png',
    ).resolve(ImageConfiguration.empty);
    final result = Completer<ui.Image>();
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        result.complete(info.image);
      },
      onError: (error, stack) {
        stream.removeListener(listener);
        result.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    return result.future;
  }

  Future<void> load() async {
    try {
      // 旧书直接恢复树和枝牌，不下载幼苗与成树时间图，也不等待生长着色器。
      if (chapter == 0) {
        // 土壤已离线合成，首帧无需在手机上创建离屏画布。
        final [first, ground] = await Future.wait([
          read('sapling'),
          read('soil'),
        ], cleanUp: (image) => image.dispose());
        if (!mounted) {
          first.dispose();
          ground.dispose();
          return;
        }
        setState(() {
          sapling = first;
          soil = ground;
        });
        if (showIntro) {
          intro.forward().then((_) {
            if (mounted) setState(finishIntro);
          });
        }
      }
      final loadTree = bare == null;
      final images = await Future.wait([
        if (loadTree) read('six-base'),
        if (loadTree)
          for (final slot in slots) read(slot.asset),
        if (loadTree && widget.data == null) read('six'),
      ], cleanUp: (image) => image.dispose());
      if (!mounted) {
        for (final i in images) {
          i.dispose();
        }
        return;
      }
      setState(() {
        if (loadTree) {
          bare = images.first;
          branches = images.sublist(1, 1 + slots.length);
          if (widget.data == null) reference = images[1 + slots.length];
        }
      });
      for (final entry in births.entries) {
        if (!entry.value.isAnimating) startBranch(entry.key, entry.value);
      }
    } catch (e) {
      if (mounted) setState(() => loadError = '$e');
    }
  }

  void timings(List<ui.FrameTiming> batch) {
    for (final f in batch) {
      frames.add({
        'vsyncUs': f.timestampInMicroseconds(ui.FramePhase.vsyncStart),
        'buildUs': f.buildDuration.inMicroseconds,
        'rasterUs': f.rasterDuration.inMicroseconds,
        'totalUs': f.totalSpan.inMicroseconds,
      });
    }
    if (frames.length > 6000) frames.removeRange(0, frames.length - 6000);
  }

  void mark(String action) {
    if (widget.data != null) return;
    actions.add({
      'action': action,
      'mode': mode,
      'timeUs': developer.Timeline.now,
    });
    if (actions.length > 6000) actions.removeAt(0);
  }

  void add(bool isLeft) {
    if (mode == 'A') return;
    if (!isLeft && chapter == 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('先双击左侧长出引子'),
            duration: Duration(milliseconds: 1200),
          ),
        );
      return;
    }
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    if (widget.data case final data?) {
      if (isLeft) {
        data.addChapter();
      } else {
        data.addSection(chapter);
      }
      return;
    }
    setState(() => grow(isLeft ? book.addChapter() : book.addSection()!));
  }

  void grow(BranchId id) {
    final isLeft = id.$2 == 0;
    if (isLeft && book.chapters.count == 1) {
      firstBirth = id;
      fromBud = showIntro;
    }
    finishIntro();
    mark(isLeft ? '生长章' : '生长节');
    if (mode == 'B') return;
    final controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: id == firstBirth ? 2040 : 1350),
    );
    births[id] = controller;
    if (branches.isNotEmpty) {
      startBranch(id, controller);
    }
  }

  bool get _growingTrunk => (births[firstBirth]?.value ?? 1) < _trunkEnd;

  void startBranch(BranchId id, AnimationController controller) {
    // 主干落到正式底图后，才启动引子及用户提前创建的其他枝条。
    if (id != firstBirth && _growingTrunk) return;
    if (id == firstBirth) {
      void settleTrunk() {
        if (controller.value < _trunkEnd) return;
        controller.removeListener(settleTrunk);
        setState(() {});
        for (final entry in births.entries) {
          if (entry.key != id && !entry.value.isAnimating) {
            startBranch(entry.key, entry.value);
          }
        }
      }

      controller.addListener(settleTrunk);
    }
    controller.forward().then((_) {
      if (!mounted) return;
      setState(() => births.remove(id));
      controller.dispose();
    });
  }

  void browse(bool isLeft, int delta) {
    if (!isLeft) {
      final owner = dragOwner;
      if (owner != null && book.chapters.visible.contains(owner)) {
        mark('浏览节');
        final before = book.sectionsOf(owner).selected;
        setState(() => book.moveSections(owner, delta));
        if (before != section && widget.data != null) {
          HapticFeedback.selectionClick();
        }
        syncFocus();
      }
      return;
    }
    final window = book.chapters;
    final before = window.selected;
    window.move(delta);
    if (before != window.selected) {
      mark('浏览章');
      if (widget.data != null) HapticFeedback.selectionClick();
      syncFocus();
      setState(() {});
    }
  }

  void write() {
    if (mode == 'A' || section == 0) return;
    mark('试写');
    final key = '$chapter/$section';
    setState(() {
      editing = key;
      text.text = drafts[key] ?? '';
    });
  }

  void back() {
    if (widget.data != null) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      if (editing != null) {
        editing = null;
      } else {
        finishIntro();
        meter = !meter;
      }
    });
  }

  @override
  void dispose() {
    if (widget.data == null) {
      SchedulerBinding.instance.removeTimingsCallback(timings);
    }
    for (final controller in births.values) {
      controller.dispose();
    }
    intro.dispose();
    pressed.dispose();
    text.dispose();
    bare?.dispose();
    reference?.dispose();
    for (final image in branches) {
      image.dispose();
    }
    sapling?.dispose();
    soil?.dispose();
    for (final c in swings) {
      c.dispose();
    }
    super.dispose();
  }

  Widget half(bool isLeft) {
    return Expanded(
      child: Semantics(
        label: isLeft ? '左侧，添加章，上下滑切换章' : '右侧，添加节，上下滑切换节',
        button: true,
        onTap: () => add(isLeft),
        child: GestureDetector(
          key: ValueKey(isLeft ? 'left' : 'right'),
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onDoubleTapDown: (tap) {
            doubleTargets[isLeft] = cardAt(tap.globalPosition);
            if (!isLeft) {
              final box =
                  boardKey.currentContext!.findRenderObject() as RenderBox;
              final owners = book.chapters.visible;
              blankOwner = owners.isEmpty
                  ? null
                  : owners[owners.length == 2 &&
                            box.globalToLocal(tap.globalPosition).dy >= 958
                        ? 1
                        : 0];
            }
          },
          onDoubleTapCancel: () => doubleTargets.remove(isLeft),
          onDoubleTap: () {
            final id = doubleTargets.remove(isLeft);
            if (id == null) {
              if (!isLeft && blankOwner != null) {
                book.chapters.select(blankOwner!);
              }
              add(isLeft);
            } else {
              choose(id, focusOnly: true);
            }
          },
          onLongPressStart: (event) {
            pressed.value = null;
            final id = cardAt(event.globalPosition);
            if (id != null) confirmDelete(id);
          },
          onTapUp: (tap) {
            final id = cardAt(tap.globalPosition);
            if (id != null) choose(id);
          },
          onVerticalDragEnd: (e) {
            final drag = drags[isLeft] ?? 0;
            final v = e.primaryVelocity ?? 0;
            if (drag.abs() >= 28 || (drag.abs() >= 20 && v.abs() >= 320)) {
              browse(
                isLeft,
                drag == 0 ? (v < 0 ? 1 : -1) : (drag < 0 ? 1 : -1),
              );
            }
            settleSwing();
          },
          onVerticalDragCancel: () {
            settleSwing();
          },
          onVerticalDragDown: (event) {
            if (isLeft) return;
            final visible = book.chapters.visible;
            final b = boardKey.currentContext?.findRenderObject() as RenderBox?;
            if (visible.isEmpty || b == null) {
              dragOwner = null;
              return;
            }
            final local = b.globalToLocal(event.globalPosition);
            dragOwner =
                visible.length == 2 &&
                    (widget.data != null ||
                        const Rect.fromLTRB(
                          568,
                          585,
                          828,
                          1315,
                        ).contains(local))
                ? visible[local.dy < 958 ? 0 : 1]
                : chapter;
          },
          onVerticalDragStart: (_) {
            pressed.value = null;
            drags[isLeft] = 0;
            if (mode == 'C') {
              final group = isLeft
                  ? 2
                  : book.chapters.visible.indexOf(dragOwner ?? 0);
              swingGroup = group < 0 ? null : group;
              if (swingGroup != null) swings[group].stop();
            }
          },
          onVerticalDragUpdate: (e) {
            final d = e.primaryDelta ?? 0;
            drags[isLeft] = (drags[isLeft] ?? 0) + d;
            if (swingGroup != null) {
              final c = swings[swingGroup!];
              c.value = (c.value + (isLeft ? -d : d) * .003).clamp(-.12, .12);
            }
          },
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  final drags = <bool, double>{};
  int? swingGroup;
  void settleSwing() {
    final group = swingGroup;
    swingGroup = null;
    if (group == null) return;
    final c = swings[group];
    if (c.value == 0) return;
    c
        .animateWith(
          SpringSimulation(
            const SpringDescription(mass: 1, stiffness: 270, damping: 20),
            c.value,
            0,
            0,
          ),
        )
        .then((_) => c.value = 0);
  }

  Widget swing(int i, Rect rect, Widget child) {
    if (mode != 'C') return child;
    final c = swings[i < 2 ? 2 : (i - 2) ~/ 2];
    return AnimatedBuilder(
      animation: c,
      child: child,
      builder: (_, cached) => Transform.rotate(
        angle: c.value,
        origin: slots[i].root - rect.topLeft,
        alignment: Alignment.topLeft,
        child: cached,
      ),
    );
  }

  Future<void> openBook() async {
    final data = widget.data;
    if (data == null) return;
    final target = await showModalBottomSheet<LeafTarget>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      backgroundColor: const Color(0xfffaf6ec),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: FractionallySizedBox(
          heightFactor: .94,
          child: Manuscript(
            novelId: data.controller.novelId,
            title: data.title,
            current: chapter == 0 ? null : (chapter, section),
          ),
        ),
      ),
    );
    if (!mounted || target == null || !labels.containsKey(target)) return;
    await choose(target, focusOnly: true);
    if (target.$2 != 0 && mounted) widget.data?.open(labels[target]!);
  }

  int? dragOwner;
  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final stage = SafeArea(
      child: LayoutBuilder(
        builder: (context, box) {
          if (loadError != null) {
            return Center(child: Text('图稿加载失败：$loadError'));
          }
          final growth = _growingTrunk ? births[firstBirth] : null;
          if ((chapter == 0 || growth != null)
              ? sapling == null
              : bare == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final sprouting = growth != null
              ? fromBud
              : showIntro && chapter == 0 && mode == 'C';
          final w = math.min(
            box.maxWidth,
            math.max(1.0, box.maxHeight - 125) * .70,
          );
          return Stack(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: overview ? .86 : 1.0),
                duration: mode == 'C'
                    ? const Duration(milliseconds: 320)
                    : Duration.zero,
                builder: (_, zoom, child) {
                  final scale = w / 887 * zoom;
                  final board = Rect.fromLTWH(
                    (box.maxWidth - 887 * scale) / 2,
                    box.maxHeight * .49 - 832 * scale,
                    887 * scale,
                    1774 * scale,
                  );
                  final sheet = mode == 'A'
                      ? reference ?? sapling!
                      : chapter == 0 || growth != null
                      ? sapling!
                      : bare!;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _PaperMargins(sheet, board),
                          ),
                        ),
                      ),
                      Positioned.fromRect(
                        rect: board,
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: SizedBox(
                            key: boardKey,
                            width: 887,
                            height: 1774,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: RepaintBoundary(
                                    child: sprouting
                                        ? CustomPaint(
                                            key: const ValueKey('sprouting'),
                                            painter: Sprouting(
                                              sapling!,
                                              intro,
                                              soil!,
                                            ),
                                          )
                                        : RawImage(
                                            key: sheet == bare
                                                ? const ValueKey('成树底图')
                                                : null,
                                            image: sheet,
                                            fit: BoxFit.fill,
                                          ),
                                  ),
                                ),
                                // 幼苗停在双击时的高度。只有新木心和树冠这一层随时间重绘。
                                if (growth != null && bare != null)
                                  Positioned.fill(
                                    child: RepaintBoundary(
                                      child: CustomPaint(
                                        key: const ValueKey('maturing'),
                                        painter: Maturing(
                                          bare!,
                                          soil!,
                                          growth.drive(
                                            CurveTween(
                                              curve: const Interval(
                                                0,
                                                _trunkEnd,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                if (mode != 'A' && branches.isNotEmpty)
                                  for (final (i, id) in seats)
                                    Positioned.fromRect(
                                      rect: slots[i].bounds,
                                      key: ValueKey(('branch', id)),
                                      child: swing(
                                        i,
                                        slots[i].bounds,
                                        RepaintBoundary(
                                          child: CustomPaint(
                                            painter: GrowingBranch(
                                              branches[i],
                                              slots[i],
                                              progress(id),
                                              id.$2 == 0
                                                  ? id.$1 == chapter
                                                  : (id.$1 == chapter &&
                                                        id.$2 == section),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                for (final (i, id) in seats)
                                  Positioned.fromRect(
                                    key: ValueKey(('paper', id)),
                                    rect: slots[i].paper,
                                    child: swing(
                                      i,
                                      slots[i].paper,
                                      Semantics(
                                        onLongPress: mode == 'A'
                                            ? null
                                            : () => confirmDelete(id),
                                        button: mode != 'A',
                                        selected: mode == 'A'
                                            ? null
                                            : id.$2 == 0
                                            ? id.$1 == chapter
                                            : (id.$1 == chapter &&
                                                  id.$2 == section),
                                        onTap: mode == 'A'
                                            ? null
                                            : () => choose(id),
                                        child: FadeTransition(
                                          opacity: progress(id).drive(
                                            CurveTween(
                                              curve: const Interval(.90, 1),
                                            ),
                                          ),
                                          child: _withCount(
                                            id,
                                            Center(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  (id.$2 == 0
                                                          ? chapterTitle(id.$1)
                                                          : sectionTitle(id))
                                                      .characters
                                                      .join('\n'),
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        _song.fontFamily,
                                                    fontFamilyFallback: _song
                                                        .fontFamilyFallback,
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: slots[i].left
                                                        ? 42
                                                        : 34,
                                                    height: 1.12,
                                                    color: const Color(
                                                      0xff382513,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                // 先响应按下，再由手势判定单击、双击、长按或翻页。
                                ValueListenableBuilder(
                                  valueListenable: pressed,
                                  builder: (_, id, _) {
                                    if (id == null) {
                                      return const SizedBox.shrink();
                                    }
                                    final slot = seats
                                        .where((e) => e.$2 == id)
                                        .firstOrNull;
                                    if (slot == null) {
                                      return const SizedBox.shrink();
                                    }
                                    return Positioned.fromRect(
                                      rect: slots[slot.$1].paper,
                                      child: IgnorePointer(
                                        child: DecoratedBox(
                                          key: const Key('枝牌按下反馈'),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              28,
                                            ),
                                            color: const Color(0x55efac38),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                                if (widget.data case final data?)
                                  for (final (i, id) in seats)
                                    Positioned.fromRect(
                                      key: ValueKey(('drop', id)),
                                      rect: slots[i].paper.inflate(13),
                                      child: DragTarget<Inspiration>(
                                        onWillAcceptWithDetails: (_) =>
                                            labels.containsKey(id),
                                        onAcceptWithDetails: (d) {
                                          final label = labels[id];
                                          if (label != null) {
                                            data.assign(d.data, label);
                                          }
                                        },
                                        builder: (_, hits, _) => DecoratedBox(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              40,
                                            ),
                                            color: hits.isEmpty
                                                ? null
                                                : const Color(0x44ffb423),
                                          ),
                                        ),
                                      ),
                                    ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (mode != 'A')
                Positioned.fill(
                  child: ValueListenableBuilder(
                    valueListenable: carpetDragging,
                    child: Listener(
                      onPointerDown: (e) => pressed.value = cardAt(e.position),
                      onPointerUp: (_) => pressed.value = null,
                      onPointerCancel: (_) => pressed.value = null,
                      child: Row(children: [half(true), half(false)]),
                    ),
                    builder: (_, dragging, child) => IgnorePointer(
                      ignoring: widget.data != null && dragging != null,
                      child: child,
                    ),
                  ),
                ),
              if (widget.data != null)
                Positioned(
                  bottom: math.max(6.0, 24 - bottomInset),
                  left: 21,
                  right: 21,
                  child: Consumer(
                    builder: (context, ref, _) => Align(
                      alignment: ref.watch(captureOnLeftProvider)
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const Key('魔树展卷'),
                        onPressed: openBook,
                        icon: const Icon(CupertinoIcons.book, size: 19),
                        label: const Text(
                          '展卷',
                          style: TextStyle(fontSize: 15, letterSpacing: 2),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xff244e43),
                          backgroundColor: const Color(0xadfff9e9),
                          minimumSize: const Size(84, 44),
                          visualDensity: VisualDensity.standard,
                          side: const BorderSide(
                            color: Color(0x55785021),
                            width: .8,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 4,
                left: 6,
                child: IconButton(
                  tooltip: widget.data == null ? '返回查看计时' : '返回书架',
                  onPressed: back,
                  icon: const Icon(
                    CupertinoIcons.back,
                    size: 21,
                    color: Color(0xff244e43),
                  ),
                ),
              ),
              CustomSingleChildLayout(
                delegate: const _BookTitleLayout(),
                child: TextButton(
                  onPressed: mode == 'A'
                      ? null
                      : () {
                          mark('缩放');
                          setState(() => overview = !overview);
                        },
                  child: Text(
                    widget.data?.title ?? '永夜',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xff422b16),
                      fontSize: 21,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'ChapterSong',
                      fontFamilyFallback: ['ChapterSongHan', 'EasyCreateBrand'],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    return PopScope(
      canPop: widget.data != null || meter,
      onPopInvokedWithResult: (p, _) {
        if (!p) back();
      },
      child: Scaffold(
        backgroundColor: const Color(0xffffead0),
        body: editing != null
            ? SafeArea(
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: '返回树',
                          onPressed: back,
                          icon: const Icon(Icons.arrow_back),
                        ),
                        Expanded(
                          child: Text(
                            '$chapterName $sectionName',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: TextField(
                        controller: text,
                        autofillHints: null,
                        autofocus: true,
                        maxLines: null,
                        decoration: const InputDecoration(labelText: '试写'),
                        onChanged: (v) => drafts[editing!] = v,
                      ),
                    ),
                  ],
                ),
              )
            : meter
            ? SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$mode 组 · 已记录 ${frames.length} 帧 · ${actions.length} 次操作',
                      ),
                      for (final (id, label) in [
                        ('A', '静态六枝原画'),
                        ('B', '无生长'),
                        ('C', '有生长'),
                      ])
                        TextButton(
                          onPressed: () => selectMode(id),
                          child: Text('$id · $label'),
                        ),
                      TextButton(
                        onPressed: () => Clipboard.setData(
                          ClipboardData(
                            text: jsonEncode({
                              'source': 'Flutter FrameTiming',
                              'unit': 'microseconds',
                              'frames': frames,
                              'actions': actions,
                            }),
                          ),
                        ),
                        child: const Text('复制帧计时'),
                      ),
                      TextButton(onPressed: back, child: const Text('返回魔树')),
                    ],
                  ),
                ),
              )
            : stage,
      ),
    );
  }
}

// 短书名保持居中，长书名只在返回键和原卷轴之间排版。
class _BookTitleLayout extends SingleChildLayoutDelegate {
  const _BookTitleLayout();
  static const right = kCollapsedScrollWidth + 16;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: math.max(0, constraints.maxWidth - right - 54));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final space = size.width - childSize.width;
    return Offset(math.min(space / 2, space - right), 9);
  }

  @override
  bool shouldRelayout(_BookTitleLayout oldDelegate) => false;
}

// 只在原画外延续纸面。长屏和缩放时都不拉伸或裁切树冠、根和枝牌。
class _PaperMargins extends CustomPainter {
  const _PaperMargins(this.paper, this.board);
  final ui.Image paper;
  final Rect board;

  @override
  void paint(Canvas canvas, Size size) {
    // 只采四边的空白纸纹，镜像到相邻留白。图像仍由场景持有。
    final width = paper.width.toDouble(), height = paper.height.toDouble();
    final x = [0.0, board.left, board.right, size.width];
    final y = [0.0, board.top, board.bottom, size.height];
    final u = [(0.0, 16.0), (0.0, width), (width - 16, width)];
    final v = [(0.0, 120.0), (0.0, height), (height - 120, height)];
    final paint = Paint()..filterQuality = FilterQuality.low;
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        if (i == 1 && j == 1) continue;
        final rect = Rect.fromLTRB(x[i], y[j], x[i + 1], y[j + 1]);
        if (rect.isEmpty) continue;
        canvas.save();
        canvas.translate(
          i == 1 ? rect.left : rect.right,
          j == 1 ? rect.top : rect.bottom,
        );
        canvas.scale(i == 1 ? 1 : -1, j == 1 ? 1 : -1);
        canvas.drawImageRect(
          paper,
          Rect.fromLTRB(u[i].$1, v[j].$1, u[i].$2, v[j].$2),
          (Offset.zero & rect.size).inflate(.5),
          paint,
        );
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_PaperMargins old) =>
      old.paper != paper || old.board != board;
}

// 只替换钢笔外观，点击、长按和弹层由正式应用的 QuickCaptureLayer 统一管理。
class _PenFace extends CustomPainter {
  const _PenFace();
  @override
  void paint(Canvas c, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    c.drawCircle(
      center.translate(0, 2),
      21.5,
      Paint()
        ..color = const Color(0x2b663807)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    c.drawCircle(
      center,
      22.5,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xfffff5e0), Color(0xfff8e0b9)],
        ).createShader(rect),
    );
    c.drawCircle(
      center,
      22.5,
      Paint()
        ..color = const Color(0xffad884f)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    c.save();
    c.translate(9.5, 9.5);
    c.scale(27 / 32);
    final nib = Path()
      ..moveTo(19, 7)
      ..lineTo(23, 3)
      ..lineTo(30, 10)
      ..lineTo(26, 14)
      ..close()
      ..moveTo(5, 26)
      ..lineTo(9, 13)
      ..lineTo(18, 8)
      ..lineTo(25, 15)
      ..lineTo(20, 24)
      ..lineTo(7, 28)
      ..lineTo(15, 19)
      ..relativeArcToPoint(
        const Offset(-1.6, -1.5),
        radius: const Radius.circular(2.7),
        largeArc: true,
        clockwise: false,
      )
      ..close();
    c.drawPath(nib, Paint()..color = const Color(0xff244e43));
    c.restore();
  }

  @override
  bool shouldRepaint(_PenFace oldDelegate) => false;
}
