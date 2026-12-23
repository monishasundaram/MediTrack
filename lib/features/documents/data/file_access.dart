import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/document.dart';

/// Everything that touches the phone's files and camera, so screens can be
/// tested without plugins.
abstract interface class FileAccess {
  Future<PickedDocument?> pickFile();
  Future<PickedDocument?> takePhoto();

  /// Opens the system "Save as" dialog. False if the user cancelled.
  Future<bool> saveCopy(String fileName, Uint8List bytes);
}

class DeviceFileAccess implements FileAccess {
  @override
  Future<PickedDocument?> pickFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    if (file == null) return null;
    return PickedDocument(name: file.name, bytes: await file.readAsBytes());
  }

  @override
  Future<PickedDocument?> takePhoto() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 85,
    );
    if (photo == null) return null;
    final ext = photo.name.split('.').last.toLowerCase();
    return PickedDocument(
      name: allowedExtensions.contains(ext) ? photo.name : 'photo.jpg',
      bytes: await photo.readAsBytes(),
    );
  }

  @override
  Future<bool> saveCopy(String fileName, Uint8List bytes) async =>
      await FilePicker.saveFile(fileName: fileName, bytes: bytes) != null;
}
