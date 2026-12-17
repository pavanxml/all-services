part of 'app.dart';

// Bearings are clockwise from north. The maps disable rotation.
Marker _riderPin(
  LatLng at,
  RoadPath path,
  double progress,
  String label, {
  double size = 62,
}) => Marker(
  point: at,
  width: size,
  height: size,
  child: Semantics(
    label: label,
    child: _Rider(heading: path.heading(progress)),
  ),
);

class _Rider extends StatefulWidget {
  const _Rider({required this.heading});
  final double heading;
  @override
  State<_Rider> createState() => _RiderState();
}

class _RiderState extends State<_Rider> {
  late double rotation = widget.heading;
  @override
  void didUpdateWidget(_Rider oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Cross north without spinning a full circle.
    final delta = widget.heading - rotation;
    rotation += math.atan2(math.sin(delta), math.cos(delta));
  }

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: rotation / (2 * math.pi),
    duration: const Duration(milliseconds: 230),
    curve: Curves.easeOut,
    child: const RepaintBoundary(
      child: CustomPaint(painter: _ScooterPainter(), child: SizedBox.expand()),
    ),
  );
}

// A north-facing rider drawn at device resolution, with a white keyline
// against busy streets. Colours stay legible on both light and dark tiles.
class _ScooterPainter extends CustomPainter {
  const _ScooterPainter();
  @override
  bool shouldRepaint(_ScooterPainter oldDelegate) => false;
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 64, size.height / 64);
    const navy = Color(0xff102e3c), white = Colors.white;
    const mint = Color(0xff25e3cc), petrol = Color(0xff00867e);
    Paint solid(Color color) => Paint()..color = color;
    void panel(double x, double y, double w, double h, double r, Color color) =>
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
          solid(color),
        );
    void bar(double x, double y, double u, double v, double w, Color color) =>
        c.drawLine(
          Offset(x, y),
          Offset(u, v),
          solid(color)
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round,
        );
    final body = Path()
      ..moveTo(32, 3)
      ..quadraticBezierTo(39, 3, 39, 13)
      ..lineTo(46, 14)
      ..quadraticBezierTo(50, 14, 50, 19)
      ..lineTo(46, 36)
      ..lineTo(42, 42)
      ..lineTo(42, 52)
      ..quadraticBezierTo(42, 60, 32, 60)
      ..quadraticBezierTo(22, 60, 22, 52)
      ..lineTo(22, 42)
      ..lineTo(18, 36)
      ..lineTo(14, 19)
      ..quadraticBezierTo(14, 14, 18, 14)
      ..lineTo(25, 13)
      ..quadraticBezierTo(25, 3, 32, 3)
      ..close();
    c.drawShadow(body, const Color(0xff001e2a), 5, true);
    c.drawPath(
      body,
      solid(white)
        ..strokeWidth = 4.5
        ..style = PaintingStyle.stroke,
    );
    c.drawPath(body, solid(navy));
    panel(29, 4, 6, 10, 3, navy);
    panel(27, 8, 10, 15, 5, petrol);
    panel(29, 8, 6, 7, 3, mint);
    panel(21, 14, 22, 12, 6, petrol);
    panel(23, 14, 18, 6, 3, mint);
    panel(26, 14, 12, 4, 2, white);
    for (final s in [-1.0, 1.0]) {
      bar(32 + 10 * s, 18, 32 + 17 * s, 11, 4.5, white);
      bar(32 + 10 * s, 18, 32 + 17 * s, 11, 2, navy);
      c.drawCircle(Offset(32 + 17 * s, 11), 4, solid(white));
      c.drawCircle(Offset(32 + 17 * s, 11), 2.8, solid(navy));
      bar(32 + 11 * s, 18, 32 + 16 * s, 19, 4, navy);
      bar(32 + 12 * s, 22, 32 + 12 * s, 32, 5, petrol);
      bar(32 + 12 * s, 23, 32 + 12 * s, 30, 2, mint);
      bar(32 + 12 * s, 32, 32 + 7 * s, 37, 6, petrol);
    }
    panel(24, 40, 16, 16, 6, petrol);
    panel(26, 46, 12, 6, 3, navy);
    panel(27, 53, 10, 3, 1.5, const Color(0xffff543c));
    panel(21, 28, 22, 18, 8, petrol);
    panel(22, 33, 20, 11, 5, mint);
    panel(24, 37, 16, 6, 3, petrol);
    bar(28, 40, 36, 40, 2, white);
    c.drawCircle(const Offset(32, 28), 10, solid(navy));
    c.drawCircle(const Offset(32, 28), 8.5, solid(const Color(0xffffa313)));
    c.drawCircle(const Offset(31, 27), 7.2, solid(const Color(0xffffd558)));
    panel(24, 23, 16, 6, 3, navy);
    bar(27, 25, 33, 25, 1.6, const Color(0xff86f2e0));
    bar(28, 31, 30, 32, 2, white);
    c.restore();
  }
}
