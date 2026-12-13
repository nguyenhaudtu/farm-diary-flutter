import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

/// Ảnh đã nén theo quy chuẩn bản cũ:
/// - ảnh chính: JPEG cạnh dài ≤ 1280 px, chất lượng 0.78; > 400 KB → 0.65;
/// - ảnh nhỏ: cạnh dài 320 px, chất lượng 0.7.
class CompressedImage {
  const CompressedImage({
    required this.full,
    required this.thumb,
    required this.width,
    required this.height,
  });

  final Uint8List full;
  final Uint8List thumb;
  final int width;
  final int height;
}

abstract final class ImageCompress {
  static const int maxSide = 1280;
  static const int thumbSide = 320;
  static const int quality = 78;
  static const int fallbackQuality = 65;
  static const int maxBytes = 400 * 1024;
  static const int thumbQuality = 70;

  /// Nén đồng bộ (dùng trong isolate). Trả null nếu không đọc được ảnh.
  static CompressedImage? run(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    // Xoay theo EXIF (ảnh chụp dọc trên điện thoại).
    final src = img.bakeOrientation(decoded);
    final full = _fit(src, maxSide);
    var jpg = img.encodeJpg(full, quality: quality);
    if (jpg.length > maxBytes) {
      jpg = img.encodeJpg(full, quality: fallbackQuality);
    }
    final thumb = img.encodeJpg(_fit(src, thumbSide), quality: thumbQuality);
    return CompressedImage(
      full: jpg,
      thumb: thumb,
      width: full.width,
      height: full.height,
    );
  }

  /// Nén ở luồng nền (web: chạy trên luồng chính).
  static Future<CompressedImage?> runInBackground(Uint8List bytes) =>
      compute(run, bytes);

  static img.Image _fit(img.Image src, int side) {
    final long = math.max(src.width, src.height);
    if (long <= side) return src;
    return src.width >= src.height
        ? img.copyResize(src,
            width: side, interpolation: img.Interpolation.average)
        : img.copyResize(src,
            height: side, interpolation: img.Interpolation.average);
  }
}
