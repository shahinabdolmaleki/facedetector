import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:camera/camera.dart';

class IsolateWorker {
  static Map<String, dynamic> createTransferData(CameraImage image, int dir) {
    return {
      'planes': image.planes.map((p) => {
        'bytes': p.bytes,
        'bytesPerRow': p.bytesPerRow,
        'bytesPerPixel': p.bytesPerPixel,
      }).toList(),
      'width': image.width,
      'height': image.height,
      'rotation': dir,
    };
  }

  static img.Image convertImageInIsolate(Map<String, dynamic> data) {
    final int width = data['width'];
    final int height = data['height'];
    final List planes = data['planes'];
    final int rotation = data['rotation'];

    img.Image rgbImage = img.Image(width: width, height: height);

    if (planes.length < 3) {
      // حالت تک لایه (برای برخی گوشی‌های خاص)
      final plane = planes[0];
      final Uint8List bytes = plane['bytes'];
      
      try {
        rgbImage = img.Image.fromBytes(
          width: width,
          height: height,
          bytes: bytes.buffer,
          order: img.ChannelOrder.bgra,
        );
      } catch (e) {
        // اگر خطا داد، تصویر خالی برگردان تا برنامه کرش نکند
        return img.Image(width: width, height: height); 
      }
    } else {
      // حالت استاندارد YUV
      final yPlane = planes[0];
      final uPlane = planes[1];
      final vPlane = planes[2];

      final Uint8List yBytes = yPlane['bytes'];
      final Uint8List uBytes = uPlane['bytes'];
      final Uint8List vBytes = vPlane['bytes'];

      int yRowStride = yPlane['bytesPerRow'];
      int uvRowStride = uPlane['bytesPerRow'];
      int uvPixelStride = uPlane['bytesPerPixel'] ?? 1;

      // >>>> اصلاح باگ سامسونگ (Samsung Fix) <<<<
      // محاسبه می‌کنیم که اگر با این Stride پیش برویم، آیا از آرایه بیرون می‌زنیم؟
      // آخرین ایندکس مورد نیاز: (height - 1) * stride + (width - 1)
      final int requiredYSize = (height - 1) * yRowStride + (width - 1);
      
      // اگر سایز مورد نیاز از سایز واقعی بیشتر بود، یعنی Stride اشتباه گزارش شده است.
      // در این حالت، Stride را برابر با عرض تصویر (حالت فشرده) در نظر می‌گیریم.
      if (requiredYSize >= yBytes.length) {
        yRowStride = width;
      }
      
      // همین چک برای UV
      final int requiredUVSize = ((height ~/ 2) - 1) * uvRowStride + ((width ~/ 2) - 1) * uvPixelStride;
      if (requiredUVSize >= uBytes.length) {
         uvRowStride = width ~/ 2 * uvPixelStride; // تقریبی برای حالت فشرده
         if (uvRowStride == 0) uvRowStride = width ~/ 2; 
      }

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          
          final int yIndex = (y * yRowStride) + x;
          final int uvIndex = ((y ~/ 2) * uvRowStride) + ((x ~/ 2) * uvPixelStride);

          // گارد نهایی: اگر باز هم ایندکس غلط بود، پیکسل را رد کن (کرش نکن)
          if (yIndex >= yBytes.length || uvIndex >= uBytes.length || uvIndex >= vBytes.length) {
            continue; 
          }

          final yp = yBytes[yIndex];
          final up = uBytes[uvIndex];
          final vp = vBytes[uvIndex];

          int r = (yp + vp * 1436 / 1024 - 179).round().clamp(0, 255);
          int g = (yp - up * 46549 / 131072 + 44 - vp * 93604 / 131072 + 91).round().clamp(0, 255);
          int b = (yp + up * 1814 / 1024 - 227).round().clamp(0, 255);

          rgbImage.setPixelRgb(x, y, r, g, b);
        }
      }
    }

    // چرخش نهایی
    if (rotation == 1) { 
      return img.flipHorizontal(img.copyRotate(rgbImage, angle: -90));
    } else { 
      return img.copyRotate(rgbImage, angle: 90);
    }
  }
}