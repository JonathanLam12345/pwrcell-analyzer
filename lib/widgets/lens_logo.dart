import 'package:flutter/material.dart';

import '../theme.dart';

/// The PWRlens mark (magnifier + power pulse), drawn in code so it
/// stays sharp at any size. Geometry matches the logo files (120×120 grid).
class LensMark extends StatelessWidget {
  final double size;
  final Color lensColor;
  final Color pulseColor;
  final double strokeScale; // >1 thickens strokes for small sizes

  const LensMark({
    super.key,
    this.size = 30,
    this.lensColor = Colors.white,
    this.pulseColor = PwrColors.orange,
    this.strokeScale = 1,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LensPainter(lensColor, pulseColor, strokeScale)),
      );
}

class _LensPainter extends CustomPainter {
  final Color lens;
  final Color pulse;
  final double k;

  _LensPainter(this.lens, this.pulse, this.k);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 120;
    canvas.scale(s, s);

    final ring = Paint()
      ..color = lens
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7 * k;
    canvas.drawCircle(const Offset(50, 50), 35, ring);

    // Handle: flat end inside the ring (no bulge), rounded outer end.
    final hw = 12 * k;
    final handle = Paint()
      ..color = lens
      ..style = PaintingStyle.stroke
      ..strokeWidth = hw
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(const Offset(75, 75), const Offset(102, 102), handle);
    canvas.drawCircle(const Offset(102, 102), hw / 2, Paint()..color = lens);

    final p = Path()
      ..moveTo(22, 52)
      ..lineTo(34, 52)
      ..lineTo(40, 36)
      ..lineTo(50, 68)
      ..lineTo(58, 42)
      ..lineTo(63, 52)
      ..lineTo(78, 52);
    canvas.drawPath(
      p,
      Paint()
        ..color = pulse
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_LensPainter old) => old.lens != lens || old.pulse != pulse || old.k != k;
}

/// "PWRlens" wordmark: bold PWR + orange lens.
class Wordmark extends StatelessWidget {
  final double fontSize;
  final Color color;

  const Wordmark({super.key, this.fontSize = 22, this.color = Colors.white});

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: 'PWR', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
          const TextSpan(text: 'lens', style: TextStyle(fontWeight: FontWeight.w600, color: PwrColors.orange)),
        ]),
        style: TextStyle(fontSize: fontSize, letterSpacing: -0.3, height: 1),
      );
}
