import 'dart:math' as math;
import 'dart:ui';

// 成熟参考稿的地址试件。曲线只用于测量，不作最终绘图模板。
class FidelityCanopy {
  static const masterSha256 =
      '0c6dc9190b432bb350eed0718a3b4abc167039b13bc825b7aee3226dfd92267b';
  final Rect ellipse;
  final List<Offset> trunkPorts, rootTriangle;
  final Offset rootStart;
  final List<String> domains;
  final Map<String, (Offset, Offset)> strips;
  final List<List<Offset>> firstAxes;

  static Offset _point(List xy) => Offset(xy[0].toDouble(), xy[1].toDouble());
  // 仅地址参与哈希，其他素材变更不影响既有章节定位。
  FidelityCanopy(Map<String, dynamic> address)
    : layoutSha256 = address['sha256'],
      ellipse = Rect.fromLTRB(
        address['ellipse'][0].toDouble(),
        address['ellipse'][1].toDouble(),
        address['ellipse'][2].toDouble(),
        address['ellipse'][3].toDouble(),
      ),
      trunkPorts = [for (final p in address['trunkPorts']) _point(p)],
      rootTriangle = [for (final p in address['rootTriangle']) _point(p)],
      rootStart = _point(address['rootStart']),
      strips = {
        for (final String key in address['domains'])
          key: (
            _point(address['strips'][key][0]),
            _point(address['strips'][key][1]),
          ),
      },
      firstAxes = [
        for (final axis in address['firstAxes'])
          [for (final p in axis) _point(p)],
      ],
      domains = (address['domains'] as List).cast<String>() {
    if (address['masterSha256'] != masterSha256) {
      throw const FormatException('冠层地址与成熟稿不匹配');
    }
  }
  final String layoutSha256;
  final _branches = <(String, int), FidelityCanopyBranch>{};
  int get cachedBranches => _branches.length;

  Offset port(int chapter) =>
      chapter < 10 ? trunkPorts[chapter] : branch(chapter).portAt(1);

  FidelityCanopyBranch branch(int chapter) {
    if (chapter < 10) throw RangeError.value(chapter);
    return _branches[(layoutSha256, chapter)] ??= _build(chapter);
  }

  FidelityCanopyBranch _build(int chapter) {
    if (chapter == 10) {
      // 直段的八成处恰为实心木体三角的重心。
      final anchor = (rootTriangle[0] + rootTriangle[1] + rootTriangle[2]) / 3;
      final tip = rootStart + (anchor - rootStart) / .8;
      return FidelityCanopyBranch(
        null,
        'trunk',
        ellipse,
        8,
        Path()
          ..moveTo(rootStart.dx, rootStart.dy)
          ..lineTo(tip.dx, tip.dy),
      );
    }
    final parent = 10 + (chapter - 11) ~/ 4;
    final mother = branch(parent);
    final quadrant = (chapter - 11) % 4;
    final box = mother.cell;
    final cell = Rect.fromLTWH(
      box.left + quadrant % 2 * box.width / 2,
      box.top + quadrant ~/ 2 * box.height / 2,
      box.width / 2,
      box.height / 2,
    );
    final start = mother.portAt(1);
    final radius = math.max(.8, mother.radius * .65);
    if (parent == 10) {
      // 首层按成熟稿实测木轴进入四域，向梢端续长四分之一使轴末挂点落在八成弧长。
      final axis = firstAxes[quadrant];
      final path = Path()..addPolygon([start, ...axis], false);
      final length = path.computeMetrics().single.length;
      final direction = axis.last - axis[axis.length - 2];
      final tip = axis.last + direction * (length / 4 / direction.distance);
      path.lineTo(tip.dx, tip.dy);
      return FidelityCanopyBranch(
        parent,
        domains[quadrant],
        cell,
        radius,
        path,
      );
    }
    final point =
        cell.center +
        Offset(
          math.sin(chapter * 2.73) * cell.width * .08,
          math.sin(chapter * 1.79) * cell.height * .08,
        );
    // 在四分地址空间内扰动后映射到树腹椭圆，避免矩形四角越界。
    final u = (point.dx - ellipse.center.dx) * 2 / ellipse.width;
    final v = (point.dy - ellipse.center.dy) * 2 / ellipse.height;
    final target =
        ellipse.center +
        Offset(
          u * ellipse.width / 2 * math.sqrt(1 - v * v / 2),
          v * ellipse.height / 2 * math.sqrt(1 - u * u / 2),
        );
    final delta = target - start;
    final bend = delta * .5 + Offset(0, -delta.distance * .08);
    // 二次曲线弧长不超过控制折线，按该上界等比收短过长的枝条。
    final budget = (cell.bottomRight - cell.topLeft).distance;
    final scale = math.min(
      1.0,
      budget / (bend.distance + (delta - bend).distance),
    );
    final control = start + bend * scale;
    final end = start + delta * scale;
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);
    return FidelityCanopyBranch(parent, domains[quadrant], cell, radius, path);
  }
}

class FidelityCanopyBranch {
  FidelityCanopyBranch(
    this.parent,
    this.domain,
    this.cell,
    this.radius,
    Path path,
  ) : metric = path.computeMetrics().single;
  final int? parent;
  final String domain;
  final Rect cell;
  final double radius;
  final PathMetric metric;

  Offset portAt(double growth) {
    if (!(growth >= 0 && growth <= 1)) throw RangeError.value(growth);
    return metric.getTangentForOffset(metric.length * growth * .8)!.position;
  }
}
