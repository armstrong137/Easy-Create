import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';

import 'fidelity_candidate_preview.dart';

void main() {
  testWidgets('独立复验画布避开系统安全区', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(padding: EdgeInsets.fromLTRB(24, 59, 24, 34)),
          child: FidelityCandidatePreview(),
        ),
      ),
    );
    expect(
      tester.getRect(find.byType(IllustratedArtTree)),
      const Rect.fromLTRB(24, 59, 776, 566),
    );
  });

  testWidgets('独立复验可切换树龄和镜头并收起菜单', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: FidelityCandidatePreview(controls: true)),
    );
    final scene = find.byType(IllustratedArtTree);
    await tester.longPress(scene);
    await tester.pumpAndSettle();
    await tester.tap(find.text('中龄 · 下方双牌'));
    await tester.pumpAndSettle();
    final middle = tester.widget<IllustratedArtTree>(scene);
    expect(middle.manifest, 'tree_fidelity_middle/tree_art.json');
    expect(middle.readingView, FidelityReadingView.lowerPair);
    expect(find.text('中龄 · 下方双牌'), findsNothing);

    await tester.longPress(scene);
    await tester.pumpAndSettle();
    await tester.tap(find.text('幼苗 · 全景'));
    await tester.pumpAndSettle();
    final seedling = tester.widget<IllustratedArtTree>(scene);
    expect(seedling.manifest, 'tree_fidelity_seedling/tree_art.json');
    expect(seedling.readingView, isNull);
  });
}
