import 'package:flutter/widgets.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';

import 'fidelity_twigs.dart';

/// 无数据库的单章阅读试件。章牌进度与章数、树龄分开传入。
class FidelityDeepReading extends CustomPainter {
  FidelityDeepReading(
    this.asset,
    this.twigs,
    this.index,
    this.title, {
    required this.extent,
    required this.progress,
  });
  final IllustratedArtAsset asset;
  final FidelityTwigs twigs;
  final int index;
  final String title;
  final double extent, progress;
  final paths = <String, Path>{};
  static const slot = 'chapter-a';
  late Rect paper;
  late Offset screenPort;

  @override
  void paint(Canvas canvas, Size size) {
    final growth = (extent - index).clamp(0.0, 1.0);
    final port = twigs.tree.branch(index).portAt(growth);
    final before = Matrix4.fromFloat64List(canvas.getTransform())..invert();
    final seats = asset.drawReading(
      canvas,
      size,
      view: FidelityReadingView.upperChapter,
      upperChapterPort: port,
      titles: {slot: title},
      paperPaths: paths,
      growthProgress: {slot: growth == 1 ? progress : 0},
      drawBehindTree: (target) {
        final transform = before
          ..multiply(Matrix4.fromFloat64List(target.getTransform()));
        screenPort = MatrixUtils.transformPoint(transform, port);
        twigs.draw(target, [index], extent: extent);
      },
    );
    paper = seats[slot]!.paper;
  }

  @override
  bool hitTest(Offset position) => paths[slot]?.contains(position) ?? false;
  @override
  bool shouldRepaint(FidelityDeepReading oldDelegate) => true;
}
