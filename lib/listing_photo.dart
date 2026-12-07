import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;

const maxPhotoBytes = 150 * 1024;
const _jpegPrefix = 'data:image/jpeg;base64,';

String encodeListingPhoto(Uint8List jpeg) {
  if (jpeg.isEmpty || jpeg.length > maxPhotoBytes) {
    throw const FormatException('La imagen supera el tamaño permitido');
  }
  return '$_jpegPrefix${base64Encode(jpeg)}';
}

Uint8List? decodeListingPhoto(Object? value) {
  if (value is! String ||
      !value.startsWith(_jpegPrefix) ||
      value.length > _jpegPrefix.length + (maxPhotoBytes ~/ 3) * 4) {
    return null;
  }
  try {
    final bytes = base64Decode(value.substring(_jpegPrefix.length));
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

Uint8List compressPhoto(Uint8List bytes) {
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

  for (final dimension in [1200, 900, 600, 400]) {
    final resized = pixels.width <= dimension && pixels.height <= dimension
        ? pixels
        : image.copyResize(
            pixels,
            width: pixels.width >= pixels.height ? dimension : null,
            height: pixels.height > pixels.width ? dimension : null,
            interpolation: image.Interpolation.average,
          );
    final jpeg = image.encodeJpg(resized, quality: 75);
    if (jpeg.length <= maxPhotoBytes) return jpeg;
  }
  throw const FormatException('La imagen supera el tamaño permitido');
}
