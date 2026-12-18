import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'fidelity_growth.dart';
import 'fidelity_late.dart';
import 'fidelity_live_crown.dart';
import 'fidelity_sapling.dart';

void main() => runApp(
  const MaterialApp(debugShowCheckedModeBanner: false, home: LiveTreePreview()),
);

class LiveTreePreview extends StatefulWidget {
  const LiveTreePreview({super.key});
  @override
  State<LiveTreePreview> createState() => _PreviewState();
}

class _PreviewState extends State<LiveTreePreview>
    with TickerProviderStateMixin {
  late final age = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );
  late final wind = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );
  final images = <String, ui.Image>{};
  final crowns = <LiveCrown>[];
  LateGrowth? growth;
  Object? failure;
  bool moving = true;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Future<dynamic> data(String name) async =>
        jsonDecode(await rootBundle.loadString('tree/$name.json'));
    try {
      final ages = (await data('current_age_ports'))['ages'] as List;
      List<Offset> points(int k) => [
        for (final p in ages[k]['points'])
          Offset(p[0].toDouble(), p[1].toDouble()),
      ];
      final bridge = SeedlingBridge(points(0), [
        for (final p in points(1)) p.translate(0, -11),
      ]);
      final scene = LateGrowth(
        SaplingGrowth(bridge, await data('sapling_sections')),
        await data('late_sections'),
      );
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/fidelity_canopy.frag',
      );
      for (final name in [
        'seed',
        'middle',
        'mature',
        'bare',
        'branch',
        'midAtlas',
        'endAtlas',
      ]) {
        final bytes = await rootBundle.load('tree/$name.png');
        final codec = await ui.instantiateImageCodec(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
        try {
          final image = (await codec.getNextFrame()).image;
          if (!mounted) {
            image.dispose();
            return;
          }
          images[name] = image;
        } finally {
          codec.dispose();
        }
      }
      for (final (name, atlas) in [
        ('middle', 'midAtlas'),
        ('mature', 'endAtlas'),
      ]) {
        final meta = await data(atlas);
        if (!mounted) return;
        crowns.add(
          LiveCrown(
            program,
            images[name]!,
            images[atlas]!,
            meta,
            bare: name == 'mature' ? images['bare'] : null,
          ),
        );
      }
      setState(() => growth = scene);
      age.forward();
      wind.repeat();
    } catch (e) {
      if (mounted) setState(() => failure = e);
    }
  }

  @override
  void dispose() {
    age.dispose();
    wind.dispose();
    for (final crown in crowns) {
      crown.dispose();
    }
    for (final image in images.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = growth;
    return Scaffold(
      backgroundColor: const Color(0xfff5ead0),
      body: SafeArea(
        child: scene == null
            ? Center(
                child: failure == null
                    ? const CircularProgressIndicator()
                    : Text('加载失败 $failure'),
              )
            : Column(
                children: [
                  Expanded(
                    child: SizedBox.expand(
                      child: CustomPaint(
                        painter: _PaintTree(
                          scene,
                          images,
                          crowns,
                          age,
                          wind,
                          moving,
                        ),
                      ),
                    ),
                  ),
                  AnimatedBuilder(
                    animation: age,
                    builder: (context, _) => Row(
                      children: [
                        IconButton(
                          tooltip: age.isAnimating ? '暂停' : '播放',
                          onPressed: () {
                            if (age.isAnimating) {
                              age.stop();
                            } else {
                              age.forward(
                                from: age.isCompleted ? 0 : age.value,
                              );
                            }
                            setState(() {});
                          },
                          icon: Icon(
                            age.isAnimating
                                ? Icons.pause
                                : age.isCompleted
                                ? Icons.replay
                                : Icons.play_arrow,
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: age.value,
                            onChanged: (v) {
                              age.stop();
                              age.value = v;
                            },
                          ),
                        ),
                        Text('树龄 ${age.value.toStringAsFixed(2)}'),
                        TextButton(
                          onPressed: () => setState(() {
                            moving = !moving;
                            if (moving) {
                              wind.repeat();
                            } else {
                              wind.stop();
                            }
                          }),
                          child: Text(moving ? '静止' : '展枝'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PaintTree extends CustomPainter {
  _PaintTree(
    this.tree,
    this.images,
    this.crowns,
    this.age,
    this.wind,
    this.moving,
  ) : super(repaint: Listenable.merge([age, wind]));
  final LateGrowth tree;
  final Map<String, ui.Image> images;
  final List<LiveCrown> crowns;
  final AnimationController age, wind;
  final bool moving;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 1088, size.height / 1446);
    canvas.translate(
      (size.width - 1088 * scale) / 2,
      (size.height - 1446 * scale) / 2,
    );
    canvas.scale(scale);
    final t = 2 * math.pi * wind.value;
    final a = moving ? 4 * math.sin(t) : 0.0;
    final b = moving ? 3 * math.sin(t * 2) : 0.0;
    final c = moving ? 4 * math.sin(t + .6) : 0.0;
    tree.draw(
      canvas,
      age.value,
      images['seed']!,
      images['middle']!,
      images['branch']!,
      images['mature']!,
      middleCrown: crowns[0].pose(a, b, c),
      matureCrown: crowns[1].pose(a, b, c, age: age.value),
    );
  }

  @override
  bool shouldRepaint(_PaintTree oldDelegate) =>
      oldDelegate.moving != moving || oldDelegate.tree != tree;
}
