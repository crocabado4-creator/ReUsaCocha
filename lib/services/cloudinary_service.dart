import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Uses an unsigned upload preset; never put a Cloudinary API secret in the app.
class CloudinaryService {
  static const cloudName = String.fromEnvironment('CLOUDINARY_CLOUD_NAME');
  static const uploadPreset = String.fromEnvironment(
    'CLOUDINARY_UPLOAD_PRESET',
  );

  static bool get isConfigured =>
      cloudName.isNotEmpty && uploadPreset.isNotEmpty;

  Future<String> uploadImage(Uint8List bytes) async {
    if (!isConfigured) {
      // Development fallback for Firebase's 150 KiB document-image limit.
      return 'data:image/jpeg;base64,${base64Encode(bytes)}';
    }
    final request =
        http.MultipartRequest(
            'POST',
            Uri.https('api.cloudinary.com', '/v1_1/$cloudName/image/upload'),
          )
          ..fields['upload_preset'] = uploadPreset
          ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: 'equipo.jpg'),
          );
    final response = await request.send();
    final body = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Cloudinary rechazó la imagen (${response.statusCode}).');
    }
    final url =
        (jsonDecode(body) as Map<String, dynamic>)['secure_url'] as String?;
    if (url == null || !url.startsWith('https://res.cloudinary.com/')) {
      throw Exception('Cloudinary no devolvió una URL válida.');
    }
    return url;
  }
}
