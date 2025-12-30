import 'dart:io';
import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import '../logic/bloc/face_bloc.dart';
import '../logic/bloc/face_event.dart';
import '../logic/bloc/face_state.dart';
import 'user_list_screen.dart';
import 'widgets/face_painter.dart';

class HomeScreen extends StatefulWidget {
  final List<CameraDescription> cameras;
  const HomeScreen({Key? key, required this.cameras}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  int _cameraIndex = 1;
  bool _isProcessing = false;
  bool _isCameraInitialized = false;
  bool _isCameraChanging = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    context.read<FaceBloc>().add(InitializeInfras());
    if (widget.cameras.length < 2) _cameraIndex = 0;
    Future.delayed(const Duration(milliseconds: 200), _startCamera);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopCamera();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stopCamera();
    } else if (state == AppLifecycleState.resumed) {
      _startCamera();
    }
  }

  Future<void> _toggleCamera() async {
    if (widget.cameras.length < 2) return;
    setState(() {
      _isCameraInitialized = false;
      _cameraIndex = (_cameraIndex + 1) % widget.cameras.length;
    });
    await _stopCamera();
    await _startCamera();
  }

  Future<void> _stopCamera() async {
    if (_isCameraChanging) return;
    _isCameraChanging = true;
    final camera = _controller;
    if (mounted) setState(() { _controller = null; _isCameraInitialized = false; });
    try {
      if (camera != null && camera.value.isInitialized) {
        await camera.stopImageStream();
        await camera.dispose();
      }
    } catch (e) { debugPrint("Error stopping camera: $e"); } 
    finally { _isCameraChanging = false; }
  }

  Future<void> _startCamera() async {
    if (widget.cameras.isEmpty || _isCameraChanging) return;
    _isCameraChanging = true;
    final camera = widget.cameras[_cameraIndex];
    final controller = CameraController(camera, ResolutionPreset.medium, enableAudio: false, imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888);
    try {
      await controller.initialize();
      if (!mounted) { _isCameraChanging = false; return; }
      setState(() { _controller = controller; _isCameraInitialized = true; });
      await controller.startImageStream((image) {
        if (_isProcessing) return;
        _isProcessing = true;
        context.read<FaceBloc>().add(ProcessFrame(image, camera, camera.sensorOrientation));
      });
    } catch (e) { debugPrint("Error starting camera: $e"); } 
    finally { _isCameraChanging = false; }
  }

  // >>> English Dialogs <<<
  Future<void> _showScanDialog() async {
    final TextEditingController nameController = TextEditingController();
    final faceBloc = context.read<FaceBloc>();
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Smart Face Scan"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text("Enter name. The app will take 5 consecutive shots.", style: TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            TextField(controller: nameController, autofocus: true, decoration: const InputDecoration(hintText: "User Name", border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty) {
                Navigator.pop(context);
                faceBloc.add(StartScanning(nameController.text.trim()));
              }
            },
            child: const Text("Start Scan"),
          ),
        ],
      ),
    );
  }

  Future<void> _showGalleryDialog() async {
    final TextEditingController nameController = TextEditingController();
    final faceBloc = context.read<FaceBloc>();
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Register from Gallery"),
        content: TextField(controller: nameController, decoration: const InputDecoration(hintText: "User Name")),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
          ElevatedButton(
            onPressed: () {
              if (nameController.text.trim().isNotEmpty) {
                Navigator.pop(context);
                faceBloc.add(RegisterFace(ImageSource.gallery, nameController.text.trim()));
              }
            },
            child: const Text("Pick Image"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Face Recognition"),
        actions: [
          IconButton(
            onPressed: _toggleCamera,
            icon: const Icon(Icons.cameraswitch_rounded),
            tooltip: "Switch Camera",
          ),
          IconButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const UserListScreen())),
            icon: const Icon(Icons.people),
            tooltip: "Users",
          )
        ],
      ),
      body: BlocListener<FaceBloc, FaceState>(
        listener: (context, state) { if (state is FaceReady) _isProcessing = false; },
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              color: Colors.grey.shade100,
              child: BlocBuilder<FaceBloc, FaceState>(
                builder: (context, state) {
                  if (state is FaceReady && state.isScanning) {
                    return Column(
                      children: [
                        LinearProgressIndicator(value: state.scanProgress / 100, minHeight: 10, borderRadius: BorderRadius.circular(5)),
                        const SizedBox(height: 8),
                        Text("Scanning Face: ${state.scanProgress}%", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                        const Text("Please move your head slightly", style: TextStyle(fontSize: 12)),
                      ],
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _showScanDialog,
                        icon: const Icon(Icons.face_retouching_natural),
                        label: const Text("Smart Scan"),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[700], foregroundColor: Colors.white),
                      ),
                      ElevatedButton.icon(
                        onPressed: _showGalleryDialog,
                        icon: const Icon(Icons.photo_library),
                        label: const Text("Gallery"),
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple, foregroundColor: Colors.white),
                      ),
                    ],
                  );
                },
              ),
            ),
            Expanded(
              child: !_isCameraInitialized || _controller == null
                  ? const Center(child: CircularProgressIndicator())
                  : BlocBuilder<FaceBloc, FaceState>(
                      builder: (context, state) {
                        Map<Rect, String?> faces = {};
                        if (state is FaceReady) faces = state.detectedFaces;
                        return LayoutBuilder(
                          builder: (ctx, constraints) {
                            final size = Size(constraints.maxWidth, constraints.maxWidth * _controller!.value.aspectRatio);
                            return Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox(width: size.width, height: size.height, child: CameraPreview(_controller!)),
                                if (faces.isNotEmpty) CustomPaint(size: size, painter: FacePainter(detectedFaces: faces, imageSize: Size(_controller!.value.previewSize!.height, _controller!.value.previewSize!.width), widgetSize: size, lensDirection: widget.cameras[_cameraIndex].lensDirection)),
                              ],
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}