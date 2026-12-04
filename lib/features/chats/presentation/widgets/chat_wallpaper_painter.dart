import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Subtle Nexus geometric background wallpaper for [ChatRoomScreen].
class ChatWallpaperPainter extends CustomPainter {
  const ChatWallpaperPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final lineColor = (isDark ? AppColors.indigo : AppColors.lightBorder)
        .withValues(alpha: isDark ? 0.08 : 0.45);
    final accentColor = AppColors.cyan.withValues(alpha: isDark ? 0.05 : 0.08);

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;

    const step = 48.0;
    for (double y = 0; y < size.height + step; y += step) {
      for (double x = 0; x < size.width + step; x += step) {
        final offsetX = ((y / step).floor().isEven) ? x : x + step / 2;
        final rect = Rect.fromCenter(
          center: Offset(offsetX, y),
          width: 14,
          height: 14,
        );
        canvas.save();
        canvas.translate(rect.center.dx, rect.center.dy);
        canvas.rotate(0.785398); // 45 degrees diamond
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: 10, height: 10),
          linePaint,
        );
        canvas.restore();
        canvas.drawCircle(Offset(offsetX, y), 1.6, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant ChatWallpaperPainter oldDelegate) {
    return oldDelegate.isDark != isDark;
  }
}
