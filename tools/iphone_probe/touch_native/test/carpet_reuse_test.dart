import 'package:drift/native.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/presentation/outline/magic_carpet.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:novel_app/presentation/shared/quick_capture/quick_capture_layer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../source/main.dart';

void main() {
  testWidgets('魔树直接挂载原版全局层，点外收起、拖出、取消和确认删除', (t) async {
    t.view.physicalSize = const Size(393, 699);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = InspirationRepository(db);
    final first = await repo.addInspiration('保留的灵感');
    final second = await repo.addInspiration('拖动的灵感');
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const TouchApp(),
      ),
    );
    await t.pump();
    expect(find.byType(CarpetOverlay), findsOneWidget);
    expect(find.byType(QuickCaptureLayer), findsOneWidget);
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 1100));
      await t.pump(const Duration(milliseconds: 480));
      await t.pump(const Duration(milliseconds: 400));
    }

    Future<void> expand() async {
      await t.tap(find.byKey(const Key('魔毯小球')));
      await settle();
      expect(find.text('灵感卷轴 · 2'), findsOneWidget);
    }

    await expand();
    await t.tapAt(const Offset(48, 605));
    await settle();
    expect(find.byKey(const Key('魔毯小球')), findsOneWidget);
    expect(find.text('灵感卷轴 · 2'), findsNothing);
    await expand();
    Future<void> swap(int from, int to, {bool handle = false}) async {
      final finger = await t.startGesture(
        t.getCenter(find.byKey(Key(handle ? '魔毯排序把手_$from' : '魔毯灵感_$from'))),
      );
      await t.pump(const Duration(milliseconds: 650));
      await t.pump();
      final target = t.getCenter(
        find.byKey(Key(handle ? '魔毯排序把手_$to' : '魔毯灵感_$to')),
      );
      if (handle) {
        final start = t.getCenter(find.byKey(Key('魔毯排序把手_$from')));
        await finger.moveTo(Offset.lerp(start, target, .4)!);
        await t.pump();
        await finger.moveTo(Offset.lerp(start, target, .8)!);
        await t.pump();
        await finger.moveTo(Offset.lerp(start, target, 1.25)!);
      } else {
        await finger.moveTo(target);
      }
      await t.pump(const Duration(milliseconds: 180));
      await finger.up();
      await settle();
    }

    final before = t.getCenter(find.text(second.content));
    await swap(second.id, first.id);
    expect(t.getCenter(find.text(second.content)), before);
    await swap(second.id, first.id, handle: true);
    expect(
      t.getCenter(find.text(second.content)).dy,
      lessThan(t.getCenter(find.text(first.content)).dy),
    );
    await swap(second.id, first.id, handle: true);
    expect(
      t.getCenter(find.text(first.content)).dy,
      lessThan(t.getCenter(find.text(second.content)).dy),
    );

    Future<void> drag(bool hit) async {
      final tile = find.byKey(Key('魔毯灵感_${second.id}'));
      final finger = await t.startGesture(t.getCenter(tile));
      await t.pump(const Duration(milliseconds: 650));
      await t.pump();
      final bin = find.byIcon(CupertinoIcons.trash);
      expect(bin, findsOneWidget);
      expect(find.byKey(const Key('卷轴空白收起层')), findsNothing);
      await finger.moveTo(hit ? t.getCenter(bin) : const Offset(31, 559));
      await t.pump(const Duration(milliseconds: 170));
      await finger.up();
      await settle();
      expect(bin, findsNothing);
    }

    await drag(false);
    expect(find.text('永久删除这条灵感？'), findsNothing);
    await drag(true);
    expect(find.text('永久删除这条灵感？'), findsOneWidget);
    await t.tap(find.text('取消'));
    await settle();
    expect((await db.select(db.inspirations).get()).map((e) => e.id), [
      first.id,
      second.id,
    ]);
    // 写入失败后，原文和再次确认删除的入口都要保留。
    await db.customStatement('''
      CREATE TEMP TRIGGER reject_delete BEFORE DELETE ON inspirations
      BEGIN SELECT RAISE(ABORT, '试验写入失败'); END
    ''');
    await drag(true);
    await t.tap(find.byKey(const Key('永久删除确认按钮')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('删除失败，请重试'), findsOneWidget);
    expect(carpetTrashPending.value, isNull);
    expect(find.text('灵感卷轴 · 2'), findsOneWidget);
    expect(find.text('拖动的灵感'), findsOneWidget);
    await db.customStatement('DROP TRIGGER reject_delete');
    await settle();
    await drag(true);
    await t.tap(find.byKey(const Key('永久删除确认按钮')));
    await settle();
    expect((await db.select(db.inspirations).get()).map((e) => e.id), [
      first.id,
    ]);
    expect(find.text('灵感卷轴 · 1'), findsOneWidget);
    expect(find.text('保留的灵感'), findsOneWidget);
    expect(find.text('拖动的灵感'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(Duration.zero);
    await db.close();
  });
}
