import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import '../../data/models/user_model.dart';

abstract class FaceEvent {}

class InitializeInfras extends FaceEvent {}

// ثبت نام معمولی (مثلا از گالری - یک عکس)
class RegisterFace extends FaceEvent {
  final ImageSource source;
  final String name;
  RegisterFace(this.source, this.name);
}

// >>> رویداد جدید: شروع اسکن هوشمند (چندین عکس از دوربین) <<<
class StartScanning extends FaceEvent {
  final String name;
  StartScanning(this.name);
}

class DeleteAllFaces extends FaceEvent {}

class DeleteUser extends FaceEvent {
  final User user;
  DeleteUser(this.user);
}

class ProcessFrame extends FaceEvent {
  final CameraImage image;
  final CameraDescription camera;
  final int sensorOrientation;
  ProcessFrame(this.image, this.camera, this.sensorOrientation);
}