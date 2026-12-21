import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Thrown when OS denies camera/photo permission during [ImagePickerGateway] calls.
class CameraPermissionDeniedException implements Exception {
  const CameraPermissionDeniedException([
    this.message =
        'Camera access is denied. Enable camera permission in App Settings or choose an image from Gallery.',
  ]);

  final String message;

  @override
  String toString() => message;
}

/// Thin wrapper over app-settings opening so permission-denied UI is testable.
abstract interface class AppSettingsLauncher {
  Future<bool> openAppSettings();
}

/// Default settings launcher using a safe platform channel wrapper.
class MethodChannelAppSettingsLauncher implements AppSettingsLauncher {
  static const MethodChannel _channel = MethodChannel('eklavya/app_settings');

  @override
  Future<bool> openAppSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>('openAppSettings');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// Thin wrapper over `image_picker` so controllers and tests do not depend
/// on the plugin's platform channels directly.
abstract interface class ImagePickerGateway {
  Future<XFile?> pickFromCamera();
  Future<XFile?> pickFromGallery();
}

class ImagePickerGatewayImpl implements ImagePickerGateway {
  ImagePickerGatewayImpl({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  Future<XFile?> _pick(ImageSource source) async {
    try {
      return await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 75,
      );
    } on PlatformException catch (e) {
      final code = e.code.toLowerCase();
      final msg = (e.message ?? '').toLowerCase();
      if (code.contains('denied') ||
          code.contains('permission') ||
          msg.contains('denied') ||
          msg.contains('permission')) {
        throw const CameraPermissionDeniedException();
      }
      rethrow;
    }
  }

  @override
  Future<XFile?> pickFromCamera() => _pick(ImageSource.camera);

  @override
  Future<XFile?> pickFromGallery() => _pick(ImageSource.gallery);
}
