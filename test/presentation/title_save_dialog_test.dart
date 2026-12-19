import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/shared/title_save_dialog.dart';

void main() {
  testWidgets('慢写时双击只提交一次，失败可沿用原文重试', (tester) async {
    final writes = <String>[];
    final first = Completer<void>();
    await tester.pumpWidget(MaterialApp(home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          child: const Text('改名'),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => TitleSaveDialog(
              write: (title) async {
                writes.add(title);
                if (writes.length == 1) await first.future;
              },
              builder: (controller, submit, error) => AlertDialog(
                content: TextField(controller: controller),
                actions: [
                  if (error != null) Text(error),
                  TextButton(onPressed: submit, child: const Text('保存')),
                ],
              ),
            ),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('改名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '保留的新标题');
    await tester.tap(find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(writes, ['保留的新标题']);
    expect(find.byType(AlertDialog), findsOneWidget);
    first.completeError(StateError('写入失败'));
    await tester.pumpAndSettle();
    expect(find.text('保存失败，内容已保留，请重试'), findsOneWidget);
    expect(find.text('保留的新标题'), findsOneWidget);
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(writes, ['保留的新标题', '保留的新标题']);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
