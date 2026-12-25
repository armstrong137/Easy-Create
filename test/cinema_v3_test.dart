import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/data/database/app_database.dart';
import 'package:novel_app/presentation/nightfall/cinema.dart';

void main() {
  test('按句放映保留所有原文，避开小数点、右引号和复合字形', () {
    const line = '  “风速 3.14。”\r\n\r\nThen, the sky!  ';
    final cues = cinemaCaptions(line);
    expect(cues.join(), line);
    expect(cues.map((cue) => cue.trim()), ['“风速 3.14。”', 'Then, the sky!']);
    final long = '🌊👩‍👩‍👧‍👧海' * 50;
    final parts = cinemaCaptions(long);
    expect(parts.length, greaterThan(3));
    expect(parts.join(), long);
    expect(parts.expand((c) => c.characters), long.characters);
  });

  Inspiration line(int id, String text) => Inspiration(
    id: id,
    content: text,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
    cardOrder: id,
  );

  testWidgets('在小屏按卡起播，暂停、逐句切换和续写返回的是当前卡', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<int>(
                MaterialPageRoute(
                  builder: (_) => NightCinema(
                    title: '夜航' * 40,
                    cards: [line(1, '入夜。'), line(5, '海风。远山。')],
                    headings: {1: '引子', 5: '第一章'},
                    startId: 5,
                    demo: true,
                    backdrop: 2,
                  ),
                ),
              );
            },
            child: const Text('开始'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('开始'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('海风。'), findsOneWidget);
    await tester.tap(find.byTooltip('暂停'));
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('海风。'), findsOneWidget);
    await tester.tap(find.byTooltip('下一句'));
    await tester.pumpAndSettle();
    expect(find.text('远山。'), findsOneWidget);
    await tester.tap(find.byTooltip('上一句'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上一句'));
    await tester.pumpAndSettle();
    expect(find.text('入夜。'), findsOneWidget);
    await tester.tap(find.text('从这里续写'));
    await tester.pumpAndSettle();
    expect(result, 1);
  });

  testWidgets('放映走到末句停住，重放从开头开始', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NightCinema(
          title: '夜航',
          cards: [line(4, '上船。到岸。')],
          headings: const {},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 9));
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('到岸。'), findsOneWidget);
    await tester.tap(find.byTooltip('重新放映'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('上船。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
