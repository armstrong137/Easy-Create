import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:novel_app/presentation/outline/tree_scene/organic_bark.dart';

// 同源软件诊断入口；不读取小说数据库，不替换正式页面。
void main() => runApp(const MaterialApp(home: FidelityPreview()));

enum FidelityMode { image, canvas, mesh, currentFilter }

const fidelitySources = {
  'reference': 'assets/source/magic_tree/references/树形正视图.png',
  'transparent':
      'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png',
  'seedling': 'assets/source/magic_tree/fidelity_v1/raw/seedling-source-v2.png',
};

class FidelityPainter extends CustomPainter {
  FidelityPainter(
    this.image, {
    required this.mode,
    this.background = Colors.transparent,
    this.uvOffset = Offset.zero,
    this.filter = FilterQuality.medium,
  });

  final ui.Image image;
  final FidelityMode mode;
  final Color background;
  final Offset uvOffset;
  final FilterQuality filter;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final paint = Paint()..filterQuality = filter;
    final source = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    if (mode == FidelityMode.canvas || mode == FidelityMode.image) {
      canvas.drawImageRect(image, source, Offset.zero & size, paint);
      return;
    }
    final vertices = ui.Vertices(
      ui.VertexMode.triangles,
      [
        Offset.zero,
        Offset(size.width, 0),
        Offset(size.width, size.height),
        Offset(0, size.height),
      ],
      textureCoordinates: [
        uvOffset,
        source.topRight + uvOffset,
        source.bottomRight + uvOffset,
        source.bottomLeft + uvOffset,
      ],
      indices: [0, 1, 2, 0, 2, 3],
    );
    final shader = ui.ImageShader(
      image,
      TileMode.clamp,
      TileMode.clamp,
      Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
      filterQuality: filter,
    );
    paint.shader = shader;
    // 第四模式只隔离当前生产调色；不把旧整树几何冒充同源输入。
    if (mode == FidelityMode.currentFilter) {
      paint.colorFilter = organicBarkTintForAge(1);
    }
    canvas.drawVertices(vertices, BlendMode.srcOver, paint);
    vertices.dispose();
    shader.dispose();
  }

  @override
  bool shouldRepaint(FidelityPainter oldDelegate) =>
      image != oldDelegate.image ||
      mode != oldDelegate.mode ||
      background != oldDelegate.background ||
      uvOffset != oldDelegate.uvOffset ||
      filter != oldDelegate.filter;
}

class FidelityPreview extends StatefulWidget {
  const FidelityPreview({super.key});

  @override
  State<FidelityPreview> createState() => _FidelityPreviewState();
}

class _FidelityPreviewState extends State<FidelityPreview> {
  static const buildId = String.fromEnvironment(
    'TREE_FIDELITY_BUILD',
    defaultValue: '未标记构建',
  );
  static const captureControls = bool.fromEnvironment(
    'TREE_FIDELITY_CAPTURE_CONTROLS',
  );
  late final Map<String, String> _query;
  late FidelityMode _mode;
  late String _source;
  late String _backgroundName;
  late FilterQuality _filter;
  late String _view;
  late bool _cleanCapture;
  late final Offset _uvOffset;
  ui.Image? _image;
  int? _byteLength;
  Object? _error;
  int _loadGeneration = 0;

  Color get _background => switch (_backgroundName) {
    'black' => Colors.black,
    'white' => Colors.white,
    _ => const Color(0xFFFAF5EB),
  };

  @override
  void initState() {
    super.initState();
    _query = {
      'source': const String.fromEnvironment('TREE_FIDELITY_SOURCE'),
      'mode': const String.fromEnvironment('TREE_FIDELITY_MODE'),
      'background': const String.fromEnvironment('TREE_FIDELITY_BACKGROUND'),
      'filter': const String.fromEnvironment('TREE_FIDELITY_FILTER'),
      'view': const String.fromEnvironment(
        'TREE_FIDELITY_VIEW',
        defaultValue: 'overview',
      ),
      'capture': const String.fromEnvironment('TREE_FIDELITY_CAPTURE'),
      ...Uri.base.queryParameters,
    };
    _mode = FidelityMode.values.firstWhere(
      (m) => m.name == _query['mode'],
      orElse: () => FidelityMode.canvas,
    );
    _source = fidelitySources.containsKey(_query['source'])
        ? _query['source']!
        : 'reference';
    _backgroundName = _query['background'] ?? 'parchment';
    _filter = _query['filter'] == 'high'
        ? FilterQuality.high
        : FilterQuality.medium;
    _view = _query['view'] ?? 'overview';
    _cleanCapture = _query['capture'] == '1';
    _uvOffset = Offset(double.tryParse(_query['uvOffset'] ?? '') ?? 0, 0);
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    try {
      final bytes = await rootBundle.load(fidelitySources[_source]!);
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      ui.Image image;
      try {
        image = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (!mounted || generation != _loadGeneration) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _byteLength = bytes.lengthInBytes;
      });
    } catch (error) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _error = error);
      }
    }
  }

  void _selectSource(String source) {
    if (source == _source) return;
    final previous = _image;
    setState(() {
      _source = source;
      _image = null;
      _byteLength = null;
      _error = null;
    });
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    _load();
  }

  Widget _choice(
    String label,
    Map<String, String> options,
    ValueChanged<String> onSelected,
  ) => PopupMenuButton<String>(
    tooltip: label,
    onSelected: onSelected,
    itemBuilder: (_) => [
      for (final entry in options.entries)
        PopupMenuItem(value: entry.key, child: Text(entry.value)),
    ],
    child: Padding(padding: const EdgeInsets.all(8), child: Text(label)),
  );

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final screen = Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            if (!_cleanCapture)
              Padding(
                padding: const EdgeInsets.all(8),
                child: ColoredBox(
                  color: captureControls
                      ? const Color(0xFFFAF5EB)
                      : Colors.transparent,
                  child: Column(
                    children: [
                      Text(
                        '二维保真探针 · $buildId',
                        key: const ValueKey('fidelity-build'),
                      ),
                      Text(
                        '$_source · ${image == null ? "加载中" : "${image.width}×${image.height}"} · $_byteLength字节 · DPR $dpr · ${_filter.name} · $_view',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final mode in FidelityMode.values)
                            TextButton(
                              onPressed: () => setState(() => _mode = mode),
                              child: Text(mode.name),
                            ),
                        ],
                      ),
                      if (captureControls)
                        Wrap(
                          children: [
                            _choice('源图', const {
                              'reference': '批准参考',
                              'transparent': '透明母稿',
                              'seedling': '幼苗源图',
                            }, _selectSource),
                            _choice(
                              '底色',
                              const {
                                'black': '黑底',
                                'white': '白底',
                                'parchment': '羊皮纸底',
                              },
                              (value) =>
                                  setState(() => _backgroundName = value),
                            ),
                            _choice('倍率', const {
                              'one': '原始像素',
                              'overview': '全景',
                              'near': '阅读近景',
                            }, (value) => setState(() => _view = value)),
                            _choice(
                              '采样',
                              const {'medium': 'medium', 'high': 'high'},
                              (value) => setState(() {
                                _filter = FilterQuality.values.byName(value);
                              }),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _cleanCapture = true),
                              child: const Text('隐藏控件'),
                            ),
                          ],
                        ),
                      Text(
                        _mode == FidelityMode.currentFilter
                            ? '当前生产树皮滤镜对照（非整树几何）'
                            : '同源 ${_mode.name} · UV偏移 ${_uvOffset.dx}像素',
                      ),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: _error != null
                  ? Center(child: Text('素材加载失败：$_error'))
                  : image == null
                  ? const Center(child: CircularProgressIndicator())
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final fit = math.min(
                          constraints.maxWidth / image.width,
                          constraints.maxHeight / image.height,
                        );
                        final scale = _view == 'one'
                            ? 1 / dpr
                            : fit * (_view == 'near' ? 2 : 1);
                        final size = Size(
                          image.width * scale,
                          image.height * scale,
                        );
                        return RepaintBoundary(
                          key: const ValueKey('fidelity-surface'),
                          child: ClipRect(
                            child: ColoredBox(
                              color: _background,
                              child: OverflowBox(
                                minWidth: 0,
                                minHeight: 0,
                                maxWidth: double.infinity,
                                maxHeight: double.infinity,
                                child: SizedBox.fromSize(
                                  size: size,
                                  child: _mode == FidelityMode.image
                                      ? RawImage(
                                          image: image,
                                          width: size.width,
                                          height: size.height,
                                          fit: BoxFit.fill,
                                          filterQuality: _filter,
                                        )
                                      : CustomPaint(
                                          painter: FidelityPainter(
                                            image,
                                            mode: _mode,
                                            background: _background,
                                            filter: _filter,
                                            uvOffset: _uvOffset,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
    return captureControls
        ? GestureDetector(
            behavior: HitTestBehavior.translucent,
            onLongPress: () => setState(() => _cleanCapture = !_cleanCapture),
            child: screen,
          )
        : screen;
  }
}
