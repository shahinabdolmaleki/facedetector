import 'dart:math';
import 'dart:typed_data';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import '../models/user_model.dart';

class MLService {
  Interpreter? _interpreter;
  
  static const int INPUT_SIZE = 160; 
  static const int OUTPUT_SIZE = 128;
  
  // >>> آستانه امنیتی <<<
  // در روش اقلیدسی: عدد کمتر = شباهت بیشتر
  // اگر همه سبز می‌شوند، این عدد را کم کنید (مثلا 0.45)
  // اگر خودتان را نمی‌شناسد، این عدد را زیاد کنید (مثلا 0.60)
  static const double THRESHOLD = 0.50; 

  Future<void> initialize() async {
    try {
      var options = InterpreterOptions()..threads = 4;
      _interpreter = await Interpreter.fromAsset('assets/facenet.tflite', options: options);
      print('✅ FaceNet Model Loaded (Strict & Normalized)');
    } catch (e) {
      print('❌ MLService Error: $e');
    }
  }

  List<double> getEmbeddings(img.Image faceImage) {
    if (_interpreter == null) throw Exception('Interpreter is null');

    img.Image resizedImage = img.copyResize(faceImage, width: INPUT_SIZE, height: INPUT_SIZE);

    List input = _imageToByteListFloat32(resizedImage);
    List output = List.filled(1 * OUTPUT_SIZE, 0).reshape([1, OUTPUT_SIZE]);

    _interpreter!.run(input, output);

    List<double> rawEmbeddings = List<double>.from(output[0]);
    
    // >>> نکته کلیدی: نرمال‌سازی خروجی <<<
    // بدون این خط، FaceNet درست کار نمی‌کند و همه را شبیه هم می‌بیند
    return _l2Normalize(rawEmbeddings);
  }

  List<double> calculateMeanEmbedding(List<List<double>> embeddings) {
    if (embeddings.isEmpty) return [];
    int dimensions = embeddings[0].length;
    List<double> mean = List.filled(dimensions, 0.0);
    for (var emb in embeddings) {
      for (int i = 0; i < dimensions; i++) {
        mean[i] += emb[i];
      }
    }
    for (int i = 0; i < dimensions; i++) {
      mean[i] /= embeddings.length;
    }
    return _l2Normalize(mean);
  }

  List _imageToByteListFloat32(img.Image image) {
    var convertedBytes = Float32List(1 * INPUT_SIZE * INPUT_SIZE * 3);
    var buffer = Float32List.view(convertedBytes.buffer);
    int pixelIndex = 0;

    for (var i = 0; i < INPUT_SIZE; i++) {
      for (var j = 0; j < INPUT_SIZE; j++) {
        var pixel = image.getPixel(j, i);
        // نرمال سازی استاندارد FaceNet
        buffer[pixelIndex++] = (pixel.r - 127.5) / 127.5;
        buffer[pixelIndex++] = (pixel.g - 127.5) / 127.5;
        buffer[pixelIndex++] = (pixel.b - 127.5) / 127.5;
      }
    }
    return convertedBytes.reshape([1, INPUT_SIZE, INPUT_SIZE, 3]);
  }

  // تابع نرمال‌سازی بردار (طول بردار را ۱ می‌کند)
  List<double> _l2Normalize(List<double> embeddings) {
    double sum = 0;
    for (var element in embeddings) sum += element * element;
    double norm = sqrt(sum);
    if (norm == 0) return embeddings;
    return embeddings.map((e) => e / norm).toList();
  }

  User? findClosestUser(List<double> currentEmb, List<User> users) {
    User? closestUser;
    double minDistance = 10.0; 

    for (var user in users) {
      double distance = _euclideanDistance(currentEmb, user.embedding);
      
      if (distance < minDistance) {
        minDistance = distance;
        closestUser = user;
      }
    }

    // لاگ‌گیری دقیق برای تنظیم دستی
    if (closestUser != null) {
        // این خط را حتما در کنسول نگاه کنید
        print("Checking ${closestUser.name}: Distance = ${minDistance.toStringAsFixed(3)} (Threshold: $THRESHOLD)");
        
        if (minDistance <= THRESHOLD) {
          return closestUser;
        }
    }
    return null;
  }

  double _euclideanDistance(List<double> v1, List<double> v2) {
    double sum = 0;
    for (int i = 0; i < v1.length; i++) {
      sum += pow((v1[i] - v2[i]), 2);
    }
    return sqrt(sum);
  }
}