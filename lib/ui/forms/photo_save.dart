import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/platform/ios_web.dart';
import '../../domain/models/photo.dart';
import '../../state/db_providers.dart';
import 'form_kit.dart';
import '../../core/i18n/i18n.dart';

/// Nơi nhận ảnh khi "Tải về máy" (mặc định: bảng chia sẻ / lưu của hệ điều
/// hành). Test override bằng hàm ghi nhớ.
typedef PhotoSink = Future<void> Function(String fileName, Uint8List bytes);

final photoSinkProvider = Provider<PhotoSink>((ref) => _sharePhoto);

Future<void> _sharePhoto(String fileName, Uint8List bytes) async {
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'image/jpeg', name: fileName)],
    fileNameOverrides: [fileName],
    downloadFallbackEnabled: !iosWeb,
  ));
}

/// Tải ảnh gốc về máy (nếu ảnh gốc đã xóa khỏi bộ nhớ đệm thì dùng ảnh nhỏ).
Future<void> savePhotoToDevice(
  BuildContext context,
  WidgetRef ref,
  Photo photo,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final local = photo.localPath;
  if (local == null) {
    showToast(messenger, 'Ảnh này chưa có dữ liệu để tải.'.tr);
    return;
  }
  final repo = ref.read(imageRepositoryProvider);
  final bytes = await repo.full(local);
  final data = (bytes == null || bytes.isEmpty) ? await repo.thumb(local) : bytes;
  if (data == null || data.isEmpty) {
    showToast(messenger, 'Không đọc được ảnh.'.tr);
    return;
  }
  final name = photo.fileName.isEmpty ? 'anh_${photo.id}.jpg' : photo.fileName;
  try {
    await ref.read(photoSinkProvider)(name, data);
  } on Object catch (e) {
    showToast(messenger, 'Không tải được ảnh: {0}'.trf([e]));
  }
}
