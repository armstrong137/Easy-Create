import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/core/app_keys.dart';
import 'package:novel_app/core/content_font.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/main.dart';
import 'package:novel_app/presentation/home/home_page.dart';
import 'package:novel_app/presentation/outline/magic_carpet.dart';
import 'package:novel_app/presentation/outline/scroll_carpet.dart';
import 'package:novel_app/presentation/section/card_editor_page.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  Finder key(String value) => find.byKey(Key(value));

  test('命中处保留完整组合字符，按字面搜索符号与英文', () {
    const text = '窗外旧车站👨‍👧一二三Moon.7';
    expect(contentExcerpt(text, 'moon.'), '…👨‍👧一二三Moon.7');
    expect(contentExcerpt(text, '  '), text);
    expect(contentExcerpt(text, '[a-z]'), text);
  });

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    writerFocusMode.value = false;
    carpetDragging.value = null;
    await db.close();
  });

  Future<void> load(WidgetTester t, List<String> texts) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final prefs = await SharedPreferences.getInstance();
    final pool = [
      for (final (i, text) in texts.indexed)
        Inspiration(
          id: i + 1,
          content: text,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
          cardOrder: i,
        ),
    ];
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          inspirationPoolProvider.overrideWith((_) => Stream.value(pool)),
        ],
        child: const NovelApp(home: Scaffold(body: SizedBox.expand())),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String name) async {
    await t.tap(key(name));
    await t.pumpAndSettle();
  }

  testWidgets('卷轴可检索中英文，结果仍能拖出，退出后顺序不变', (t) async {
    await load(t, ['归途', '夜里 Moon', '旧月 moon']);
    await tap(t, '魔毯小球');
    await tap(t, '卷轴检索按钮');
    final field = key('卷轴检索框');
    await t.enterText(field, ' MOON ');
    await t.pumpAndSettle();
    expect(find.text('灵感卷轴 · 2'), findsOneWidget);
    expect(find.text('归途'), findsNothing);
    expect(find.byType(InkHandle), findsNothing);
    await t.enterText(field, '旧月');
    await t.pumpAndSettle();
    expect(find.text('旧月 moon'), findsOneWidget);
    final finger = await t.startGesture(t.getCenter(key('魔毯灵感_3')));
    await t.pump(const Duration(milliseconds: 600));
    expect(carpetDragging.value?.id, 3);
    await finger.moveTo(const Offset(10, 440));
    await t.pumpAndSettle();
    await finger.up();
    await t.pumpAndSettle();
    expect(carpetDragging.value, isNull);
    await t.enterText(field, '未命中');
    await t.pumpAndSettle();
    await t.tap(find.textContaining('查看全部'));
    await t.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.byType(InkHandle), findsNWidgets(3));
    expect(
      t.getTopLeft(find.text('归途')).dy,
      lessThan(t.getTopLeft(find.text('夜里 Moon')).dy),
    );
    await tap(t, '卷轴检索按钮');
    await t.enterText(field, '旧月');
    await t.pumpAndSettle();
    await t.tapAt(const Offset(10, 440));
    await t.pumpAndSettle();
    await tap(t, '魔毯小球');
    expect(field, findsNothing);
    expect(find.text('灵感卷轴 · 3'), findsOneWidget);
  });

  testWidgets('空卷直达速记，窄屏有键盘时保存组合字符', (t) async {
    await load(t, []);
    await tap(t, '魔毯小球');
    await t.tap(find.textContaining('卷轴空空如也'));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 304);
    await t.enterText(key('灵感输入框'), '一🌙👨‍👧');
    await t.pumpAndSettle();
    expect(find.text('3 字'), findsOneWidget);
    expect(t.getBottomLeft(key('灵感保存按钮')).dy, lessThanOrEqualTo(264));
    await tap(t, '灵感保存按钮');
    expect((await db.select(db.inspirations).get()).single.content, '一🌙👨‍👧');
    expect(key('魔毯小球'), findsOneWidget);
  });

  testWidgets('专注模式隐去两处浮层且保留当前导航器', (t) async {
    await load(t, []);
    final navigator = rootNavigatorKey.currentState!;
    writerFocusMode.value = true;
    await t.pumpAndSettle();
    expect(key('魔毯小球'), findsNothing);
    expect(key('速记按钮'), findsNothing);
    writerFocusMode.value = false;
    await t.pumpAndSettle();
    expect(key('魔毯小球'), findsOneWidget);
    expect(key('速记按钮'), findsOneWidget);
    expect(rootNavigatorKey.currentState, same(navigator));
  });
}
