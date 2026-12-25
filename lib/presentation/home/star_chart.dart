part of 'home_page.dart';

/// 实时星球、替身、星图与手势共享同一中心，标题长度不再影响球的位置。
const _planetOffset = Offset(0, -25);

double _planetDiameter(Size size) =>
    math.min(size.width * 0.62, size.height * 0.40);

/// 背景仅随尺寸重画。刻度和蚀线位于星球背后，避免随 3D 旋转重绘。
class _StarChart extends CustomPainter {
  const _StarChart();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(_planetOffset);
    final radius = _planetDiameter(size) * .5;
    final paint = Paint();
    final bounds = Offset.zero & size;
    paint.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xB0071C20), Color(0x3A0A3738), Color(0xDD041716)],
      stops: [0, .45, 1],
    ).createShader(bounds);
    canvas.drawRect(bounds, paint);
    paint.shader = const RadialGradient(
      colors: [Color(0xAF55BFAA), Color(0x66418F89), Color(0x00266C63)],
      stops: [0, .38, 1],
    ).createShader(Rect.fromCircle(center: center, radius: radius * 2.35));
    canvas.drawRect(bounds, paint);
    paint.shader = null;
    final random = math.Random(77);
    for (var i = 0; i < 185; i++) {
      paint.color = _ivory.withValues(alpha: .14 + .55 * random.nextDouble());
      canvas.drawCircle(
        Offset(
          size.width * random.nextDouble(),
          size.height * random.nextDouble(),
        ),
        .22 + .66 * random.nextDouble(),
        paint,
      );
    }

    canvas.translate(center.dx, center.dy);
    canvas.scale(radius / 100);
    paint
      ..color = const Color(0x60F3D9A2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .55;
    canvas.drawCircle(Offset.zero, 123, paint);
    for (var i = 0; i < 120; i++) {
      final angle = math.pi * i / 60;
      canvas.drawLine(
        Offset.fromDirection(angle, 126),
        Offset.fromDirection(angle, i % 10 == 0 ? 131 : 127),
        paint,
      );
    }
    canvas.save();
    canvas.rotate(-.37);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 330, height: 116),
      paint,
    );
    canvas.restore();

    paint.style = PaintingStyle.fill;
    for (final (angle, distance, r) in const [
      (-.37, 165.0, 6.0),
      (1.98, 123.0, 4.5),
      (-2.16, 123.0, 7.5),
      (2.78, 165.0, 3.0),
    ]) {
      final p = Offset.fromDirection(angle, distance);
      paint.shader = const RadialGradient(
        colors: [Color(0xB5FFE8B2), Color(0x00FFE8B2)],
      ).createShader(Rect.fromCircle(center: p, radius: r * 2));
      canvas.drawCircle(p, r * 2, paint);
      paint
        ..shader = null
        ..color = _gold;
      canvas.drawPath(
        Path()
          ..moveTo(p.dx, p.dy - r)
          ..quadraticBezierTo(p.dx, p.dy, p.dx + r * .8, p.dy)
          ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + r)
          ..quadraticBezierTo(p.dx, p.dy, p.dx - r * .8, p.dy)
          ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - r),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_StarChart oldDelegate) => false;
}
