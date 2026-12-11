import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;

const maxPhotoBytes = 150 * 1024;
const maxProofBytes = 450 * 1024;
const _jpegPrefix = 'data:image/jpeg;base64,';

String encodeListingPhoto(Uint8List jpeg) => _encodePhoto(jpeg, maxPhotoBytes);
String encodeProofPhoto(Uint8List jpeg) => _encodePhoto(jpeg, maxProofBytes);
String _encodePhoto(Uint8List jpeg, int limit) {
  if (jpeg.isEmpty || jpeg.length > limit) {
    throw const FormatException('La imagen supera el tamaño permitido');
  }
  return '$_jpegPrefix${base64Encode(jpeg)}';
}

Uint8List? decodeListingPhoto(Object? value, {int limit = maxPhotoBytes}) {
  if (value is! String ||
      !value.startsWith(_jpegPrefix) ||
      value.length > _jpegPrefix.length + (limit ~/ 3) * 4) {
    return null;
  }
  try {
    final bytes = base64Decode(value.substring(_jpegPrefix.length));
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

Uint8List compressPhoto(Uint8List bytes) =>
    _compress(bytes, maxPhotoBytes, [1200, 900, 600, 400]);
Uint8List compressProof(Uint8List bytes) =>
    _compress(bytes, maxProofBytes, [1800, 1400, 1100, 900, 700]);

Uint8List _compress(Uint8List bytes, int limit, List<int> dimensions) {
  final decoded = image.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Imagen no compatible');
  final oriented = image.bakeOrientation(decoded);
  // Copy the pixels without carrying EXIF metadata into the public image.
  final pixels = image.Image.fromBytes(
    width: oriented.width,
    height: oriented.height,
    bytes: oriented.getBytes(order: image.ChannelOrder.rgb).buffer,
    numChannels: 3,
  );

  for (final dimension in dimensions) {
    final resized = pixels.width <= dimension && pixels.height <= dimension
        ? pixels
        : image.copyResize(
            pixels,
            width: pixels.width >= pixels.height ? dimension : null,
            height: pixels.height > pixels.width ? dimension : null,
            interpolation: image.Interpolation.average,
          );
    final jpeg = image.encodeJpg(resized, quality: 75);
    if (jpeg.length <= limit) return jpeg;
  }
  throw const FormatException('La imagen supera el tamaño permitido');
}
