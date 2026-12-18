import 'dart:math' as math;
import 'dart:ui';

/// 纹理由场景持有。每龄复用一个着色器，成熟层可附加无叶木枝。
class LiveCrown {
  LiveCrown(
    FragmentProgram program,
    Image source,
    Image atlas,
    Map<String, dynamic> meta, {
    Image? bare,
  }) : _shader = program.fragmentShader(),
       _hasWood = bare != null {
    final tile = meta['tile'] as int;
    final slots = meta['slots'] as List;
    for (final slot in slots) {
      final origin = slot['origin'];
      _tiles.add(
        Rect.fromLTWH(
          origin[0].toDouble(),
          origin[1].toDouble(),
          tile.toDouble(),
          tile.toDouble(),
        ),
      );
    }
    final params = <num>[
      source.width,
      source.height,
      tile,
      for (final slot in slots) ...[...slot['origin'], ...slot['pivot']],
      for (final slot in slots) ...(slot['radii'] as List).cast<num>(),
    ];
    for (var i = 0; i < params.length; i++) {
      _shader.setFloat(i, params[i].toDouble());
    }
    _shader.setImageSampler(0, source, filterQuality: FilterQuality.high);
    _shader.setImageSampler(1, atlas, filterQuality: FilterQuality.low);
    _shader.setImageSampler(
      2,
      bare ?? source,
      filterQuality: FilterQuality.high,
    );
    _shader.setFloat(29, (bare ?? source).height.toDouble());
  }

  final FragmentShader _shader;
  final bool _hasWood;
  bool _opening = false;
  final _tiles = <Rect>[];
  LiveCrown? pose(
    double left,
    double rear,
    double right, {
    double age = 1,
    bool growTips = true,
  }) {
    // 三处叶簇各自沿枝颈展开，原位和已完成阶段不改变采样。
    double fold(double start, double end) {
      final t = ((age - start) / (end - start)).clamp(0.0, 1.0);
      return age <= .7 ? 0 : .72 * (1 - t * t * (3 - 2 * t));
    }

    final l = fold(.72, .84), b = fold(.70, .79), r = fold(.75, .91);
    // 原位直接复用原来的图像采样，避免归一化 UV 反算的舍入差。
    if (left == 0 && rear == 0 && right == 0 && l + b + r == 0) return null;
    _opening = _hasWood && age > .7 && age < .91;
    _shader
      ..setFloat(21, left * math.pi / 180)
      ..setFloat(22, rear * math.pi / 180)
      ..setFloat(23, right * math.pi / 180)
      ..setFloat(24, l)
      ..setFloat(25, b)
      ..setFloat(26, r)
      ..setFloat(27, growTips ? 1 : 0)
      ..setFloat(28, _opening ? age : 1);
    return this;
  }

  // 在每个三角形的仿射映射内，交集外接矩形的四角足以给出保守投影范围。
  List<Rect> project(List<Offset> uv, List<Offset> xy, List<int> indices) {
    if (_opening) return projectUpper(uv, xy, indices);
    final bounds = List<Rect?>.filled(_tiles.length, null);
    for (var i = 0; i < indices.length; i += 3) {
      final a = indices[i], b = indices[i + 1], c = indices[i + 2];
      final box = Rect.fromPoints(
        uv[a],
        uv[b],
      ).expandToInclude(Rect.fromPoints(uv[c], uv[c]));
      final u = uv[b] - uv[a], v = uv[c] - uv[a];
      final det = u.dx * v.dy - u.dy * v.dx;
      if (det == 0) continue;
      Offset point(Offset p) {
        final d = p - uv[a];
        return xy[a] +
            (xy[b] - xy[a]) * ((d.dx * v.dy - d.dy * v.dx) / det) +
            (xy[c] - xy[a]) * ((u.dx * d.dy - u.dy * d.dx) / det);
      }

      for (var k = 0; k < _tiles.length; k++) {
        final r = box.intersect(_tiles[k]);
        if (r.isEmpty) continue;
        final area = Rect.fromPoints(point(r.topLeft), point(r.bottomRight))
            .expandToInclude(
              Rect.fromPoints(point(r.topRight), point(r.bottomLeft)),
            );
        bounds[k] = bounds[k]?.expandToInclude(area) ?? area;
      }
    }
    return bounds.whereType<Rect>().toList();
  }

  List<Rect> projectUpper(List<Offset> uv, List<Offset> xy, List<int> indices) {
    var bottom = 0.0;
    for (var i = 0; i < uv.length; i++) {
      if (uv[i].dy <= 911) bottom = math.max(bottom, xy[i].dy);
    }
    return [Rect.fromLTRB(0, 0, 1088, bottom)];
  }

  // 已绘区域从余下的画布扣除，避免重叠矩形把透明叶缘重复绘制。
  void draw(
    Canvas canvas,
    void Function(FragmentShader?) paint, {
    List<Rect>? areas,
  }) {
    canvas.save();
    for (final box in areas ?? _tiles) {
      final region = box.inflate(1);
      canvas.save();
      canvas.clipRect(region, doAntiAlias: false);
      paint(_shader);
      canvas.restore();
      canvas.clipRect(region, clipOp: ClipOp.difference, doAntiAlias: false);
    }
    paint(null);
    canvas.restore();
  }

  void dispose() => _shader.dispose();
}
