import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/fidelity/fidelity_resources.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('章牌与节牌生长时纸面从接枝侧展开，完成后整窗可读', () async {
    final resources = await FidelityResources.load();
    addTearDown(resources.dispose);
    const size = Size(430, 932);
    const slots = ['chapter-a', 'chapter-b', 'section-a', 'section-b'];
    for (final progress in [.65, .82, 1.0]) {
      final recorder = PictureRecorder();
      final paths = <String, Path>{};
      final seats = resources.asset.drawReading(
        Canvas(recorder),
        size,
        paperPaths: paths,
        titles: {for (final slot in slots) slot: ''},
        growthProgress: {for (final slot in slots) slot: progress},
        // 单画真实框和纸面，避免树皮遮住刚展开的透明边缘。
        drawCurrentTree: (
          age: .5,
          ports: resources.growth.reading(.5).ports,
          draw: (_) {},
        ),
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(430, 932);
      picture.dispose();
      final pixels = (await image.toByteData())!;
      image.dispose();
      for (final slot in slots) {
        final paper = seats[slot]!.paper;
        if (progress == .65) {
          expect(paths, isNot(contains(slot)));
          continue;
        }
        final fronts = <int>[];
        for (final dx in [-.22, .22]) {
          final x = (paper.center.dx + paper.width * dx).round();
          int alpha(int y) => pixels.getUint8((y * 430 + x) * 4 + 3);
          if (progress == 1) {
            expect(alpha(paper.center.dy.round()), 255);
            expect(paths[slot]!.contains(paper.center), isTrue);
            continue;
          }
          final rows = [
            for (
              var y = (paper.top + paper.height * .22).ceil();
              y < paper.bottom - paper.height * .18;
              y++
            )
              if (alpha(y) > 8 && alpha(y) < 247) y,
          ];
          expect(rows.length, greaterThanOrEqualTo(4), reason: '$slot 纸面硬切');
          fronts.add(rows.first);
          expect(
            paths[slot]!.contains(Offset(x.toDouble(), rows.first - 2)),
            isFalse,
          );
        }
        if (progress < 1) {
          final lead = fronts.first - fronts.last;
          expect(
            slot.startsWith('chapter') ? lead : -lead,
            greaterThan(0),
            reason: '$slot 应由靠树一侧先长出',
          );
          // 框缘不能在展开前方留下与实体隔开的横线。
          final upper = (paper.top + paper.height * .22).ceil();
          final lower = paper.center.dy.round();
          var isolated = 0;
          for (
            var x = paper.left.floor() - 8;
            x <= paper.right.ceil() + 8;
            x++
          ) {
            int alpha(int y) => pixels.getUint8((y * 430 + x) * 4 + 3);
            for (var y = upper; y < lower; y++) {
              if (alpha(y) > 12 &&
                  alpha(y - 1) == 0 &&
                  alpha(y + 1) == 0 &&
                  alpha(y + 2) == 0) {
                isolated++;
              }
            }
          }
          expect(isolated, lessThan(4), reason: '$slot 展开前方有孤立横线');
        }
      }
    }
  });
}
