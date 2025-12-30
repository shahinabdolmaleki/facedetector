import 'dart:io';
import 'dart:ui';
import '../../data/models/user_model.dart';

abstract class FaceState {}

class FaceInitial extends FaceState {}

class FaceLoading extends FaceState {}

class FaceReady extends FaceState {
  final Map<Rect, String?> detectedFaces;
  final List<User> registeredUsers;
  final File? lastRegisteredImage;
  
  // >>> متغیرهای جدید که باعث ارور شده بودند <<<
  final bool isScanning; // وضعیت اسکن
  final int scanProgress; // درصد پیشرفت

  FaceReady({
    this.detectedFaces = const {},
    this.registeredUsers = const [],
    this.lastRegisteredImage,
    this.isScanning = false, // مقدار پیش‌فرض
    this.scanProgress = 0,   // مقدار پیش‌فرض
  });
}