import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/main.dart';
import 'package:novel_app/presentation/home/home_page.dart';
import 'package:novel_app/presentation/home/planet_scene/planet_scene.dart';
import 'package:novel_app/presentation/home/planet_view.dart';
import 'package:novel_app/presentation/shared/quick_capture/capture_button_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _UnusedRepository extends Fake implements NovelRepository {}

void main() {
  Future<void> shelf(WidgetTester tester, List<String> titles) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final books = [
      for (final (index, title) in titles.indexed)
        Novel(
          id: index + 1,
          title: title,
          planet: 'earth',
          sortOrder: index,
          createdAt: DateTime(2026),
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          advanced3DProvider.overrideWithValue(false),
          novelRepositoryProvider.overrideWithValue(_UnusedRepository()),
          novelsProvider.overrideWith((_) => Stream.value(books)),
          inspirationPoolProvider.overrideWith((_) => Stream.value(const [])),
          creativeCountProvider.overrideWith((_, _) => Stream.value(0)),
          globalCreativeCountProvider.overrideWith((_) => Stream.value(0)),
          planetAssetsProvider.overrideWith(
            (_, _) => Completer<PlanetShaderAssets>().future,
          ),
        ],
        child: const NovelApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('空书架直接点中央星球即可命名作品', (tester) async {
    await shelf(tester, []);
    await tester.tap(find.byKey(const Key('点亮第一颗星球')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('新星球书名输入框')), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('书架按书名查找，空结果可恢复，点选同名作品准确定位', (tester) async {
    await shelf(tester, ['长篇' * 30, 'Moon', '青山', 'Moon']);
    await tester.tap(find.byKey(const Key('作品书架')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('检索书名'));
    await tester.enterText(field, '明月');
    await tester.pumpAndSettle();
    expect(find.text('没有找到这部作品'), findsOneWidget);
    await tester.enterText(field, ' moon ');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('选书_2')), findsOneWidget);
    expect(find.byKey(const Key('选书_3')), findsNothing);
    await tester.tap(find.byKey(const Key('选书_4')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('书名_4')), findsOneWidget);
    expect(find.byKey(const Key('书名_1')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
