import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:bloc/bloc.dart';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/camera_utils.dart';
import '../../core/utils/isolate_worker.dart';
import '../../data/models/user_model.dart';
import '../../data/services/ml_service.dart';
import 'face_event.dart';
import 'face_state.dart';

class FaceBloc extends Bloc<FaceEvent, FaceState> {
  final MLService _mlService = MLService();
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.fast,
      enableContours: false,
      enableClassification: false,
      minFaceSize: 0.15,
    ),
  );
  
  List<User> _registeredUsers = [];
  bool _isLocallyProcessing = false;
  static const String _usersKey = 'saved_users_list';

  // متغیرهای اسکن هوشمند
  bool _isScanningMode = false;
  String? _scanningName;
  List<List<double>> _collectedEmbeddings = [];
  final int _targetSamples = 5; 

  // متغیرهای Voting
  final Map<String, int> _recognitionHistory = {};
  int _frameCounter = 0;

  FaceBloc() : super(FaceInitial()) {
    on<InitializeInfras>((event, emit) async {
      await _mlService.initialize();
      final prefs = await SharedPreferences.getInstance();
      final String? usersJson = prefs.getString(_usersKey);
      if (usersJson != null) {
        List<dynamic> list = jsonDecode(usersJson);
        _registeredUsers = list.map((e) => User.fromJson(e)).toList();
      }
      emit(FaceReady(registeredUsers: List.from(_registeredUsers)));
    });

    on<StartScanning>((event, emit) {
      _isScanningMode = true;
      _scanningName = event.name;
      _collectedEmbeddings.clear();
      emit(FaceReady(
        registeredUsers: List.from(_registeredUsers),
        isScanning: true,
        scanProgress: 0,
      ));
    });

    on<RegisterFace>((event, emit) async {
      try {
        final picker = ImagePicker();
        final file = await picker.pickImage(source: event.source);
        if (file != null) {
          emit(FaceLoading());
          final bytes = await File(file.path).readAsBytes();
          img.Image? image = img.decodeImage(bytes);
          if (image != null) {
            final inputImage = InputImage.fromFilePath(file.path);
            final faces = await _faceDetector.processImage(inputImage);
            if (faces.isNotEmpty) {
               final embedding = _getEmbeddingFromFace(image, faces.first);
               if (embedding != null) {
                  User newUser = User(name: event.name, embedding: embedding, imagePath: file.path);
                  _registeredUsers.add(newUser);
                  await _saveUsers();
                  emit(FaceReady(lastRegisteredImage: File(file.path), registeredUsers: List.from(_registeredUsers)));
               }
            }
          }
        } else {
          emit(FaceReady(registeredUsers: List.from(_registeredUsers)));
        }
      } catch (e) {
        emit(FaceReady(registeredUsers: List.from(_registeredUsers)));
      }
    });

    on<DeleteUser>((event, emit) async {
      _registeredUsers.removeWhere((user) => user.name == event.user.name);
      await _saveUsers();
      emit(FaceReady(registeredUsers: List.from(_registeredUsers)));
    });

    on<DeleteAllFaces>((event, emit) async {
       _registeredUsers.clear();
       _recognitionHistory.clear();
       final prefs = await SharedPreferences.getInstance();
       await prefs.remove(_usersKey);
       emit(FaceReady(registeredUsers: []));
    });

    on<ProcessFrame>((event, emit) async {
      if (_isLocallyProcessing) return;
      _isLocallyProcessing = true;

      try {
        InputImageRotation rotation = CameraUtils.rotationIntToImageRotation(event.sensorOrientation);
        if (event.camera.lensDirection == CameraLensDirection.front) {
          rotation = InputImageRotation.rotation270deg;
        }

        final inputImage = CameraUtils.inputImageFromCameraImage(event.image, event.camera, rotation);
        final faces = await _faceDetector.processImage(inputImage);

        if (faces.isEmpty) {
          _recognitionHistory.clear();
          emit(FaceReady(
            detectedFaces: {}, 
            registeredUsers: List.from(_registeredUsers),
            isScanning: _isScanningMode,
            scanProgress: _isScanningMode ? (_collectedEmbeddings.length * 100 ~/ _targetSamples) : 0
          ));
          return;
        }

        final transferData = IsolateWorker.createTransferData(event.image, event.camera.lensDirection == CameraLensDirection.front ? 1 : 0);
        final img.Image frameImg = await compute(IsolateWorker.convertImageInIsolate, transferData);

        Map<Rect, String?> results = {};

        // >>> حالت اسکن هوشمند <<<
        if (_isScanningMode && faces.isNotEmpty) {
          final face = faces.first;
          final embedding = _getEmbeddingFromFace(frameImg, face);
          
          if (embedding != null) {
            _collectedEmbeddings.add(embedding);
            
            int progress = (_collectedEmbeddings.length * 100) ~/ _targetSamples;
            
            if (_collectedEmbeddings.length >= _targetSamples) {
              // میانگین گیری
              List<double> finalEmbedding = _mlService.calculateMeanEmbedding(_collectedEmbeddings);
              
              User newUser = User(name: _scanningName!, embedding: finalEmbedding, imagePath: "");
              _registeredUsers.add(newUser);
              await _saveUsers();
              
              _isScanningMode = false;
              _collectedEmbeddings.clear();
              print("✅ Smart Scan Completed!");
            }
            
            emit(FaceReady(
              registeredUsers: List.from(_registeredUsers),
              isScanning: _isScanningMode,
              scanProgress: progress,
              detectedFaces: {face.boundingBox: "Scanning... $progress%"}
            ));
            return;
          }
        }

        // >>> حالت تشخیص عادی <<<
        if (!_isScanningMode && _registeredUsers.isNotEmpty) {
          for (var face in faces) {
            final embedding = _getEmbeddingFromFace(frameImg, face);
            if (embedding != null) {
              User? user = _mlService.findClosestUser(embedding, _registeredUsers);
              
              // سیستم Voting
              if (user != null) {
                _recognitionHistory[user.name] = (_recognitionHistory[user.name] ?? 0) + 1;
              }
              
              _frameCounter++;
              String? finalName;
              if (_frameCounter > 2) {
                 var winner = _recognitionHistory.entries.fold<MapEntry<String, int>?>(
                   null, (max, entry) => (max == null || entry.value > max.value) ? entry : max
                 );
                 if (winner != null && winner.value >= 2) finalName = winner.key;
                 
                 if (_frameCounter > 8) {
                   _recognitionHistory.clear();
                   _frameCounter = 0;
                 }
              }
              results[face.boundingBox] = finalName ?? user?.name;
            } else {
              results[face.boundingBox] = null;
            }
          }
        } else if (!_isScanningMode) {
           for (var f in faces) results[f.boundingBox] = null;
        }

        emit(FaceReady(
          detectedFaces: results, 
          registeredUsers: List.from(_registeredUsers),
          isScanning: false
        ));

      } catch (e) {
        print("Error: $e");
      } finally {
        _isLocallyProcessing = false;
      }
    });
  }

  List<double>? _getEmbeddingFromFace(img.Image image, Face face) {
    try {
      int x = face.boundingBox.left.toInt();
      int y = face.boundingBox.top.toInt();
      int w = face.boundingBox.width.toInt();
      int h = face.boundingBox.height.toInt();
      
      int pX = (w * 0.2).toInt();
      int pY = (h * 0.2).toInt();
      
      int cX = (x - pX).clamp(0, image.width - 1);
      int cY = (y - pY).clamp(0, image.height - 1);
      int cW = (w + 2*pX).clamp(1, image.width - cX);
      int cH = (h + 2*pY).clamp(1, image.height - cY);

      if (cW <= 0 || cH <= 0) return null;

      img.Image cropped = img.copyCrop(image, x: cX, y: cY, width: cW, height: cH);
      return _mlService.getEmbeddings(cropped);
    } catch (e) {
      return null;
    }
  }

  Future<void> _saveUsers() async {
    final prefs = await SharedPreferences.getInstance();
    String jsonStr = jsonEncode(_registeredUsers.map((e) => e.toJson()).toList());
    await prefs.setString(_usersKey, jsonStr);
  }
}