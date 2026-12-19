import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/data/providers.dart';
import 'package:novel_app/data/repositories/inspiration_repository.dart';
import 'package:novel_app/data/repositories/novel_repository.dart';
import 'package:novel_app/presentation/section/card_editor_page.dart';
import 'package:novel_app/presentation/section/section_page.dart';

class _Cards extends Fake implements InspirationRepository {
  final writes = <String>[];
  final bases = <String?>[];
  final copies = <String>[];
  Completer<void>? delay;
  Completer<void>? removeDelay;
  bool fail = false;
  int? removed;

  @override
  Future<void> updateContent(
    int inspirationId,
    String content, {
    String? expectedContent,
  }) async {
    bases.add(expectedContent);
    writes.add(content);
    await delay?.future;
    if (fail) throw StateError('磁盘已满');
  }

  @override
  Future<void> removeFromSection(int inspirationId, {Inspiration? from}) async {
    expect(from?.chapterId, 5);
    await removeDelay?.future;
    removed = inspirationId;
  }

  @override
  Future<Inspiration> addInspiration(
    String content, {
    DateTime? createdAt,
  }) async {
    copies.add(content);
    return Inspiration(
      id: 20,
      content: content,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      cardOrder: 0,
    );
  }
}

class _Titles extends Fake implements NovelRepository {
  final writes = <String>[];
  String stored = '原名';
  @override
  Future<void> renameSection(int id, String title, {String? expectedTitle}) async {
    writes.add(title);
    if (expectedTitle != stored) throw StateError('标题已在其他页面修改');
    stored = title;
  }
}

void main() {
  late _Cards cards;
  late _Titles titles;
  final editor = find.byKey(const Key('全文编辑框'));
  final back = find.byKey(const Key('编辑器返回'));
  final remove = find.byKey(const Key('放回魔毯按钮'));

  Future<void> open(
    WidgetTester tester, {
    bool section = false,
    int? chapterId,
  }) async {
    cards = _Cards();
    titles = _Titles();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          inspirationRepositoryProvider.overrideWithValue(cards),
          novelRepositoryProvider.overrideWithValue(titles),
          sectionCardsProvider.overrideWith((_, _) => Stream.value([])),
        ],
        child: const MaterialApp(home: Scaffold(body: Text('入口'))),
      ),
    );
    final context = tester.element(find.text('入口'));
    Navigator.of(context).push<void>(
      section
          ? MaterialPageRoute<void>(
              builder: (_) =>
                  const SectionPage(sectionId: 4, initialTitle: '原名'),
            )
          : cardEditorRoute(
              context,
              Inspiration(
                id: 3,
                content: '原稿',
                createdAt: DateTime(2026),
                updatedAt: DateTime(2026),
                cardOrder: 0,
                chapterId: chapterId,
              ),
            ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('失焦慢写期间修改，重复返回须等最新稿串行保存', (tester) async {
    await open(tester);
    cards.delay = Completer<void>();
    await tester.enterText(editor, '中稿');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(cards.writes, ['中稿']);
    await tester.enterText(editor, '终稿');
    await tester.tap(back);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(editor, findsOneWidget);
    expect(cards.writes, ['中稿']);
    cards.delay!.complete();
    await tester.pumpAndSettle();
    expect(cards.writes, ['中稿', '终稿']);
    expect(cards.bases, ['原稿', '中稿']);
    expect(find.text('入口'), findsOneWidget);
  });

  testWidgets('连续打字不会无限推迟保存，停笔时仍补写尾稿', (tester) async {
    await open(tester);
    for (var i = 1; i <= 12; i++) {
      await tester.enterText(editor, '正在写第$i行');
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(cards.writes, ['正在写第4行', '正在写第8行', '正在写第12行']);
    expect(cards.bases, ['原稿', '正在写第4行', '正在写第8行']);
    await tester.enterText(editor, '最后一行');
    await tester.pump(const Duration(milliseconds: 700));
    expect(cards.writes.last, '最后一行');
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(cards.writes, hasLength(4));
  });

  testWidgets('持续输入后停顿保存，切后台立即保存，空白不覆盖', (tester) async {
    await open(tester);
    await tester.enterText(editor, '一');
    await tester.enterText(editor, '二');
    await tester.pump(const Duration(seconds: 2));
    expect(cards.writes, ['二']);
    await tester.enterText(editor, '三');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(cards.writes, ['二', '三']);
    await tester.enterText(editor, '   ');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(cards.writes, ['二', '三']);
    expect(find.text('入口'), findsOneWidget);
  });

  testWidgets('系统返回保存失败仍可继续编辑重试', (tester) async {
    await open(tester);
    cards.fail = true;
    await tester.enterText(editor, '保留我');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('保留我'), findsOneWidget);
    expect(find.textContaining('保存失败'), findsOneWidget);
    cards.fail = false;
    await tester.enterText(editor, '继续修改');
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(cards.writes, ['保留我', '继续修改']);
    expect(find.text('入口'), findsOneWidget);
  });

  testWidgets('原记录不可写时另存最新稿到卷轴并返回', (tester) async {
    await open(tester);
    cards.fail = true;
    await tester.enterText(editor, '原稿以外的内容');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.enterText(editor, '最终保留的独立版本');
    await tester.tap(find.text('另存到卷轴并返回'));
    await tester.pumpAndSettle();
    expect(cards.copies, ['最终保留的独立版本']);
    expect(find.text('入口'), findsOneWidget);
  });

  testWidgets('标题改名后改回原名，系统返回保存最新值', (tester) async {
    await open(tester, section: true);
    final title = find.byKey(const Key('小节标题输入框'));
    await tester.enterText(title, '新名');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(titles.writes, ['新名']);
    await tester.enterText(title, '原名');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(titles.writes, ['新名', '原名']);
    expect(find.text('入口'), findsOneWidget);
  });

  testWidgets('池内不用放回', (tester) async {
    await open(tester);
    expect(remove, findsNothing);
  });

  testWidgets('章内卡片须先写完正文再放回', (tester) async {
    await open(tester, chapterId: 5);
    cards.delay = Completer<void>();
    cards.removeDelay = Completer<void>();
    await tester.enterText(editor, '章内改稿');
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(find.textContaining('这一章'), findsOneWidget);
    await tester.tap(find.byKey(const Key('放回魔毯确认按钮')));
    await tester.pumpAndSettle();
    expect(cards.removed, isNull);
    cards.delay!.complete();
    await tester.pumpAndSettle();
    expect(cards.writes, ['章内改稿']);
    expect(tester.widget<TextField>(editor).readOnly, isTrue);
    cards.removeDelay!.complete();
    await tester.pumpAndSettle();
    expect(cards.removed, 3);
    expect(find.text('入口'), findsOneWidget);
  });

  testWidgets('小节冲突时保留输入，明确放弃后退出且不写回', (tester) async {
    await open(tester, section: true);
    titles.stored = '另一窗口的新标题';
    await tester.enterText(find.byKey(const Key('小节标题输入框')), '本页的修改');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('本页的修改'), findsOneWidget);
    final attempts = titles.writes.length;
    await tester.tap(find.text('放弃未保存的标题并返回'));
    await tester.pumpAndSettle();
    expect(find.text('入口'), findsOneWidget);
    expect(titles.writes, hasLength(attempts));
    expect(titles.stored, '另一窗口的新标题');
  });
}
