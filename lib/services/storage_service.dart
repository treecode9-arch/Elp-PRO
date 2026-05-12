import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show debugPrint;

class StorageUploadException implements Exception {
  final String message;
  StorageUploadException(this.message);
  @override
  String toString() => 'StorageUploadException: $message';
}

class StorageService {
  StorageService._();

  static final _storage = FirebaseStorage.instance;

  /// Upload image bytes to Firebase Storage and return the download URL.
  static Future<String> uploadImage(
    Uint8List bytes, {
    String? fileName,
  }) async {
    final raw = fileName ?? 'photo_${DateTime.now().millisecondsSinceEpoch}.jpg';
    // Strip any directory separators – web pickers may include full paths.
    final name = raw.split(RegExp(r'[/\\]')).last.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path = 'uploads/$name';

    try {
      final ref = _storage.ref().child(path);
      final metadata = SettableMetadata(
        contentType: _contentTypeFor(name),
      );
      await ref.putData(bytes, metadata);
      final url = await ref.getDownloadURL();
      debugPrint('Storage upload OK: $path -> $url');
      return url;
    } catch (e) {
      debugPrint('Storage upload failed: $e');
      throw StorageUploadException('Erreur upload: $e');
    }
  }

  static String _contentTypeFor(String name) {
    final ext = name.split('.').last.toLowerCase();
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }
}
