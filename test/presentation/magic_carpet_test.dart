import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:novel_app/core/carpet_constants.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/presentation/home/home_page.dart'
    show inspirationPoolProvider;
import 'package:novel_app/presentation/outline/magic_carpet.dart';
import 'package:novel_app/presentation/outline/scroll_carpet.dart';

/// 阶段五·1+2：魔毯缩球/展开与列表（灵感池流照例 override）
void main() {
  Inspiration fake(int id, String content) => Inspiration(
    id: id,
    content: content,
    createdAt: DateTime(2026, 7, 1).add(Duration(minutes: id)),
    updatedAt: DateTime(2026, 7, 1),
    cardOrder: 0,
  );

  tearDown(() {
    carpetDragging.value = null;
    carpetTrashPending.value = null;
    carpetTucked.value = false;
    carpetExpanded.value = false;
  });

  Future<void> pumpCarpet(WidgetTester tester, List<Inspiration> pool) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inspirationPoolProvider.overrideWith((ref) => Stream.value(pool)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: Align(alignment: Alignment.topRight, child: MagicCarpet()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('卷轴展收时纸张不横移，收回后热区立即恢复原大小', (tester) async {
    await pumpCarpet(tester, [fake(1, '展收')]);
    final handle = find.byKey(const Key('魔毯小球'));
    final original = tester.getRect(handle);
    await tester.tap(handle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final paper = find.byType(ScrollFrame);
    final opening = tester.getRect(paper);
    final frame = tester.widget<ScrollFrame>(paper);
    await tester.pump(const Duration(milliseconds: 420));
    expect(tester.getRect(paper), opening);
    expect(tester.widget<ScrollFrame>(paper), same(frame));
    await tester.tap(find.byKey(const Key('魔毯收起按钮')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.getRect(handle), original);
  });

  group('高度伸缩 carpetHeight', () {
    test('有上下限：零灵感取下限，海量灵感封顶', () {
      expect(carpetHeight(0), kCarpetMinHeight);
      expect(carpetHeight(3), greaterThan(carpetHeight(0)));
      expect(carpetHeight(1000), lessThanOrEqualTo(kCarpetMaxHeight));
    });

    test('整槽显示：列表高度是卡槽整数倍，且不超可用空间（卡要么完整要么不显示）', () {
      // 溢出时（灵感多于可见槽数）高度须恰为 整槽数×槽高+顶部内边距
      final h = carpetHeight(1000);
      expect((h - kCarpetListTopPad) % kCarpetItemHeight, 0);
      // 屏幕剩余空间受限时同样整槽、且不超出可用空间（防止面板伸出屏幕底）
      final h2 = carpetHeight(1000, maxAvail: 300);
      expect((h2 - kCarpetListTopPad) % kCarpetItemHeight, 0);
      expect(h2, lessThanOrEqualTo(300));
    });

    test('魔毯视觉尺寸足够醒目', () {
      expect(kCarpetBallSize, greaterThanOrEqualTo(88));
      expect(kCarpetMinHeight, greaterThanOrEqualTo(170));
      expect(kCarpetMaxHeight, greaterThanOrEqualTo(420));
    });
  });

  testWidgets('初始为缩球态，点击展开显示列表', (tester) async {
    await pumpCarpet(tester, [fake(1, '深夜的旋律')]);

    expect(find.byKey(const Key('魔毯小球')), findsOneWidget);
    expect(find.text('深夜的旋律'), findsNothing, reason: '缩球态不显示列表');

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    expect(find.text('深夜的旋律'), findsOneWidget);
    expect(find.textContaining('灵感卷轴 · 1'), findsOneWidget);
  });

  testWidgets('折叠态使用短横向魔法卷轴，不再显示小球素材', (tester) async {
    await pumpCarpet(tester, [fake(1, '深夜的旋律')]);

    final folded = tester.widget<Image>(find.byKey(const Key('灵感卷轴折叠态')));
    final provider = folded.image;
    expect(provider, isA<AssetImage>());
    expect(
      (provider as AssetImage).assetName,
      'assets/textures/scroll_carpet/scroll_collapsed.png',
    );

    final src = File(
      'lib/presentation/outline/magic_carpet.dart',
    ).readAsStringSync();
    expect(
      src,
      isNot(contains('assets/textures/carpet_ball_clean.png')),
      reason: '卷轴方案定稿后，折叠态也必须是卷轴，不再使用小球素材',
    );
  });

  testWidgets('标题活绘覆盖基线牌，是鎏金字不是悬浮白色 pill', (tester) async {
    await pumpCarpet(tester, [fake(1, '深夜的旋律')]);

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    // 活标题牌覆盖相框基线标题，鎏金字随条数更新
    final title = tester.widget<Text>(find.text('灵感卷轴 · 1'));
    expect(title.style?.color, kScrollGold);
    expect(
      find.byKey(const Key('魔毯标题背板')),
      findsNothing,
      reason: '标题必须织入卷轴（方案二定稿），白色 pill 已退役',
    );
  });

  testWidgets('整条卷轴是单张相框素材（含轴头/流苏/宝石），非零件竖排', (tester) async {
    await pumpCarpet(tester, [fake(1, '深夜的旋律')]);
    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    // 相框整体直用一张抠好的透明卷轴图；零件拼图组件已退役
    final frame = tester.widgetList<Image>(find.byType(Image)).where((im) {
      final p = im.image;
      return p is AssetImage &&
          p.assetName == 'assets/textures/scroll_carpet/scroll_full.png';
    });
    expect(frame, isNotEmpty, reason: '展开态必须包含整条卷轴相框 scroll_full.png');
    final src = File(
      'lib/presentation/outline/scroll_carpet.dart',
    ).readAsStringSync();
    expect(src, isNot(contains('ScrollRollerHeader')));
    expect(src, isNot(contains('ScrollBottomCurl')));
  });

  testWidgets('灵感墨迹写在长卷纸面上：无独立白色卡片，条目间金色分隔纹', (tester) async {
    await pumpCarpet(tester, [fake(1, '第一条'), fake(2, '第二条'), fake(3, '第三条')]);

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    expect(
      find.byType(GoldDivider),
      findsNWidgets(2),
      reason: '3 条灵感之间应有 2 道金色分隔纹（最后一条不画）',
    );
    expect(
      find.byType(InkHandle),
      findsNWidgets(3),
      reason: '排序把手是融入材质的金线书签结，每行一个',
    );
    final src = File(
      'lib/presentation/outline/magic_carpet.dart',
    ).readAsStringSync();
    expect(
      src,
      isNot(contains('0xFAFFFCF4')),
      reason: '白色卡片底已退役：墨迹直接写在羊皮纸上（方案二红线）',
    );
    expect(
      src,
      isNot(contains('line_horizontal_3')),
      reason: '三横线系统图标已退役（R3：操作暗示要融入卷轴材质）',
    );
  });

  testWidgets('超过可视槽位时长卷内滚动并显示右侧墨迹进度线', (tester) async {
    await pumpCarpet(tester, [for (var i = 1; i <= 20; i++) fake(i, '灵感$i')]);
    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();
    final indicator = find.byKey(const Key('卷轴进度线'));
    expect(indicator, findsOneWidget);
    double progress() =>
        (tester.widget<CustomPaint>(indicator).painter! as InkProgressPainter).t;
    expect(progress(), 0);
    final frame = tester.widget<ScrollFrame>(find.byType(ScrollFrame));
    frame.progress!.jumpTo(frame.progress!.position.maxScrollExtent);
    await tester.pump();
    expect(progress(), 1);
    expect(tester.widget<ScrollFrame>(find.byType(ScrollFrame)), same(frame));
  });

  testWidgets('P4-R1：五条以上不增加外部面板高度，只内部滚动（地球可见区回归）', (tester) async {
    // 用户实测截图：7 条灵感时长卷拉到整屏、首页地球被完全盖掉。
    // 修复定稿：面板总高封顶 min(屏高×0.42, 380)，条数增加只加内部滚动。
    final pool = StreamController<List<Inspiration>>();
    addTearDown(pool.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [inspirationPoolProvider.overrideWith((ref) => pool.stream)],
        child: const MaterialApp(
          home: Scaffold(
            body: Align(alignment: Alignment.topRight, child: MagicCarpet()),
          ),
        ),
      ),
    );
    pool.add([for (var i = 1; i <= 5; i++) fake(i, '灵感$i')]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();
    final h5 = tester.getSize(find.byType(ScrollFrame)).height;

    pool.add([for (var i = 1; i <= 7; i++) fake(i, '灵感$i')]);
    await tester.pumpAndSettle();
    final h7 = tester.getSize(find.byType(ScrollFrame)).height;

    pool.add([for (var i = 1; i <= 20; i++) fake(i, '灵感$i')]);
    await tester.pumpAndSettle();
    final h20 = tester.getSize(find.byType(ScrollFrame)).height;

    expect(h7, h5, reason: '7 条不得比 5 条更高：多出的只能内部滚动');
    expect(h20, h5, reason: '20 条同理，面板高度恒定');
  });

  test('P4-R1 源码护栏：相框高度封顶护地球可见区，五条以上只窗口内滚动', () {
    final src = File(
      'lib/presentation/outline/magic_carpet.dart',
    ).readAsStringSync();
    // 相框是固定宽高比，高度封顶后缩宽保持比例；不再按"屏高减部件"铺满
    expect(src, contains('width / kScrollFrameAspect'));
    expect(src, contains('math.min(screen.height * 0.62, 560.0)'));
    expect(
      src,
      isNot(contains('screen.height -')),
      reason: '不得再用"屏高减部件"当纸面最大高度（那就是地球被盖掉的根因）',
    );
  });

  testWidgets('未溢出可视槽位时不显示进度线', (tester) async {
    await pumpCarpet(tester, [fake(1, 'A'), fake(2, 'B')]);
    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('卷轴进度线')), findsNothing);
  });

  testWidgets('点击卷轴外空白处自动复原（2026-07-16 用户定稿）', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inspirationPoolProvider.overrideWith(
            (ref) => Stream.value([fake(1, '空白收起验证')]),
          ),
        ],
        child: const MaterialApp(
          home: CarpetOverlay(child: Scaffold(body: SizedBox.expand())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();
    expect(find.text('空白收起验证'), findsOneWidget);
    expect(find.byKey(const Key('卷轴空白收起层')), findsOneWidget);

    // 点卷轴外的空白（屏幕左下角）→ 反向卷回 → 回到小球
    await tester.tapAt(const Offset(20, 560));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('魔毯小球')), findsOneWidget);
    expect(find.text('空白收起验证'), findsNothing);
    expect(
      find.byKey(const Key('卷轴空白收起层')),
      findsNothing,
      reason: '收起后空白层必须卸载，不能再拦星球点击',
    );
  });

  testWidgets('拖拽中不挂空白收起层（树/垃圾桶落点要可命中）', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inspirationPoolProvider.overrideWith(
            (ref) => Stream.value([fake(1, '拖拽让路验证')]),
          ),
        ],
        child: const MaterialApp(
          home: CarpetOverlay(child: Scaffold(body: SizedBox.expand())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('魔毯灵感_1'))),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(-10, 10));
    await tester.pump();
    expect(carpetDragging.value?.id, 1);
    expect(
      find.byKey(const Key('卷轴空白收起层')),
      findsNothing,
      reason: '拖拽期间空白层必须让路',
    );
    await gesture.up();
    await tester.pumpAndSettle();
  });

  test('垃圾桶删除确认由全局宿主托管，拖拽结束也不会丢失删除动作', () {
    final src = File(
      'lib/presentation/outline/magic_carpet.dart',
    ).readAsStringSync();
    expect(src, contains('carpetTrashPending'));
    expect(src, contains('class _TrashDeleteHost'));
    expect(src, contains('carpetTrashPending.value = widget.inspiration'));
    expect(src, contains('rootNavigatorKey'));
    expect(src, contains('deleteForever(inspiration.id)'));
    expect(src, isNot(contains('_confirmDelete()')));
  });

  test('折叠卷轴素材必须是真透明背景，不能把灰底阴影带到星空里', () {
    final file = File('assets/textures/scroll_carpet/scroll_collapsed.png');
    expect(file.existsSync(), isTrue);
    final image = img.decodePng(file.readAsBytesSync())!;
    var dirtyBottomPixels = 0;
    for (var y = (image.height * 0.80).round(); y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final p = image.getPixel(x, y);
        final avg = (p.r + p.g + p.b) / 3;
        final diff =
            [p.r, p.g, p.b].reduce((a, b) => a > b ? a : b) -
            [p.r, p.g, p.b].reduce((a, b) => a < b ? a : b);
        if (p.a > 24 && avg > 80 && avg < 245 && diff < 35) {
          dirtyBottomPixels++;
        }
      }
    }
    expect(dirtyBottomPixels, lessThan(80));
  });

  test('完整卷轴素材必须是真透明背景，且中央羊皮纸不能再是黑洞/空洞', () {
    final file = File('assets/textures/scroll_carpet/scroll_full.png');
    expect(file.existsSync(), isTrue);
    final image = img.decodePng(file.readAsBytesSync())!;

    final corners = [
      image.getPixel(0, 0),
      image.getPixel(image.width - 1, 0),
      image.getPixel(0, image.height - 1),
      image.getPixel(image.width - 1, image.height - 1),
    ];
    expect(
      corners.every((p) => p.a <= 8),
      isTrue,
      reason: '四角必须是真透明，不能把生成图的棋盘格/灰底带进星空',
    );

    final center = image.getPixel(
      image.width ~/ 2,
      (image.height * 0.55).round(),
    );
    final centerBrightness = (center.r + center.g + center.b) / 3;
    expect(center.a, greaterThan(240), reason: '中央羊皮纸必须完整承载灵感墨迹');
    expect(
      centerBrightness,
      inInclusiveRange(120, 235),
      reason: '中央不能再是黑洞或被挖空的透明窗口',
    );
  });

  test('完整卷轴素材底部不能残留灰白抠图边或棋盘阴影', () {
    final file = File('assets/textures/scroll_carpet/scroll_full.png');
    expect(file.existsSync(), isTrue);
    final image = img.decodePng(file.readAsBytesSync())!;

    var dirtyBottomPixels = 0;
    for (var y = (image.height * 0.94).round(); y < image.height; y++) {
      for (
        var x = (image.width * 0.16).round();
        x < (image.width * 0.84).round();
        x++
      ) {
        final p = image.getPixel(x, y);
        final avg = (p.r + p.g + p.b) / 3;
        final diff =
            [p.r, p.g, p.b].reduce((a, b) => a > b ? a : b) -
            [p.r, p.g, p.b].reduce((a, b) => a < b ? a : b);
        if (p.a > 32 && diff < 18 && avg > 55 && avg < 245) {
          dirtyBottomPixels++;
        }
      }
    }

    expect(
      dirtyBottomPixels,
      lessThan(500),
      reason: '底部中心区域不能带灰白实底，否则贴在星空上会露出抠图边',
    );
  });

  test('展开卷轴不能再使用矩形阴影或纸面硬边造成抠图感', () {
    final scrollSrc = File(
      'lib/presentation/outline/scroll_carpet.dart',
    ).readAsStringSync();
    final carpetSrc = File(
      'lib/presentation/outline/magic_carpet.dart',
    ).readAsStringSync();

    expect(
      scrollSrc,
      isNot(contains('_EdgeShade')),
      reason: '纸面内容层不应再叠矩形上下阴影，真实卷轴素材本身承担边缘过渡',
    );
    expect(
      carpetSrc,
      isNot(contains('Color(0x66000000)')),
      reason: '整条卷轴外层不能用矩形 BoxShadow，否则星空背景上会出现方形痕迹',
    );
  });

  testWidgets('展开态整体高度精致收敛，保留首页地球可见区', (tester) async {
    await pumpCarpet(tester, [fake(1, '深夜的旋律')]);

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byType(ScrollFrame)).height,
      inInclusiveRange(360, 430),
    );
  });

  testWidgets('点收起按钮缩回小球', (tester) async {
    await pumpCarpet(tester, [fake(1, 'A')]);

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('魔毯收起按钮')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('魔毯小球')), findsOneWidget);
    expect(find.text('A'), findsNothing);
  });

  testWidgets('收起时先播放反向卷回帧，再回到小球', (tester) async {
    await pumpCarpet(tester, [fake(1, '反向卷回')]);

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('魔毯收起按钮')));
    await tester.pump(const Duration(milliseconds: 120));

    expect(
      find.text('反向卷回'),
      findsOneWidget,
      reason: '反向卷回动画期间仍应保持展开面板，而不是瞬间切回小球',
    );
    expect(find.byKey(const Key('魔毯小球')), findsNothing);

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('魔毯小球')), findsOneWidget);
    expect(find.text('反向卷回'), findsNothing);
  });

  testWidgets('空魔毯展开显示邀请文案', (tester) async {
    await pumpCarpet(tester, const []);

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    expect(find.textContaining('卷轴空空如也'), findsOneWidget);
  });

  testWidgets('列表按传入顺序渲染（池序由仓库保证：先入池的在上）', (tester) async {
    await pumpCarpet(tester, [fake(1, '第一条'), fake(2, '第二条'), fake(3, '第三条')]);

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    final first = tester.getTopLeft(find.text('第一条'));
    final third = tester.getTopLeft(find.text('第三条'));
    expect(first.dy, lessThan(third.dy), reason: '池序第一条在列表最上');
    expect(
      find.byKey(const Key('魔毯排序把手_1')),
      findsOneWidget,
      reason: '每行有排序把手',
    );
  });

  testWidgets('拖拽中外部收起魔毯会清理拖拽态', (tester) async {
    final pool = StreamController<List<Inspiration>>();
    addTearDown(pool.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [inspirationPoolProvider.overrideWith((ref) => pool.stream)],
        child: MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topRight,
              child: MagicCarpet(key: magicCarpetKey),
            ),
          ),
        ),
      ),
    );
    pool.add([fake(1, '会被拖走的灵感')]);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('魔毯小球')));
    await tester.pumpAndSettle();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('魔毯灵感_1'))),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(-8, 8));
    await tester.pump();
    expect(carpetDragging.value?.id, 1, reason: '测试应先进入拖拽态');

    magicCarpetKey.currentState?.collapse();
    await tester.pump(const Duration(milliseconds: 40));

    expect(carpetDragging.value, isNull, reason: '外部收起时必须同步清理拖拽态');

    await gesture.up();
    await tester.pumpAndSettle();
  });
}
