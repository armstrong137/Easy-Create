import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/organic_tree_camera_layout.dart';
import 'package:novel_app/presentation/outline/tree_scene/organic_tree_study.dart';

// 仅锁定现有四叉地址和挂点行为，后续美术域不能直接沿用旧枝架。
const _boundaries = [9, 10, 30, 31, 94, 95, 350, 351, 499, 500, 998, 999];

void main() {
  test('百章追加到千章，既有地址不移位，全部父链逐边接入正确象限', () {
    final initial = OrganicTreeFrame(1, chapterCount: 100);
    final saved = List.generate(
      100,
      (i) => initial.chapterAttachment(i)!.point,
    );
    final expanded = OrganicTreeFrame(1, chapterCount: 1000, previous: initial);
    expect(
      List.generate(100, (i) => expanded.chapterAttachment(i)!.point),
      saved,
    );
    final anchors = <Offset>{};
    for (var i = 0; i < 1000; i++) {
      final point = expanded.chapterAttachment(i)!.point;
      expect(anchors.add(point), isTrue, reason: '索引 $i 挂点重复');
      if (i < 10) {
        expect(point, OrganicTreeFrame.trunkPoint(.14 + .08 * i));
        continue;
      }
      final branch = OrganicTreeFrame.canopyBranch(i);
      final metric = branch.metric;
      expect(point, metric.getTangentForOffset(metric.length * .8)!.position);
      final start = metric.getTangentForOffset(0)!.position;
      if (i == 10) {
        expect(branch.parent, isNull);
        expect(start, OrganicTreeFrame.trunkPoint(.72));
        continue;
      }
      final parent = (i - 11) ~/ 4;
      expect(branch.parent, parent, reason: '索引 $i 的父地址');
      final mother = expanded.chapterAttachment(parent + 10)!;
      expect(start, mother.point);
      expect(mother.wood.contains(start), isTrue);
      final cell = OrganicTreeFrame.canopyBranch(parent + 10).cell;
      final corners = [
        cell.topLeft,
        cell.topRight,
        cell.bottomLeft,
        cell.bottomRight,
      ];
      expect(
        branch.cell,
        Rect.fromPoints(cell.center, corners[(i - 11) % 4]),
        reason: '索引 $i 的象限',
      );
    }

    for (final i in [..._boundaries, ..._boundaries.reversed]) {
      final first = i == 9 ? 8 : i;
      final camera = OrganicTreeCameraLayout(
        const Size(360, 800),
        1000,
        first,
        focusedChapter: i,
      );
      expect(camera.visibleChapterCount, i == 9 ? 2 : 1);
      final hit = camera.attachment(
        right: false,
        index: i - first,
        frame: expanded,
      )!;
      expect(hit.point, OrganicTreeFrame.chapterPoint(i));
      expect(expanded.age, 1);
    }
  });

  test('跨层追加每四分之一进度只伸展新枝，母枝实体承托且既有挂点不跳动', () {
    for (final i in _boundaries.skip(1)) {
      final branch = OrganicTreeFrame.canopyBranch(i);
      var frame = OrganicTreeFrame(1, chapterCount: i.toDouble());
      final old = List.generate(i, (j) => frame.chapterAttachment(j)!.point);
      expect(frame.chapterAttachment(i), isNull);
      expect(frame.limbs.any((limb) => limb.spine == branch.spine), isFalse);
      for (final g in [.25, .5, .75, 1.0]) {
        frame = OrganicTreeFrame(1, chapterCount: i + g, previous: frame);
        final limb = frame.limbs.singleWhere((l) => l.spine == branch.spine);
        final why = '索引 $i，进度 $g';
        expect(limb.growth, g, reason: why);
        expect(
          limb.sections.last.center,
          branch.metric.getTangentForOffset(branch.metric.length * g)!.position,
          reason: why,
        );
        final mother = branch.parent == null
            ? frame.trunkWood
            : frame.chapterAttachment(branch.parent! + 10)!.wood;
        expect(
          mother.contains(limb.sections.first.center),
          isTrue,
          reason: why,
        );
        expect(
          frame.chapterAttachment(i)?.point,
          g < .8 ? null : branch.anchor,
          reason: why,
        );
        expect(
          List.generate(i, (j) => frame.chapterAttachment(j)!.point),
          old,
          reason: why,
        );
      }
    }
  });
}
