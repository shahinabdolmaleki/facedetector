import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

class FacePainter extends CustomPainter {
  final Map<Rect, String?> detectedFaces;
  final Size imageSize;
  final Size widgetSize;
  final CameraLensDirection lensDirection;

  FacePainter({
    required this.detectedFaces,
    required this.imageSize,
    required this.widgetSize,
    required this.lensDirection,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (detectedFaces.isEmpty) return;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    final double scaleX = widgetSize.width / imageSize.height;
    final double scaleY = widgetSize.height / imageSize.width;

    for (var entry in detectedFaces.entries) {
      final Rect faceRect = entry.key;
      String? name = entry.value;

      // >>> تغییرات جدید <<<
      // تعیین رنگ: سبز برای آشنا، قرمز برای ناشناس
      final Color color = name != null ? Colors.greenAccent : Colors.redAccent;
      
      // تعیین متن: اسم شخص یا کلمه "Unknown"
      final String label = name ?? "Unknown";

      paint.color = color;

      // محاسبه مختصات
      double left, top, right, bottom;
      if (lensDirection == CameraLensDirection.front) {
        left = (imageSize.height - faceRect.right) * scaleX;
        right = (imageSize.height - faceRect.left) * scaleX;
      } else {
        left = faceRect.left * scaleX;
        right = faceRect.right * scaleX;
      }
      top = faceRect.top * scaleY;
      bottom = faceRect.bottom * scaleY;

      final Rect scaledRect = Rect.fromLTRB(left, top, right, bottom);

      // رسم کادر
      canvas.drawRect(scaledRect, paint);

      // رسم متن (همیشه رسم می‌شود)
      _drawName(canvas, scaledRect, label, color);
    }
  }

  void _drawName(Canvas canvas, Rect faceRect, String text, Color color) {
    // پس‌زمینه متن (نیمه شفاف با رنگ وضعیت)
    final textBgPaint = Paint()..color = color.withOpacity(0.7);
    
    final textSpan = TextSpan(
      text: text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontWeight: FontWeight.bold,
      ),
    );
    
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();

    // کشیدن کادر پس‌زمینه متن
    canvas.drawRect(
      Rect.fromLTWH(
        faceRect.left, 
        faceRect.top - textPainter.height - 5, 
        textPainter.width + 10, 
        textPainter.height + 5
      ),
      textBgPaint,
    );

    // کشیدن خود متن
    textPainter.paint(
      canvas, 
      Offset(faceRect.left + 5, faceRect.top - textPainter.height - 2)
    );
  }

  @override
  bool shouldRepaint(FacePainter oldDelegate) => true;
}