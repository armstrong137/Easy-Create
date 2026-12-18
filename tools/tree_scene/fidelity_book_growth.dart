import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'fidelity_growth.dart';
import 'fidelity_late.dart';
import 'fidelity_sapling.dart';

/// 成熟母稿由阅读场景持有，额外三页只在使用生长书时解码。
class BookGrowth {
  BookGrowth(this.tree, this.seed, this.middle, this.branch, this.master);
  final LateGrowth tree;
  final ui.Image seed, middle, branch, master;
  static Future<BookGrowth> load(
    String root,
    Future<ui.Image> Function(String) image,
    ui.Image master,
  ) async {
    Future<dynamic> data(String name) async =>
        jsonDecode(await rootBundle.loadString('$root/$name.json'));
    final ages = (await data('current_age_ports'))['ages'];
    List<Offset> points(int i) => [
      for (final p in ages[i]['points'])
        Offset(p[0].toDouble(), p[1].toDouble() - (i == 1 ? 11 : 0)),
    ];
    final early = SaplingGrowth(
      SeedlingBridge(points(0), points(1)),
      await data('sapling_sections'),
    );
    final tree = LateGrowth(early, await data('late_sections'));
    final pages = await Future.wait(
      ['seed', 'middle', 'branch'].map(image),
      cleanUp: (page) => page.dispose(),
    );
    return BookGrowth(tree, pages[0], pages[1], pages[2], master);
  }

  void dispose() {
    seed.dispose();
    middle.dispose();
    branch.dispose();
  }
}

class BookGrowthPainter extends CustomPainter {
  BookGrowthPainter(this.assets, this.age);
  final BookGrowth assets;
  final double age;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 1088, size.height / 1446);
    if (scale <= 0) return;
    canvas.save();
    canvas.translate(
      (size.width - 1088 * scale) / 2,
      (size.height - 1446 * scale) / 2,
    );
    canvas.scale(scale);
    assets.tree.draw(
      canvas,
      age,
      assets.seed,
      assets.middle,
      assets.branch,
      assets.master,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(BookGrowthPainter old) =>
      assets != old.assets || age != old.age;
}
