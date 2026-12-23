import 'package:flutter/material.dart';
import 'package:navastra_app/core/theme/design_tokens.dart';

/// Original vector brand emblem for NavAstra: a protective guiding aperture
/// framing a forward compass chevron symbolizing safe, intelligent vision.
class NavAstraLogo extends StatelessWidget {
  const NavAstraLogo({
    this.size = 40,
    super.key,
  });

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _NavAstraLogoPainter(),
        ),
      ),
    );
  }
}

class _NavAstraLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final radius = Radius.circular(w * 0.28);

    // Rounded deep-navy emblem container
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0E3A5F), Color(0xFF082036)],
      ).createShader(rect);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), bgPaint);

    // Subtle crisp cyan rim
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.04
      ..color = NavAstraTokens.brandPrimary.withValues(alpha: 0.65);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(w * 0.02), radius),
      rimPaint,
    );

    // Sonar guiding arc (upper vision field)
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.075
      ..color = NavAstraTokens.brandSecondary.withValues(alpha: 0.45);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w * 0.5, h * 0.58), radius: w * 0.34),
      3.55,
      2.32,
      false,
      arcPaint,
    );

    // Forward guiding chevron ("Astra" star / path arrow)
    final arrowPath = Path()
      ..moveTo(w * 0.5, h * 0.24)
      ..lineTo(w * 0.72, h * 0.72)
      ..lineTo(w * 0.5, h * 0.58)
      ..lineTo(w * 0.28, h * 0.72)
      ..close();
    final arrowPaint = Paint()
      ..color = NavAstraTokens.brandPrimary
      ..style = PaintingStyle.fill;
    canvas.drawPath(arrowPath, arrowPaint);

    // Bright focal dot inside arrow base
    final dotPaint = Paint()..color = NavAstraTokens.textPrimary;
    canvas.drawCircle(Offset(w * 0.5, h * 0.75), w * 0.055, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
