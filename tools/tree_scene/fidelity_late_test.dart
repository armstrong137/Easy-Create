import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'fidelity_growth.dart';
import 'fidelity_sapling.dart';
import 'fidelity_late.dart';
import 'fidelity_live_crown.dart';
import 'fidelity_canopy.dart';
import 'fidelity_twigs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('全龄实绘，低右枝同帧端口、可见网格与成熟原稿核对', () async {
    const dir = 'assets/source/magic_tree/fidelity_v1';
    final ages =
        jsonDecode(
              await File('$dir/current_age_ports.json').readAsString(),
            )['ages']
            as List;
    Future<Image> load(String name, {String root = dir}) async {
      final codec = await instantiateImageCodec(
        await File('$root/$name').readAsBytes(),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      addTearDown(image.dispose);
      return image;
    }

    final seed = await load(ages[0]['source']),
        middle = await load(ages[1]['source']),
        mature = await load(ages[2]['source']),
        branch = await load('raw/young-low-right-bough-v1.png');
    List<Offset> points(int k) => [
      for (final xy in ages[k]['points'])
        Offset(xy[0].toDouble(), xy[1].toDouble()),
    ];
    final bridge = SeedlingBridge(points(0), [
      for (final p in points(1)) p.translate(0, -11),
    ]);
    final early = SaplingGrowth(
      bridge,
      jsonDecode(await File('$dir/sapling_sections.json').readAsString()),
    );
    final tree = LateGrowth(
      early,
      jsonDecode(await File('$dir/late_sections.json').readAsString()),
    );
    final out = Directory('build/qa/late')..createSync(recursive: true);
    // 用两龄实际绘制的三角索引反算枝颈，记录交接时两层位置差。
    final layout = jsonDecode(
      await File('$dir/art_layout.json').readAsString(),
    );
    final bindings = <String, Object>{};
    final tracks = <String, List<List<num>>>{};
    for (final age in ['middle', 'mature']) {
      final regions =
          layout['${age}ReferenceHiddenExtensionsDraft']['regions'] as List;
      GrowthMesh mesh(LateFrame frame) =>
          age == 'middle' ? frame.wood : frame.outer;
      final source = mesh(tree.at(.7));
      for (final region in regions) {
        final name = "$age/${region['id']}";
        final xy = region['pivot'];
        final point = Offset(xy[0].toDouble(), xy[1].toDouble());
        for (var i = 0; i < source.indices.length; i += 3) {
          final ids = source.indices.sublist(i, i + 3);
          final a = source.uv[ids.first];
          final u = source.uv[ids[1]] - a, v = source.uv[ids[2]] - a;
          double cross(Offset p, Offset q) => p.dx * q.dy - p.dy * q.dx;
          final det = cross(u, v);
          if (det == 0) continue;
          final b = cross(point - a, v) / det, c = cross(u, point - a) / det;
          if (b < 0 || c < 0 || b + c > 1) continue;
          final weights = [1 - b - c, b, c];
          Offset project(List<Offset> vertices) => List.generate(
            3,
            (k) => vertices[ids[k]] * weights[k],
          ).reduce((p, q) => p + q);
          expect((project(source.uv) - point).distance, lessThan(1e-6));
          bindings[name] = {
            'triangle': i ~/ 3,
            'indices': ids,
            'weights': weights,
            'uv': xy,
          };
          final track = tracks[name] = <List<num>>[];
          for (var tick = 210; tick <= 300; tick++) {
            final p = project(mesh(tree.at(tick / 300)).positions);
            if (age == 'middle' && tick == 210) {
              final start = tree.trunk.project(point) + LateGrowth.shift;
              expect((p - start).distance, lessThan(1e-6));
            }
            if (age == 'mature' && tick == 300) {
              expect((p - point).distance, lessThan(1e-6));
            }
            track.add([tick, p.dx, p.dy]);
          }
          break;
        }
        expect(bindings.containsKey(name), isTrue, reason: name);
      }
    }
    expect(bindings, hasLength(6));
    File(
      '${out.path}/crown-bindings.json',
    ).writeAsStringSync(jsonEncode(bindings));
    File('${out.path}/crown-tracks.json').writeAsStringSync(jsonEncode(tracks));
    if (const bool.fromEnvironment('CROWN_JOINTS')) {
      final sheet = await load('raw/plaque-support-sheet-v1.png');
      final twigs = FidelityTwigs(
        FidelityCanopy(layout['matureChapterAddress']),
        mature,
        supportSheet: sheet,
      );
      final report = <List<int>>[];
      final folder = Directory('${out.path}/joints')
        ..createSync(recursive: true);
      for (var tick = 210; tick <= 300; tick++) {
        final age = tick / 300;
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        tree.draw(canvas, age, seed, middle, branch, mature);
        final body = recorder.endRecording();
        final treeImage = await body.toImage(1088, 1000);
        final pixels = (await treeImage.toByteData())!;
        treeImage.dispose();
        final combined = PictureRecorder();
        final target = Canvas(combined)
          ..drawColor(const Color(0xfff5ead0), BlendMode.src);
        final row = [tick];
        for (final id in [
          'left-middle-crown',
          'rear-crown',
          'right-front-crown',
        ]) {
          Offset anchor(String part) {
            final p = tracks['$part/$id']![tick - 210];
            return Offset(p[1].toDouble(), p[2].toDouble());
          }

          final root = anchor('middle'), tip = anchor('mature');
          if (tick ==
              const {
                'left-middle-crown': 242,
                'rear-crown': 235,
                'right-front-crown': 272,
              }[id]) {
            final f = tree.at(age);
            Future<ByteData> drawLayer(GrowthMesh mesh, Image texture) async {
              final rec = PictureRecorder();
              mesh.draw(Canvas(rec), texture);
              final picture = rec.endRecording();
              final image = await picture.toImage(1088, 1000);
              picture.dispose();
              final data = (await image.toByteData())!;
              image.dispose();
              return data;
            }

            final old = await drawLayer(f.wood, middle);
            final next = await drawLayer(f.outer, mature);
            final route = _jointRoute(old, next, root, tip);
            File(
              '${folder.path}/$id.json',
            ).writeAsStringSync(jsonEncode(route));
            expect(route, isNotEmpty, reason: id);
            final split = route.indexWhere((p) => p[2] == 1);
            // 两龄分别反投影到原稿，标出相同屏幕坐标下真正参与交接的纹素。
            // 手工沿两龄原稿可见木轴布点，独立于透明度最短路。
            final axes = const {
              'left-middle-crown': [
                [
                  Offset(318, 745),
                  Offset(342, 748),
                  Offset(338, 723),
                  Offset(352, 705),
                ],
                [
                  Offset(188, 678),
                  Offset(217, 686),
                  Offset(240, 695),
                  Offset(262, 708),
                ],
              ],
              'rear-crown': [
                [
                  Offset(516, 405),
                  Offset(534, 386),
                  Offset(540, 369),
                  Offset(547, 342),
                  Offset(561, 331),
                ],
                [
                  Offset(486, 315),
                  Offset(497, 281),
                  Offset(504, 259),
                  Offset(506, 234),
                  Offset(506, 209),
                ],
              ],
              'right-front-crown': [
                [
                  Offset(714, 594),
                  Offset(742, 585),
                  Offset(771, 595),
                  Offset(800, 599),
                  Offset(824, 601),
                ],
                [
                  Offset(726, 621),
                  Offset(750, 630),
                  Offset(777, 626),
                  Offset(786, 628),
                ],
              ],
            }[id]!;
            final samples = [
              for (final axis in axes)
                [
                  for (var i = 1; i < axis.length; i++)
                    for (var j = 0; j < 32; j++)
                      Offset.lerp(axis[i - 1], axis[i], j / 32)!,
                  axis.last,
                ],
            ];
            final gaps = <List<num>>[];
            for (var t = 210; t <= 300; t++) {
              final pose = tree.at(t / 300);
              final projected = <List<Offset>>[];
              for (final mesh in [pose.wood, pose.outer]) {
                final uv = GrowthMesh(mesh.uv, mesh.uv, mesh.indices);
                projected.add([
                  for (final p in samples[projected.length])
                    _carryPoint(uv, mesh, p),
                ]);
              }
              var gap = double.infinity;
              var a = 0, b = 0;
              for (var i = 0; i < projected.first.length; i++) {
                for (var j = 0; j < projected.last.length; j++) {
                  final delta =
                      (projected.first[i] - projected.last[j]).distance;
                  if (delta < gap) {
                    gap = delta;
                    a = i;
                    b = j;
                  }
                }
              }
              final p = samples.first[a], q = samples.last[b];
              gaps.add([t, gap, p.dx, p.dy, q.dx, q.dy]);
            }
            File(
              '${folder.path}/$id-wood.json',
            ).writeAsStringSync(jsonEncode(gaps));
            // 固定 V37 的取样时刻与木轴坐标，避免改动展宽后对比窗口漂移。
            final best = const {
              'left-middle-crown': [240, 0, 336, 747.25, 227.0625, 689.9375],
              'rear-crown': [229, 0, 526.125, 394.3125, 506, 212.90625],
              'right-front-crown': [
                281,
                0,
                805.25,
                599.4375,
                726.75,
                621.28125,
              ],
            }[id]!;
            final fixed = <List<num>>[];
            final visible = <List<num>>[];
            final strip = PictureRecorder();
            final detail = Canvas(strip)
              ..drawColor(const Color(0xfff5ead0), BlendMode.src);
            for (var half = -24; half <= 24; half++) {
              final time = best.first + half / 2;
              final pose = tree.at(time / 300);
              final row = <num>[time];
              for (final side in [0, 1]) {
                final mesh = side == 0 ? pose.wood : pose.outer;
                final texture = side == 0 ? middle : mature;
                final point = _carryPoint(
                  GrowthMesh(mesh.uv, mesh.uv, mesh.indices),
                  mesh,
                  Offset(
                    best[2 + 2 * side].toDouble(),
                    best[3 + 2 * side].toDouble(),
                  ),
                );
                final rec = PictureRecorder();
                final origin = Offset(
                  48.0 - point.dx.floor(),
                  48.0 - point.dy.floor(),
                );
                final local = Canvas(rec)..translate(origin.dx, origin.dy);
                mesh.draw(local, texture);
                final picture = rec.endRecording();
                final image = await picture.toImage(96, 96);
                picture.dispose();
                final data = (await image.toByteData())!;
                int alpha(int x, int y) => data.getUint8((y * 96 + x) * 4 + 3);
                var hits = 0;
                for (var y = 44; y <= 52; y++) {
                  for (var x = 44; x <= 52; x++) {
                    if (alpha(x, y) >= 200) hits++;
                  }
                }
                row.addAll([point.dx, point.dy, alpha(48, 48), hits]);
                if (side == 0) {
                  final pair = PictureRecorder();
                  final scene = Canvas(pair);
                  for (final x in [0, 96]) {
                    scene.save();
                    scene.clipRect(Rect.fromLTWH(x.toDouble(), 0, 96, 96));
                    scene.translate(origin.dx + x, origin.dy);
                    pose.twig.draw(scene, branch);
                    pose.inner.draw(scene, seed);
                    if (x == 0) pose.wood.draw(scene, middle);
                    pose.outer.draw(scene, mature);
                    scene.restore();
                  }
                  final recorded = pair.endRecording();
                  final views = await recorded.toImage(192, 96);
                  recorded.dispose();
                  final pixels = (await views.toByteData())!;
                  var core = 0, area = 0, peak = 0;
                  for (var y = 0; y < 96; y++) {
                    for (var x = 0; x < 96; x++) {
                      var delta = 0;
                      for (var c = 0; c < 4; c++) {
                        final i = (y * 192 + x) * 4 + c;
                        final diff =
                            (pixels.getUint8(i) - pixels.getUint8(i + 384))
                                .abs();
                        if (diff > delta) delta = diff;
                      }
                      if (delta > peak) peak = delta;
                      if (delta >= 8) {
                        area++;
                        if ((x - 48).abs() <= 4 && (y - 48).abs() <= 4) core++;
                      }
                    }
                  }
                  visible.add([time, core, area, peak]);
                  if (half % 12 == 0) {
                    for (final x in [0, 96]) {
                      detail.drawImageRect(
                        views,
                        Rect.fromLTWH(x.toDouble(), 0, 96, 96),
                        Rect.fromLTWH((half + 24) * 8.0, 192.0 + x, 96, 96),
                        Paint(),
                      );
                    }
                  }
                  views.dispose();
                }
                if (half % 12 == 0) {
                  final corner = Offset((half + 24) * 8.0, side * 96.0);
                  detail.drawImage(image, corner, Paint());
                  detail.drawCircle(
                    corner + origin + point,
                    6,
                    Paint()
                      ..style = PaintingStyle.stroke
                      ..color = const Color(0xffff3159),
                  );
                }
                image.dispose();
              }
              fixed.add(row);
            }
            final sequence = strip.endRecording();
            File(
              '${folder.path}/$id-visible.json',
            ).writeAsStringSync(jsonEncode(visible));
            final film = await sequence.toImage(480, 384);
            sequence.dispose();
            final bytes = await film.toByteData(format: ImageByteFormat.png);
            film.dispose();
            File(
              '${folder.path}/$id-fixed.png',
            ).writeAsBytesSync(bytes!.buffer.asUint8List());
            File(
              '${folder.path}/$id-fixed.json',
            ).writeAsStringSync(jsonEncode(fixed));
            final audit = PictureRecorder();
            final overlay = Canvas(audit)
              ..drawColor(const Color(0xfff5ead0), BlendMode.src);
            final sources = <List<num>>[];
            for (final side in [0, 1]) {
              final mesh = side == 0 ? f.wood : f.outer;
              final original = GrowthMesh(mesh.uv, mesh.uv, mesh.indices);
              final points = <Offset>[];
              for (final p in route.where((p) => p[2] == side)) {
                final screen = Offset(p[0] + .5, p[1] + .5);
                final uv = _carryPoint(mesh, original, screen);
                expect(
                  (_carryPoint(original, mesh, uv) - screen).distance,
                  lessThan(1e-6),
                );
                points.add(uv);
                sources.add([side, uv.dx, uv.dy]);
              }
              final joint = side == 0 ? points.last : points.first;
              overlay.save();
              overlay.translate(360.0 * side, 0);
              overlay.clipRect(Offset.zero & const Size(360, 360));
              overlay.translate(180 - joint.dx, 180 - joint.dy);
              overlay.drawImage(
                side == 0 ? middle : mature,
                Offset.zero,
                Paint(),
              );
              overlay.drawPoints(
                PointMode.polygon,
                points,
                Paint()
                  ..color = const Color(0xff00ffff)
                  ..strokeWidth = 1.5,
              );
              overlay.drawPoints(
                PointMode.polygon,
                axes[side],
                Paint()
                  ..color = const Color(0xff68ff80)
                  ..strokeWidth = 1.5,
              );
              overlay.drawCircle(
                joint,
                6,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2
                  ..color = const Color(0xffff3159),
              );
              overlay.restore();
            }
            final proof = audit.endRecording();
            final preview = await proof.toImage(720, 360);
            proof.dispose();
            final png = await preview.toByteData(format: ImageByteFormat.png);
            preview.dispose();
            File(
              '${folder.path}/$id-uv.png',
            ).writeAsBytesSync(png!.buffer.asUint8List());
            File(
              '${folder.path}/$id-uv.json',
            ).writeAsStringSync(jsonEncode(sources));
            final travel = <List<num>>[];
            for (var step = -12; step <= 12; step++) {
              final frame = tree.at((tick + step) / 300);
              final before = step < 0;
              final index = before
                  ? ((split - 1) * (step + 12) / 12).round()
                  : split + ((route.length - split - 1) * step / 12).round();
              final at = route[index];
              final point = Offset(at[0] + .5, at[1] + .5);
              final mesh = before ? frame.wood : frame.outer;
              final moved = _carryPoint(before ? f.wood : f.outer, mesh, point);
              final layer = await drawLayer(mesh, before ? middle : mature);
              final alpha = layer.getUint8(
                (moved.dy.floor() * 1088 + moved.dx.floor()) * 4 + 3,
              );
              travel.add([tick + step, moved.dx, moved.dy, alpha]);
            }
            File(
              '${folder.path}/$id-motion.json',
            ).writeAsStringSync(jsonEncode(travel));
            for (final sample in travel) {
              expect(
                sample.last,
                greaterThanOrEqualTo(200),
                reason: '$id $sample',
              );
            }
          }
          final mesh = twigs.supportMesh(root, tip, 1, left: tip.dx < root.dx);
          expect(minArea(mesh, mesh), greaterThan(0), reason: '$tick $id');
          final rec = PictureRecorder();
          mesh.draw(Canvas(rec), sheet);
          final limb = rec.endRecording();
          target.drawPicture(limb);
          final image = await limb.toImage(1088, 1000);
          limb.dispose();
          final data = (await image.toByteData())!;
          image.dispose();
          var visible = 0;
          for (var i = 3; i < data.lengthInBytes; i += 4) {
            if (data.getUint8(i) >= 128 && pixels.getUint8(i) < 128) visible++;
          }
          row.add(visible);
        }
        report.add(row);
        target.drawPicture(body);
        body.dispose();
        final pic = combined.endRecording();
        final frame = await pic.toImage(1088, 1000);
        pic.dispose();
        final bytes = await frame.toByteData(format: ImageByteFormat.png);
        frame.dispose();
        await File(
          '${folder.path}/$tick.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
      }
      File('${folder.path}/visible.json').writeAsStringSync(jsonEncode(report));
    }
    if (const bool.fromEnvironment('LIVE_CROWN')) {
      final program = await FragmentProgram.fromAsset(
        'shaders/fidelity_canopy.frag',
      );
      Future<LiveCrown> crown(String name, Image source, {Image? bare}) async {
        final root = 'build/qa/fidelity-execution-baseline/$name';
        final atlas = await load('canopy.png', root: root);
        final meta = jsonDecode(await File('$root/canopy.json').readAsString());
        final result = LiveCrown(program, source, atlas, meta, bare: bare);
        addTearDown(result.dispose);
        return result;
      }

      final m = await crown('middle-canopy-joint-audit-aligned', middle);
      final f = await crown('mature-canopy-joint-audit', mature);
      final results = <Map<String, num>>[];
      final timings = <Map<String, num>>[];
      final board = PictureRecorder();
      final view = Canvas(board)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      final stats = <List<int>>[];
      final bare = await load('raw/mature-bare-candidate-v1.png');
      final skeleton = await crown(
        'mature-canopy-joint-audit',
        mature,
        bare: bare,
      );
      // 相同投影分层检查八成近景中的旧枝外露。
      final layers = PictureRecorder();
      final board45 = Canvas(layers)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      final pose45 = tree.at(.8);
      for (var i = 0; i < 4; i++) {
        board45.save();
        board45.translate(i % 2 * 520.0, i ~/ 2 * 480.0);
        board45.clipRect(const Rect.fromLTWH(0, 0, 520, 480));
        board45.translate(-350, -390);
        if (i == 0 || i == 3) pose45.twig.draw(board45, branch);
        if (i == 1 || i == 3) {
          pose45.inner.draw(board45, seed);
          pose45.wood.draw(board45, middle);
        }
        if (i >= 2)
          pose45.outer.draw(
            board45,
            mature,
            crown: skeleton.pose(0, 0, 0, age: .8),
          );
        board45.restore();
      }
      final lp = layers.endRecording();
      final li = await lp.toImage(1040, 960);
      lp.dispose();
      final pixels = (await li.toByteData())!;
      int exposed(int x0, int y0, int x1, int y1) {
        var count = 0;
        for (var y = y0; y < y1; y++) {
          for (var x = x0; x < x1; x++) {
            final i = ((480 + y) * 1040 + x) * 4;
            for (var c = 0; c < 3; c++) {
              if ((pixels.getUint8(i + c) - pixels.getUint8(i + c + 520 * 4))
                      .abs() >=
                  8) {
                count++;
                break;
              }
            }
          }
        }
        return count;
      }

      expect(exposed(300, 390, 412, 476), 0, reason: '旧低枝露出');
      expect(exposed(200, 130, 284, 241), lessThan(4079), reason: '旧干外露未改善');
      final lb = await li.toByteData(format: ImageByteFormat.png);
      li.dispose();
      File('${out.path}/layers.png').writeAsBytesSync(lb!.buffer.asUint8List());
      // 固定在右冠原稿坐标量测，排除镜头位移和旧树遮挡。
      const region = Rect.fromLTWH(600, 400, 488, 500);
      Future<ByteData> sampleCrown(LiveCrown? crown, Image source) async {
        final rec = PictureRecorder();
        final canvas = Canvas(rec)..translate(-region.left, -region.top);
        void paint(FragmentShader? shader) {
          if (shader == null) {
            canvas.drawImage(source, Offset.zero, Paint());
          } else {
            canvas.drawRect(region, Paint()..shader = shader);
          }
        }

        if (crown == null) {
          paint(null);
        } else {
          crown.draw(canvas, paint, areas: [region]);
        }
        final pic = rec.endRecording();
        final image = await pic.toImage(488, 500);
        pic.dispose();
        final data = (await image.toByteData())!;
        image.dispose();
        return data;
      }

      final woodPixels = await sampleCrown(null, bare);
      final edgeRows = <List<int>>[];
      for (final angle in [0.0, -8.0, 8.0]) {
        ByteData? previous;
        for (var tick = 219; tick <= 273; tick++) {
          final age = tick / 300;
          final leaves = await sampleCrown(
            f.pose(angle, -angle, angle / 2, age: age),
            mature,
          );
          final current = await sampleCrown(
            skeleton.pose(angle, -angle, angle / 2, age: age),
            mature,
          );
          var soft = 0, lost = 0, delta = 0;
          for (var i = 3; i < current.lengthInBytes; i += 4) {
            final a = current.getUint8(i),
                w = woodPixels.getUint8(i),
                l = leaves.getUint8(i);
            if (w <= 8 && l >= 248 && a > 32 && a < 224) soft++;
            if (w >= 248 && l >= 248 && a < 240) lost++;
            if (previous != null) delta += (a - previous.getUint8(i)).abs();
          }
          edgeRows.add([angle.toInt(), tick, soft, lost, delta]);
          previous = current;
        }
      }
      File(
        '${out.path}/leaf-edge.json',
      ).writeAsStringSync(jsonEncode(edgeRows));
      for (final row in edgeRows) {
        expect(row[3], 0, reason: row.toString());
      }
      final stages = PictureRecorder();
      final stage = Canvas(stages)
        ..drawColor(const Color(0xfff5ead0), BlendMode.src);
      final changes = <List<int>>[];
      for (final tick in [
        213,
        216,
        222,
        228,
        234,
        240,
        246,
        252,
        258,
        264,
        270,
        273,
      ]) {
        final age = tick / 300;
        ByteData? original;
        for (final layer in [f, skeleton]) {
          final rec = PictureRecorder();
          tree.draw(
            Canvas(rec),
            age,
            seed,
            middle,
            branch,
            mature,
            matureCrown: layer.pose(0, 0, 0, age: age),
          );
          final picture = rec.endRecording();
          final frame = await picture.toImage(1088, 1446);
          picture.dispose();
          final data = (await frame.toByteData())!;
          final k = changes.length;
          stage.drawImageRect(
            frame,
            const Rect.fromLTWH(0, 0, 1088, 960),
            Rect.fromLTWH(
              k % 4 * 272.0,
              (k ~/ 4 * 2 + (original == null ? 0 : 1)) * 240.0,
              272,
              240,
            ),
            Paint()..filterQuality = FilterQuality.high,
          );
          frame.dispose();
          if (original == null) {
            original = data;
            continue;
          }
          var diff = 0, roots = 0;
          for (var i = 0; i < data.lengthInBytes; i += 4) {
            if (data.getUint32(i) != original.getUint32(i)) {
              diff++;
              if (i >= 1088 * 1000 * 4) roots++;
            }
          }
          changes.add([tick, diff, roots]);
        }
      }
      final pic = stages.endRecording();
      final sheet42 = await pic.toImage(1088, 1440);
      pic.dispose();
      final data42 = await sheet42.toByteData(format: ImageByteFormat.png);
      sheet42.dispose();
      File(
        '${out.path}/wood.png',
      ).writeAsBytesSync(data42!.buffer.asUint8List());
      File('${out.path}/wood.json').writeAsStringSync(jsonEncode(changes));
      expect(changes.first[1], greaterThan(0));
      expect(changes.last[1], 0);
      for (final row in changes) {
        expect(row.last, 0, reason: row.toString());
      }
      if (const bool.fromEnvironment('WOOD_FILM')) {
        final film = Directory('${out.path}/wood-film')
          ..createSync(recursive: true);
        for (var tick = 210; tick <= 300; tick++) {
          final age = tick / 300;
          final rec = PictureRecorder();
          final canvas = Canvas(rec)
            ..drawColor(const Color(0xfff5ead0), BlendMode.src)
            ..scale(.5);
          tree.draw(
            canvas,
            age,
            seed,
            middle,
            branch,
            mature,
            matureCrown: skeleton.pose(0, 0, 0, age: age),
          );
          final picture = rec.endRecording();
          final frame = await picture.toImage(544, 724);
          picture.dispose();
          final bytes = await frame.toByteData(format: ImageByteFormat.png);
          frame.dispose();
          File(
            '${film.path}/$tick.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        }
      }
      final tipsStats = <List<int>>[];
      for (final tips in [false, true]) {
        stats.clear();
        for (final tick in [216, 222, 228, 234, 240, 252, 270, 273]) {
          final age = tick / 300;
          ByteData? baseline;
          var changed = 0, holes = 0, isolated = 0;
          for (final wind in <double?>[null, 0, -8, 8]) {
            final active = wind != null;
            final rec = PictureRecorder();
            tree.draw(
              Canvas(rec),
              age,
              seed,
              middle,
              branch,
              mature,
              matureCrown: active
                  ? f.pose(wind, -wind, wind / 2, age: age, growTips: tips)
                  : null,
            );
            final pic = rec.endRecording();
            final frame = await pic.toImage(1088, 960);
            pic.dispose();
            final data = (await frame.toByteData())!;
            if (!active) {
              baseline = data;
            } else {
              final lost = <int>{};
              for (var i = 0; i < data.lengthInBytes; i += 4) {
                if (baseline!.getUint32(i) != data.getUint32(i) && wind == 0) {
                  changed++;
                }
                if (baseline.getUint8(i + 3) >= 248 &&
                    data.getUint8(i + 3) < 128) {
                  holes++;
                  lost.add(i ~/ 4);
                }
              }
              // 每块显露区须连到原有透空处，孤立的新孔单独计数。
              while (lost.isNotEmpty) {
                final queue = [lost.first];
                lost.remove(queue.first);
                final visited = <int>{queue.first};
                var open = false;
                for (var n = 0; n < queue.length; n++) {
                  final p = queue[n];
                  for (final q in [p - 1, p + 1, p - 1088, p + 1088]) {
                    if (q < 0 ||
                        q >= 1088 * 960 ||
                        (q % 1088 - p % 1088).abs() > 1)
                      continue;
                    if (data.getUint8(q * 4 + 3) < 128 &&
                        baseline!.getUint8(q * 4 + 3) >= 128 &&
                        visited.add(q)) {
                      lost.remove(q);
                      queue.add(q);
                    }
                    if (baseline!.getUint8(q * 4 + 3) < 128 &&
                        data.getUint8(q * 4 + 3) < 128)
                      open = true;
                  }
                }
                if (!open)
                  isolated += queue
                      .where((q) => baseline!.getUint8(q * 4 + 3) >= 248)
                      .length;
              }
            }
            if (!tips || (wind != null && wind != 0)) {
              frame.dispose();
              continue;
            }
            view.drawImageRect(
              frame,
              const Rect.fromLTWH(0, 0, 1088, 960),
              Rect.fromLTWH(
                stats.length % 4 * 272.0,
                (stats.length ~/ 4 * 2 + (active ? 1 : 0)) * 240.0,
                272,
                240,
              ),
              Paint()..filterQuality = FilterQuality.high,
            );
            frame.dispose();
          }
          stats.add([tick, changed, holes]);
          if (tips) tipsStats.add([tick, changed, holes, isolated]);
        }
        if (!tips) {
          for (final row in stats) {
            expect(row.last, 0, reason: row.toString());
          }
        }
      }
      final proof = board.endRecording();
      final sheet = await proof.toImage(1088, 960);
      proof.dispose();
      final bytes = await sheet.toByteData(format: ImageByteFormat.png);
      sheet.dispose();
      File(
        '${out.path}/fold.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      File('${out.path}/fold.json').writeAsStringSync(jsonEncode(tipsStats));
      expect(stats.last[1], 0);
      expect(stats.first[1], greaterThan(0));
      expect(tipsStats.any((row) => row[2] > 0), isTrue);
      for (final row in tipsStats) {
        expect(row.last, 0, reason: row.toString());
      }
      for (final age in [.42, .55, .70, .78, .85, .9, .95, 1.0]) {
        Future<List<int>> capture(double? angle) async {
          final rec = PictureRecorder();
          final watch = Stopwatch()..start();
          tree.draw(
            Canvas(rec),
            age,
            seed,
            middle,
            branch,
            mature,
            middleCrown: angle == null
                ? null
                : m.pose(angle, -angle, angle / 2),
            matureCrown: angle == null
                ? null
                : f.pose(angle, -angle, angle / 2),
          );
          final pic = rec.endRecording();
          final record = watch.elapsedMicroseconds;
          final image = await pic.toImage(1088, 1446);
          final raster = watch.elapsedMicroseconds - record;
          pic.dispose();
          final bytes = (await image.toByteData())!;
          if (angle == 8 || angle == -8) {
            final png = await image.toByteData(format: ImageByteFormat.png);
            await File(
              '${out.path}/live-$age-$angle.png',
            ).writeAsBytes(png!.buffer.asUint8List());
          }
          image.dispose();
          timings.add({
            'age': age,
            'angle': angle ?? 0,
            'recordUs': record,
            'imageUs': raster,
          });
          return bytes.buffer.asUint8List();
        }

        final ref = await capture(null),
            rest = await capture(0),
            near = await capture(.00001);
        for (final angle in [-8.0, 8.0]) {
          final moved = await capture(angle);
          var diff = 0,
              changed = 0,
              holes = 0,
              peak = 0,
              nearPeak = 0,
              nearDiff = 0;
          for (var i = 0; i < ref.length; i++) {
            final delta = (rest[i] - ref[i]).abs();
            if (delta > peak) peak = delta;
            final step = (near[i] - rest[i]).abs();
            if (step > nearPeak) nearPeak = step;
            if (step > 1) nearDiff++;
            if (delta > 0) diff++;
            if (moved[i] != rest[i]) changed++;
            if (i % 4 == 3 && rest[i] >= 248 && moved[i] < 128) holes++;
          }
          results.add({
            'age': age,
            'angle': angle,
            'nearPeak': nearPeak,
            'nearDiff': nearDiff,
            'diff': diff,
            'peak': peak,
            'changed': changed,
            'holes': holes,
          });
        }
      }
      await File('${out.path}/timing.json').writeAsString(jsonEncode(timings));
      await File('${out.path}/live.json').writeAsString(jsonEncode(results));
      for (final row in results) {
        expect(row['peak'], 0, reason: row.toString());
        expect(row['nearPeak'], lessThanOrEqualTo(1), reason: row.toString());
        expect(row['changed'], greaterThan(100), reason: row.toString());
        expect(row['holes'], lessThanOrEqualTo(3), reason: row.toString());
      }
    }
    if (const bool.fromEnvironment('CANOPY_AUDIT')) {
      const qa = 'build/qa/fidelity-execution-baseline';
      final rows = <Map<String, dynamic>>[];
      for (final pose in ['8_-8_4', '-8_8_-8']) {
        Future<Image> sample(String age) => load('$pose.png', root: '$qa/$age');
        final mid = await sample('middle-canopy-joint-audit');
        final midFixed = await sample('middle-canopy-joint-audit-aligned');
        final old = await sample('mature-canopy-joint-audit-original');
        final fixed = await sample('mature-canopy-joint-audit');
        for (final age in [
          .3,
          .36,
          .42,
          .55,
          for (var i = 70; i <= 100; i++) i / 100,
        ]) {
          Future<List<int>> project(Image m, Image end, String tag) async {
            final rec = PictureRecorder();
            tree.draw(Canvas(rec), age, seed, m, branch, end);
            final pic = rec.endRecording();
            final img = await pic.toImage(1088, 1446);
            pic.dispose();
            if (age == .90 || age == .55) {
              final png = await img.toByteData(format: ImageByteFormat.png);
              await File(
                '${out.path}/crown-$pose-$age-$tag.png',
              ).writeAsBytes(png!.buffer.asUint8List());
            }
            final bytes = await img.toByteData();
            img.dispose();
            return bytes!.buffer.asUint8List();
          }

          final base = await project(middle, mature, 'rest');
          final before = await project(mid, old, 'before');
          final after = await project(midFixed, fixed, 'after');
          var loss = 0, remaining = 0, inside = 0, prior = 0, regressed = 0;
          final gaps = <List<int>>[];
          for (var i = 3; i < base.length; i += 4) {
            if (base[i] < 248) continue;
            if (before[i] < 128) loss++;
            if (after[i] < 128) remaining++;
            if (after[i] < 128 && before[i] >= 128) regressed++;
            if (before[i] >= 128 && after[i] >= 128) continue;
            final p = i ~/ 4, x = p % 1088, y = p ~/ 1088;
            if (x < 2 || x >= 1086 || y < 2 || y >= 1444) continue;
            var solid = true;
            for (var dy = -2; dy <= 2; dy++) {
              for (var dx = -2; dx <= 2; dx++) {
                if (base[i + 4 * (dx + dy * 1088)] < 128) solid = false;
              }
            }
            if (solid && before[i] < 128) prior++;
            if (solid && after[i] < 128) {
              inside++;
              gaps.add([x, y, base[i], after[i]]);
            }
          }
          rows.add({
            'pose': pose,
            'age': age,
            'before': loss,
            'after': remaining,
            'interiorBefore': prior,
            'interiorAfter': inside,
            if (gaps.isNotEmpty) 'gaps': gaps,
            'regressed': regressed,
          });
        }
      }
      await File(
        '${out.path}/crown-projection.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(rows));
      expect(rows.any((r) => r['interiorBefore'] > 0), isTrue);
      for (final row in rows) {
        expect(row['regressed'], 0, reason: row.toString());
        expect(row['interiorAfter'], 0, reason: row.toString());
      }
    }
    Future<Image> render(
      double age, {
      bool ref = false,
      double scale = .5,
    }) async {
      final rec = PictureRecorder();
      final canvas = Canvas(rec)..scale(scale);
      if (ref) {
        canvas.drawImage(
          mature,
          Offset.zero,
          Paint()..filterQuality = FilterQuality.high,
        );
      } else {
        tree.draw(canvas, age, seed, middle, branch, mature);
      }
      final pic = rec.endRecording();
      final image = await pic.toImage(
        (1088 * scale).round(),
        (1446 * scale).round(),
      );
      pic.dispose();
      return image;
    }

    // 每个出生点都必须落在中龄母稿实像内。
    final skin = (await middle.toByteData())!;
    for (final row in tree.rows) {
      final pixel = row[3].toInt() * middle.width + row[2].toInt();
      expect(
        skin.getUint8(pixel * 4 + 3),
        greaterThanOrEqualTo(240),
        reason: row.toString(),
      );
    }
    // 区间内高、宽均线性且为正，比例极值在端点。另保留第 220 帧反例。

    const cols = LateGrowth.columns;
    final neck = tree.at(.8).outer;
    final widths = <List<double>>[];
    for (var j = 0; j < neck.uv.length; j += cols) {
      final y = neck.uv[j].dy;
      if (y < 510 || y > 765) continue;
      final source = neck.uv[j + 4].dx - neck.uv[j + 2].dx;
      final actual = neck.positions[j + 4].dx - neck.positions[j + 2].dx;
      widths.add([y, source, actual]);
      // 八成树龄上段木轴应至少保留原宽的三分之二。
      expect(
        actual / source,
        greaterThanOrEqualTo(2 / 3),
        reason: '树干截面 $y 再次挤窄',
      );
    }
    expect(widths, hasLength(5));
    File('${out.path}/neck-widths.json').writeAsStringSync(jsonEncode(widths));
    for (final age in [...tree.ages.skip(1), 220 / 300]) {
      final mesh = tree.at(age).outer;
      for (var j = 0; j < mesh.uv.length - cols; j += cols) {
        if (mesh.uv[j].dy > 817) continue;
        final rise =
            (mesh.positions[j + cols].dy - mesh.positions[j].dy) /
            (mesh.uv[j + cols].dy - mesh.uv[j].dy);
        for (final c in [j, j + 1, j + cols - 3, j + cols - 2]) {
          final width =
              (mesh.positions[c + 1].dx - mesh.positions[c].dx) /
              (mesh.uv[c + 1].dx - mesh.uv[c].dx);
          expect(
            rise / width,
            lessThanOrEqualTo(2.5),
            reason: '树龄 $age 截面 ${mesh.uv[c]}',
          );
        }
      }
    }
    final areas = <Map<String, num>>[];
    for (var k = 1; k < tree.frames.length; k++) {
      final a = tree.frames[k - 1], b = tree.frames[k];
      final row = {
        'to': tree.ages[k],
        'inner': minArea(a.inner, b.inner),
        'wood': minArea(a.wood, b.wood),
        'outer': minArea(a.outer, b.outer),
        'twig': minArea(a.twig, b.twig),
      };
      for (final name in ['inner', 'wood', 'outer', 'twig']) {
        if (k == 1 && name == 'outer') {
          for (var j = 0; j < a.outer.positions.length; j += cols) {
            for (var c = 1; c < cols; c++) {
              expect(a.outer.positions[j + c], a.outer.positions[j]);
              expect(
                b.outer.positions[j + c].dx,
                greaterThan(b.outer.positions[j + c - 1].dx),
              );
              expect(b.outer.positions[j + c].dy, b.outer.positions[j].dy);
            }
            if (j > 0) {
              expect(
                a.outer.positions[j].dy,
                greaterThan(a.outer.positions[j - cols].dy),
              );
              expect(
                b.outer.positions[j].dy,
                greaterThan(b.outer.positions[j - cols].dy),
              );
            }
          }
          continue;
        }
        expect(row[name], greaterThan(0), reason: '$k $name');
      }
      areas.add(row);
    }
    await File('${out.path}/areas.json').writeAsString(jsonEncode(areas));
    for (var k = 70; k <= 100; k++) {
      final f = tree.at(k / 100);
      final root = f.twig.uv.indexOf(const Offset(141, 787));
      expect((f.port - f.twig.positions[root]).distance, lessThan(1e-6));
    }
    expect(tree.at(1).outer.positions, tree.at(1).outer.uv);
    expect((tree.at(1).port - const Offset(542, 911)).distance, lessThan(1e-6));
    final recorder = PictureRecorder();
    final preview = Canvas(recorder)
      ..drawColor(const Color(0xfff5ead0), BlendMode.src);
    final ref = await render(1, ref: true);
    final original = (await ref.toByteData())!;
    final rows = <Map<String, num>>[];
    final samples = [
      .70 - 1e-8,
      for (final birth in [.18, .42, .70]) ...[birth - .001, birth + .001],
      .70 + 1e-8,
      for (var i = 0; i < 70; i++) i / 100,
      for (var i = 210; i < 300; i++) i / 300,
      1 - 1e-8,
      1.0,
    ]..sort();
    var highest = 723;
    var slot = 0;
    var widestLeft = 544, widestRight = 0;
    var rootLeft = 544, rootRight = 0;
    for (final age in samples) {
      final image = await render(age);
      if ([.70, .75, .80, .85, .90, .95, 1.0].contains(age) && slot < 7) {
        preview.drawImage(image, Offset(544.0 * slot++, 0), Paint());
      }
      final bytes = (await image.toByteData())!;
      if (age >= .42) {
        var offset = 3;
        while (offset < bytes.lengthInBytes && bytes.getUint8(offset) < 128) {
          offset += 4;
        }
        final top = offset ~/ (image.width * 4);
        if (top < highest) highest = top;
        expect(top, lessThanOrEqualTo(highest + 1), reason: '树龄 $age 冠顶回落');
      }
      var union = 0, common = 0, extra = 0;
      var left = image.width, right = 0, bottom = 0;
      var toeLeft = image.width, toeRight = 0;
      for (var j = 3; j < bytes.lengthInBytes; j += 4) {
        final a = bytes.getUint8(j) >= 128, b = original.getUint8(j) >= 128;
        if (a && age >= .70) {
          final pixel = j ~/ 4;
          bottom = pixel ~/ image.width;
          if (bottom < 450) {
            final x = pixel % image.width;
            if (x < left) left = x;
            if (x > right) right = x;
          } else if (bottom > 610) {
            final x = pixel % image.width;
            if (x < toeLeft) toeLeft = x;
            if (x > toeRight) toeRight = x;
          }
        }
        if (a || b) union++;
        if (a && b) common++;
        if (a && !b) extra++;
      }
      if (age >= .70) {
        if (left < widestLeft) widestLeft = left;
        if (right > widestRight) widestRight = right;
        expect(left, lessThanOrEqualTo(widestLeft + 1), reason: '树龄 $age 左冠回缩');
        expect(
          right,
          greaterThanOrEqualTo(widestRight - 1),
          reason: '树龄 $age 右冠回缩',
        );
        if (age == .82) {
          expect(
            toeRight - toeLeft,
            greaterThan(200),
            reason: '树干增粗后根趾仍未伸出中龄根盘',
          );
        }
        if (toeLeft < rootLeft) rootLeft = toeLeft;
        if (toeRight > rootRight) rootRight = toeRight;
        expect(
          toeLeft,
          lessThanOrEqualTo(rootLeft + 1),
          reason: '树龄 $age 左根回缩',
        );
        expect(
          toeRight,
          greaterThanOrEqualTo(rootRight - 1),
          reason: '树龄 $age 右根回缩',
        );
        expect(bottom, inInclusiveRange(661, 662), reason: '树龄 $age 根盘偏离地线');
      }
      rows.add({'age': age, 'iou': common / union, 'extra': extra});
      image.dispose();
    }
    preview.drawImage(ref, const Offset(544.0 * 7, 0), Paint());
    ref.dispose();
    final pic = recorder.endRecording();
    final strip = await pic.toImage(544 * 8, 723);
    pic.dispose();
    final png = await strip.toByteData(format: ImageByteFormat.png);
    strip.dispose();
    await File('${out.path}/strip.png').writeAsBytes(png!.buffer.asUint8List());
    await File('${out.path}/rows.json').writeAsString(jsonEncode(rows));
    final seams = <Map<String, num>>[];
    for (final age in [.18, .42, .70, 1.0]) {
      final a = await render(age - 1e-8),
          b = await render(age == 1 ? 1 : age + 1e-8);
      final first = (await a.toByteData())!, second = (await b.toByteData())!;
      a.dispose();
      b.dispose();
      var peak = 0, masks = 0;
      for (var i = 0; i < first.lengthInBytes; i++) {
        final delta = (first.getUint8(i) - second.getUint8(i)).abs();
        if (delta > peak) peak = delta;
        if (i % 4 == 3 &&
            (first.getUint8(i) >= 128) != (second.getUint8(i) >= 128)) {
          masks++;
        }
      }
      seams.add({"age": age, "peak": peak, "mask": masks});
      await File("${out.path}/seams.json").writeAsString(jsonEncode(seams));
      expect(masks, lessThan(10), reason: '$age 轮廓差');
      expect(peak, lessThanOrEqualTo(3), reason: '$age 通道差');
    }
    if (const bool.fromEnvironment('CROWN_OPENING')) {
      final board = PictureRecorder();
      final canvas = Canvas(board);
      for (var i = 0; i < 10; i++) {
        final frame = await render((210 + i * 3) / 300);
        canvas.drawImageRect(
          frame,
          const Rect.fromLTWH(0, 0, 544, 464),
          Rect.fromLTWH(i % 5 * 272.0, i ~/ 5 * 232.0, 272, 232),
          Paint()..filterQuality = FilterQuality.high,
        );
        frame.dispose();
      }
      final picture = board.endRecording();
      final result = await picture.toImage(1360, 464);
      picture.dispose();
      final bytes = await result.toByteData(format: ImageByteFormat.png);
      result.dispose();
      File(
        '${out.path}/opening.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
    }
    if (const bool.fromEnvironment('EXPORT_FRAMES')) {
      for (var i = 0; i <= 300; i++) {
        final image = await render(i / 300);
        final bytes = await image.toByteData(format: ImageByteFormat.png);
        image.dispose();
        await File(
          '${out.path}/${i.toString().padLeft(3, '0')}.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
      }
    }
    for (final width in [360, 430, 900, 1088]) {
      final a = await render(1, scale: width / 1088),
          b = await render(1, scale: width / 1088, ref: true);
      final actual = (await a.toByteData())!,
          expected = (await b.toByteData())!;
      a.dispose();
      b.dispose();
      for (var i = 0; i < actual.lengthInBytes; i += 4) {
        if (actual.getUint32(i) != expected.getUint32(i)) {
          fail('成熟原位宽 $width 字节 $i 不一致');
        }
      }
    }
    expect(rows.last['iou'], equals(1));
  }, timeout: const Timeout(Duration(minutes: 2)));
}

// 将交接帧的路径按三角重心带回实际采样帧，避免把屏幕位置当作固定木纹。
Offset _carryPoint(GrowthMesh rest, GrowthMesh current, Offset point) {
  double cross(Offset a, Offset b) => a.dx * b.dy - a.dy * b.dx;
  for (var i = 0; i < rest.indices.length; i += 3) {
    final a = rest.indices[i], b = rest.indices[i + 1], c = rest.indices[i + 2];
    final origin = rest.positions[a];
    final u = rest.positions[b] - origin, v = rest.positions[c] - origin;
    final det = cross(u, v);
    if (det == 0) continue;
    final s = cross(point - origin, v) / det,
        t = cross(u, point - origin) / det;
    if (s >= 0 && t >= 0 && s + t <= 1) {
      return current.positions[a] * (1 - s - t) +
          current.positions[b] * s +
          current.positions[c] * t;
    }
  }
  throw StateError('交接点超出网格 $point');
}

// 从两端沿各自实体寻找最短四邻域路径，仅允许在共同不透明处由旧层进入新层。
List<List<int>> _jointRoute(
  ByteData old,
  ByteData next,
  Offset root,
  Offset tip,
) {
  const w = 1088, n = w * 1000;
  int at(Offset p) => p.dy.floor() * w + p.dx.floor();
  final start = at(root), end = at(tip) + n;
  final parent = Int32List(n * 2), queue = Int32List(n * 2);
  parent[start] = -1;
  queue[0] = start;
  var count = 1;
  bool solid(int p) {
    final data = p < n ? old : next;
    final i = (p % n) * 4 + 3;
    // 沿实体内侧行走，为跨帧采样留一像素余量。
    if (p % w == 0 || p % w == w - 1 || p % n < w || p % n >= n - w)
      return false;
    for (final d in const [0, -4, 4, -4 * w, 4 * w]) {
      if (data.getUint8(i + d) < 200) return false;
    }
    return true;
  }

  if (!solid(start) || !solid(end)) return [];
  for (var i = 0; i < count && parent[end] == 0; i++) {
    final p = queue[i], x = p % w, y = (p % n) ~/ w;
    void visit(int q) {
      if (parent[q] != 0 || !solid(q)) return;
      parent[q] = p + 1;
      queue[count++] = q;
    }

    if (p < n) visit(p + n);
    if (x > 0) visit(p - 1);
    if (x < w - 1) visit(p + 1);
    if (y > 0) visit(p - w);
    if (y < 999) visit(p + w);
  }
  if (parent[end] == 0) return [];
  final path = <List<int>>[];
  for (var p = end; p >= 0; p = parent[p] - 1) {
    path.add([p % w, (p % n) ~/ w, p ~/ n]);
  }
  return path.reversed.toList();
}
