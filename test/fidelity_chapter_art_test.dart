import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../tools/tree_scene/fidelity_canopy.dart';

void main() {
  const base = 'assets/source/magic_tree/fidelity_v1';
  final layout = jsonDecode(File('$base/art_layout.json').readAsStringSync());
  final address = layout['matureChapterAddress'] as Map<String, dynamic>;
  test('当前成熟参考稿十处主干挂点和冠层起点三角落在实心木体', () {
    final layers = layout['matureReferenceVisibleLayers'];
    expect(layers['masterSha256'], FidelityCanopy.masterSha256);
    final image = img.decodePng(
      File('$base/raw/${layers['sourceId']}.png').readAsBytesSync(),
    )!;
    expect([image.width, image.height], layers['canvas']);
    final tree = FidelityCanopy(address);
    final plaque = (layout['currentReferencePlaques'] as List).singleWhere(
      (p) => p['age'] == 'mature',
    );
    expect([
      tree.port(3).dx,
      tree.port(3).dy,
    ], plaque['ports']['chapter-b']['reading']);
    final tri = tree.rootTriangle;
    expect(tree.port(10), (tri.first + tri[1] + tri.last) / 3);
    for (var i = 11; i <= 14; i++) {
      final branch = tree.branch(i);
      final port = tree.port(i);
      expect((port - tree.firstAxes[i - 11].last).distance, lessThan(.001));
      expect(branch.cell.contains(port), isTrue);
      final steps = (branch.metric.length * 2).ceil();
      for (var n = 0; n <= steps; n++) {
        final p = branch.portAt(n / steps);
        expect(
          image.getPixel(p.dx.round(), p.dy.round()).a,
          greaterThanOrEqualTo(248),
          reason: '首层 $i 至挂点的木轴 $p 露空',
        );
      }
      for (var y = -4; y <= 4; y++) {
        for (var x = -4; x <= 4; x++) {
          expect(
            image.getPixel(port.dx.round() + x, port.dy.round() + y).a,
            greaterThanOrEqualTo(248),
          );
        }
      }
    }
    for (var y = 620; y <= 644; y++) {
      final halfWidth = (644 - y) * 10 ~/ 24;
      for (var x = 500 - halfWidth; x <= 500 + halfWidth; x++) {
        expect(image.getPixel(x, y).a, greaterThanOrEqualTo(240));
      }
    }
    for (final point in [...tree.trunkPorts, ...tri, tree.port(10)]) {
      for (var y = -3; y <= 3; y++) {
        for (var x = -3; x <= 3; x++) {
          expect(
            image.getPixel(point.dx.toInt() + x, point.dy.toInt() + y).a,
            greaterThanOrEqualTo(240),
            reason: '挂点 $point',
          );
        }
      }
    }
  });

  test('千章保持百章原位，四叉逐级缩径，挂点沿当前弧长前进', () {
    final tree = FidelityCanopy(address);
    final first = List.generate(100, tree.port);
    final points = List.generate(1000, tree.port);
    expect(points.toSet(), hasLength(1000));
    expect(List.generate(100, tree.port), first);
    final history = FidelityCanopy(address);
    expect(history.port(999), points.last);
    expect(history.cachedBranches, 6);
    for (var i = 999; i >= 10; i--) {
      final b = history.branch(i);
      expect(b.portAt(1), points[i]);
      expect(
        b.metric.length,
        lessThanOrEqualTo(b.cell.size.bottomRight(Offset.zero).distance),
        reason: '索引 $i',
      );
      if (i > 10) {
        final p = 10 + (i - 11) ~/ 4;
        expect(b.parent, p);
        expect(
          b.domain,
          ['crownNW', 'crownNE', 'crownSW', 'crownSE'][(i - 11) % 4],
        );
        expect(b.portAt(0), points[p]);
        final mother = history.branch(p);
        expect(b.radius, (mother.radius * .65).clamp(.8, mother.radius));
      }
      for (final g in [0.0, .25, .5, .75, 1.0]) {
        final port = b.portAt(g);
        expect(
          port,
          b.metric.getTangentForOffset(b.metric.length * g * .8)!.position,
        );
        final e = tree.ellipse;
        final d = port - e.center;
        expect(
          Offset(d.dx / e.width, d.dy / e.height).distance,
          lessThanOrEqualTo(.5),
        );
      }
    }
  });
}
