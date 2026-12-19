import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'fidelity_growth.dart';
import 'fidelity_late.dart';
import 'fidelity_live_crown.dart';
import 'fidelity_sapling.dart';

/// 成熟母稿由阅读场景持有，生长书另载幼树、枝条与接地阴影。
class BookGrowth {
  BookGrowth(
    this.tree,
    this.seed,
    this.middle,
    this.branch,
    this.master,
    this.shadow, {
    this.crown,
    this.atlas,
    this.bare,
  });
  final LiveCrown? crown;
  final ui.Image? atlas, bare;
  final LateGrowth tree;
  final ui.Image seed, middle, branch, master, shadow;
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
    final meta = await data('canopy');
    final program = await ui.FragmentProgram.fromAsset(
      'shaders/fidelity_canopy.frag',
    );
    final pages = await Future.wait(
      [
        'seed',
        'middle',
        'branch',
        'ground-contact',
        'canopy',
        'bare',
      ].map(image),
      cleanUp: (page) => page.dispose(),
    );
    try {
      final crown = LiveCrown(program, master, pages[4], meta, bare: pages[5]);
      return BookGrowth(
        tree,
        pages[0],
        pages[1],
        pages[2],
        master,
        pages[3],
        crown: crown,
        atlas: pages[4],
        bare: pages[5],
      );
    } catch (_) {
      for (final page in pages) {
        page.dispose();
      }
      rethrow;
    }
  }

  void drawBody(Canvas canvas, double age) {
    tree.draw(
      canvas,
      age,
      seed,
      middle,
      branch,
      master,
      matureCrown: crown?.pose(0, 0, 0, age: age),
    );
  }

  void drawGround(Canvas canvas, double age) {
    // 根幅从幼苗约 206 展至中龄 397，再随成熟根盘展开至母稿原位。
    final early = ((age - .32) / .1).clamp(0.0, 1.0);
    final late = ((age - .8) / .2).clamp(0.0, 1.0);
    final width = .25 + .22 * early + .53 * late;
    canvas.save();
    canvas.translate(544 - 20 * early * (1 - late), 1325);
    canvas.scale(width, math.sqrt(width));
    canvas.drawImage(
      shadow,
      const Offset(-544, -47),
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();
  }

  // 按全龄实绘的木轴截面定位承托枝，坐标与树体共用 1088 宽母稿。
  CurrentReadingTree reading(double age) {
    const lower = [540, 540, 510, 480, 505, 515, 520, 525, 535, 465, 445];
    const upper = [540, 540, 545, 490, 490, 495, 505, 520, 490, 470, 460];
    const lowerSection = [
      540,
      540,
      524,
      486,
      522,
      535,
      545,
      555,
      562,
      535,
      530,
    ];
    const upperSection = [
      540,
      540,
      542,
      542,
      545,
      550,
      556,
      570,
      560,
      540,
      530,
    ];
    final step = age * 10;
    final i = step.floor().clamp(0, 9);
    double axis(List<int> x) => x[i] + (x[i + 1] - x[i]) * (step - i);
    final x = axis(lower), shoulder = axis(upper);
    // 上排随幼苗同一 UV 顶点上移，待中龄分叉展开后再交给新木轴。
    final seedPose = age <= .18 ? seedlingPose(age) : null;
    final sapling = age > .18 && age < .3 ? tree.early.at(age) : null;
    Offset upperPort(double sourceX, Offset end) {
      if (age >= .3) return end;
      final uv = Offset(sourceX, 300);
      final Offset point;
      if (seedPose != null) {
        point =
            const Offset(544, 1325) +
            (seedPose.project(uv) - const Offset(523.5, 1316)) *
                (810 / 1222 * 1088 / 1254);
      } else {
        final mesh = sapling!.young;
        point = mesh.positions[mesh.uv.indexOf(uv)];
      }
      return Offset.lerp(point, end, ((age - .27) / .03).clamp(0.0, 1.0))!;
    }

    // 幼干前两次弯曲的峰值在节点中间。
    double bend(double peak) => (1 - (age - peak).abs() / .05).clamp(0.0, 1.0);
    final width =
        ((age - .2) / .2).clamp(0.0, 1.0) * ((1 - age) / .2).clamp(0.0, 1.0);
    return (
      age: age,
      draw: (canvas) {
        drawGround(canvas, age);
        if (sapling != null) {
          sapling.draw(canvas, seed, middle);
        } else {
          drawBody(canvas, age);
        }
      },
      ports: {
        'chapter-b': Offset(x - 35 * width, 1000),
        'section-b': Offset(
          axis(lowerSection) + 7 * bend(.15) - 6 * bend(.25),
          975,
        ),
        'chapter-a': upperPort(490, Offset(shoulder, 535)),
        'section-a': upperPort(
          575,
          Offset(
            axis(upperSection),
            555 + 63 * ((.4 - age) / .05).clamp(0.0, 1.0),
          ),
        ),
      },
    );
  }

  void dispose() {
    crown?.dispose();
    atlas?.dispose();
    bare?.dispose();
    seed.dispose();
    middle.dispose();
    branch.dispose();
    shadow.dispose();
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
    assets.drawGround(canvas, age);
    assets.drawBody(canvas, age);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BookGrowthPainter old) =>
      assets != old.assets || age != old.age;
}
