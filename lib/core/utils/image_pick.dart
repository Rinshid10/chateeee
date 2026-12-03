import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

class PickedImage {
  const PickedImage({
    required this.bytes,
    required this.extension,
    required this.contentType,
  });

  final Uint8List bytes;
  final String extension;
  final String contentType;
}

/// Lets the user choose a photo from their gallery. Returns null if they
/// cancel. Images are downscaled so uploads stay small.
Future<PickedImage?> pickImageFromGallery({double maxSide = 1600}) async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: maxSide,
    maxHeight: maxSide,
    imageQuality: 85,
  );
  if (file == null) return null;

  final name = file.name.toLowerCase();
  final dot = name.lastIndexOf('.');
  var extension = dot >= 0 ? name.substring(dot + 1) : 'jpg';
  if (!const {'jpg', 'jpeg', 'png', 'webp', 'gif'}.contains(extension)) {
    extension = 'jpg';
  }

  return PickedImage(
    bytes: await file.readAsBytes(),
    extension: extension,
    contentType:
        file.mimeType ?? 'image/${extension == 'jpg' ? 'jpeg' : extension}',
  );
}
