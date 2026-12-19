import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/main.dart';
import 'package:novel_app/presentation/home/home_page.dart';
import 'package:novel_app/presentation/home/planet_view.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:novel_app/presentation/shared/quick_capture/speech_service.dart';

class _DelayedRepository extends InspirationRepository {
  _DelayedRepository(super.db);

  final pending = Completer<void>();
  int calls = 0;

  @override
  Future<Inspiration> addInspiration(
    String content, {
    DateTime? createdAt,
  }) async {
    if (++calls == 1) await pending.future;
    return super.addInspiration(content, createdAt: createdAt);
  }
}

class _Speech extends SpeechService {
  final stopped = Completer<void>();
  late void Function(String, bool) emit;

  @override
  Future<bool> init() async => true;

  @override
  Future<void> listen(void Function(String, bool) onResult) async {
    emit = onResult;
    onResult('保存这段文字', false);
  }

  @override
  Future<void> stop() => stopped.future;
}

/// 阶段二 widget 测试：全局双速记按钮 + 文字输入弹层
void main() {
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async => db.close());

  /// 以测试替身（内存库 + mock 偏好）启动整个 App
  Future<void> pumpApp(
    WidgetTester tester, {
    _DelayedRepository? repo,
    _Speech? speech,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appDatabaseProvider.overrideWithValue(db),
          if (repo != null)
            inspirationRepositoryProvider.overrideWithValue(repo),
          if (speech != null) speechServiceProvider.overrideWithValue(speech),
          // 首页的三路数据一律 override：真 drift 流会挂死，
          // shader/纹理是真实 IO 也会挂（2026-07-02 教训）
          novelsProvider.overrideWith((ref) => Stream.value(const [])),
          inspirationPoolProvider.overrideWith((ref) => Stream.value(const [])),
          globalCreativeCountProvider.overrideWith((ref) => Stream.value(0)),
          planetAssetsProvider.overrideWith(
            (ref, planet) => Completer<PlanetShaderAssets>().future,
          ),
        ],
        child: const NovelApp(),
      ),
    );
  }

  final captureBtn = find.byKey(const Key('速记按钮'));

  for (final voice in [false, true]) {
    testWidgets('${voice ? "语音" : "文字"}连点只提交一次，写入失败保留原文并可重试', (tester) async {
      final repo = _DelayedRepository(db);
      final speech = _Speech();
      await pumpApp(tester, repo: repo, speech: speech);
      if (voice) {
        await tester.longPress(captureBtn);
      } else {
        await tester.tap(captureBtn);
      }
      await tester.pumpAndSettle();
      if (!voice) {
        await tester.enterText(find.byKey(const Key('灵感输入框')), '保存这段文字');
      }
      final save = find.byKey(Key(voice ? '语音保存按钮' : '灵感保存按钮'));
      await tester.tap(save);
      await tester.tap(save);
      if (voice) speech.stopped.completeError(StateError('停止失败'));
      await tester.pump();
      expect(repo.calls, 1);
      if (voice) speech.emit('迟到的识别结果', true);
      await tester.drag(save, const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(save, findsOneWidget);
      await tester.tapAt(const Offset(400, 50));
      await tester.pumpAndSettle();
      expect(save, findsOneWidget);
      repo.pending.completeError(StateError('磁盘不可写'));
      await tester.pumpAndSettle();
      expect(find.textContaining('保存失败'), findsOneWidget);
      expect(find.text('保存这段文字'), findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(save, findsNothing);
      expect((await db.select(db.inspirations).get()).single.content, '保存这段文字');
    });
  }

  testWidgets('语音确认后立即卸载，停止识别完成时不再读取已销毁的 ref', (tester) async {
    final speech = _Speech();
    await pumpApp(tester, speech: speech);
    await tester.longPress(captureBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('语音保存按钮')));
    await tester.pumpWidget(const SizedBox.shrink());
    speech.stopped.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect((await db.select(db.inspirations).get()).single.content, '保存这段文字');
  });

  group('单速记按钮', () {
    testWidgets('任何界面显示单按钮，默认在右下', (tester) async {
      await pumpApp(tester);

      expect(captureBtn, findsOneWidget);

      final screenWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(
        tester.getCenter(captureBtn).dx,
        greaterThan(screenWidth / 2),
        reason: '默认速记按钮在右半屏',
      );
    });

    testWidgets('设置页切到靠左 → 按钮移到左下且偏好持久化', (tester) async {
      await pumpApp(tester);

      // 进设置页 → 选"靠左" → 返回
      await tester.tap(find.byKey(const Key('设置入口')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('速记靠左')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('设置返回')));
      await tester.pumpAndSettle();

      final screenWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(
        tester.getCenter(captureBtn).dx,
        lessThan(screenWidth / 2),
        reason: '切换后按钮到左半屏',
      );

      // 偏好已写入持久化存储（重启后仍生效）
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('capture_button_on_left'), isTrue);
    });
  });

  group('文字速记（轻点）', () {
    testWidgets('弹层打开期间隐藏按钮，关闭后恢复', (tester) async {
      await pumpApp(tester);

      await tester.tap(captureBtn);
      await tester.pumpAndSettle();
      expect(captureBtn, findsNothing, reason: '弹层打开时按钮应隐藏，避免遮挡');

      // 点弹层外区域关闭
      await tester.tapAt(const Offset(400, 50));
      await tester.pumpAndSettle();
      expect(captureBtn, findsOneWidget, reason: '弹层关闭后按钮应恢复');
    });

    testWidgets('轻点速记按钮弹出文字层，输入保存后灵感入池、弹层关闭', (tester) async {
      await pumpApp(tester);

      await tester.tap(captureBtn);
      await tester.pumpAndSettle();

      final input = find.byKey(const Key('灵感输入框'));
      expect(input, findsOneWidget, reason: '轻点应弹出文字输入框');

      await tester.enterText(input, '深夜的一个灵感');
      await tester.tap(find.byKey(const Key('灵感保存按钮')));
      await tester.pumpAndSettle();

      expect(input, findsNothing, reason: '保存后弹层应关闭');

      // 灵感应入池：section_id 为 NULL
      final all = await db.select(db.inspirations).get();
      expect(all.single.content, '深夜的一个灵感');
      expect(all.single.sectionId, isNull, reason: '速记灵感直接入魔毯');
    });

    testWidgets('空内容点保存不入库、弹层不关闭', (tester) async {
      await pumpApp(tester);

      await tester.tap(captureBtn);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('灵感输入框')), '   ');
      await tester.tap(find.byKey(const Key('灵感保存按钮')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('灵感输入框')),
        findsOneWidget,
        reason: '空内容不应关闭弹层',
      );
      final all = await db.select(db.inspirations).get();
      expect(all, isEmpty, reason: '空内容不应入库');
    });
  });
}
