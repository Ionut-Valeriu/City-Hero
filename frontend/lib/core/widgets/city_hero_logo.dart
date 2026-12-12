import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Custom minimal geometric CityHero brand mark (map pin + city skyline).
class CityHeroLogo extends StatelessWidget {
  final double size;

  const CityHeroLogo({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF28965A) : const Color(0xFF1B6E42);

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CityHeroLogoPainter(background: bg),
      ),
    );
  }
}

class _CityHeroLogoPainter extends CustomPainter {
  final Color background;

  const _CityHeroLogoPainter({required this.background});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bgPaint = Paint()..color = background;
    final whitePaint = Paint()..color = Colors.white;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(w * 0.24),
    );
    canvas.drawRRect(rect, bgPaint);

    // Map pin silhouette
    final cx = w * 0.5;
    final cy = h * 0.42;
    final r = w * 0.27;
    final tipY = h * 0.85;

    canvas.drawCircle(Offset(cx, cy), r, whitePaint);

    final angle = 32 * math.pi / 180;
    final pinTail = Path()
      ..moveTo(cx - r * math.cos(angle), cy + r * math.sin(angle))
      ..lineTo(cx + r * math.cos(angle), cy + r * math.sin(angle))
      ..lineTo(cx, tipY)
      ..close();
    canvas.drawPath(pinTail, whitePaint);

    // Minimal 3-building city skyline cutout inside the pin
    final baseY = cy + r * 0.48;
    final bw = r * 0.34;
    final gap = r * 0.08;

    canvas.drawRect(
      Rect.fromLTRB(cx - bw * 1.5 - gap, cy - r * 0.12, cx - bw * 0.5 - gap, baseY),
      bgPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(cx - bw * 0.5, cy - r * 0.48, cx + bw * 0.5, baseY),
      bgPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(cx + bw * 0.5 + gap, cy - r * 0.26, cx + bw * 1.5 + gap, baseY),
      bgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CityHeroLogoPainter oldDelegate) =>
      oldDelegate.background != background;
}
