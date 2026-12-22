import 'package:flutter/material.dart';

/// QWatch app icon widget.
class ChronoCloverLogo extends StatelessWidget {
  final double size;

  const ChronoCloverLogo({super.key, this.size = 38});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _IvoChronoQLogoPainter()),
    );
  }
}

class _IvoChronoQLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 108.0;
    canvas.save();
    canvas.scale(s, s);

    // Deep obsidian-cobalt rounded squircle background (no white bg)
    const bgRect = Rect.fromLTWH(2, 2, 104, 104);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bgRect, const Radius.circular(26)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E2442), Color(0xFF111528), Color(0xFF080A14)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(bgRect),
    );

    const c = Offset(54, 54);

    // Soft outer luminous halo
    canvas.drawCircle(c, 37, Paint()..color = const Color(0xFF6366F1).withValues(alpha: 0.22));

    // Contact shadow
    canvas.drawCircle(const Offset(54, 56.5), 30, Paint()..color = Colors.black.withValues(alpha: 0.42));

    // 3-stop sculpted Cyan-Indigo bezel disc
    final discRect = Rect.fromCircle(center: c, radius: 30);
    canvas.drawCircle(
      c,
      30,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF38BDF8), Color(0xFF6366F1), Color(0xFF312E81)],
          stops: [0.0, 0.48, 1.0],
        ).createShader(discRect),
    );

    // Recessed inner dial
    canvas.drawCircle(c, 22.5, Paint()..color = const Color(0xFF0D1122).withValues(alpha: 0.86));
    canvas.drawCircle(
      c,
      22.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    // 4 cardinal ticks
    final tBright = Paint()
      ..color = Colors.white.withValues(alpha: 0.95)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    final tSoft = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(54, 35.5), const Offset(54, 39.2), tBright);
    canvas.drawLine(const Offset(54, 68.8), const Offset(54, 72.5), tSoft);
    canvas.drawLine(const Offset(35.5, 54), const Offset(39.2, 54), tSoft);
    canvas.drawLine(const Offset(68.8, 54), const Offset(72.5, 54), tSoft);

    // 10:10 crisp white watch hands
    canvas.drawLine(
      c,
      const Offset(44.2, 45.6),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 4.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      c,
      const Offset(65.8, 42.2),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round,
    );

    // Cyan Q-tail sweep at 4:30
    canvas.drawLine(
      const Offset(68, 68),
      const Offset(78.5, 78.5),
      Paint()
        ..color = const Color(0xFF38BDF8)
        ..strokeWidth = 5.4
        ..strokeCap = StrokeCap.round,
    );

    // Warm gold center pinion
    canvas.drawCircle(c, 4.0, Paint()..color = const Color(0xFFFDE68A));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
