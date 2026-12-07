import 'package:image_picker/image_picker.dart';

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

  @override
  Future<XFile?> pickFromCamera() =>
      _picker.pickImage(source: ImageSource.camera, imageQuality: 85);

  @override
  Future<XFile?> pickFromGallery() =>
      _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
}
