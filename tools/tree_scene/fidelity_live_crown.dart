import 'dart:math' as math;
import 'dart:ui';

/// 两张纹理由场景持有。每龄复用一个着色器，每帧只更新三个角度。
class LiveCrown {
  LiveCrown(
    FragmentProgram program,
    Image source,
    Image atlas,
    Map<String, dynamic> meta,
  ) : _shader = program.fragmentShader() {
    final tile = meta['tile'] as int;
    final slots = meta['slots'] as List;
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
  }

  final FragmentShader _shader;
  FragmentShader? pose(double left, double rear, double right) {
    // 原位直接复用原来的图像采样，避免归一化 UV 反算的舍入差。
    if (left == 0 && rear == 0 && right == 0) return null;
    return _shader
      ..setFloat(21, left * math.pi / 180)
      ..setFloat(22, rear * math.pi / 180)
      ..setFloat(23, right * math.pi / 180);
  }

  void dispose() => _shader.dispose();
}
