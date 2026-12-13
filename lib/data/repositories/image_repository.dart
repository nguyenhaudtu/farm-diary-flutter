import 'package:drift/drift.dart';

import '../../domain/services/image_compress.dart';
import '../local/app_database.dart';
import '../local/id_gen.dart';

class ImageCacheStats {
  const ImageCacheStats({
    required this.count,
    required this.fullBytes,
    required this.thumbBytes,
    required this.uploadedCount,
    required this.uploadedFullBytes,
  });

  final int count;
  final int fullBytes;
  final int thumbBytes;

  /// Ảnh đã đẩy lên Drive (có thể xóa ảnh gốc khỏi máy).
  final int uploadedCount;
  final int uploadedFullBytes;

  int get totalBytes => fullBytes + thumbBytes;

  static String size(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1048576).toStringAsFixed(1).replaceAll('.', ',')} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
    return '$bytes B';
  }
}

/// Dữ liệu ảnh trên máy (bảng cục bộ `image_blobs`), chạy được cả web.
class ImageRepository {
  ImageRepository(this.db, {String Function()? newId})
      : _newId = newId ?? IdGen.next;

  final AppDatabase db;
  final String Function() _newId;

  /// Lưu ảnh đã nén → id (ghi vào `local` của bản ghi ảnh).
  Future<String> put(CompressedImage c) async {
    final id = 'img_${_newId()}';
    await db.into(db.imageBlobs).insert(ImageBlobsCompanion.insert(
          id: id,
          full: c.full,
          thumb: c.thumb,
          width: c.width,
          height: c.height,
        ));
    return id;
  }

  Future<Uint8List?> thumb(String id) async {
    final q = db.selectOnly(db.imageBlobs)
      ..addColumns([db.imageBlobs.thumb])
      ..where(db.imageBlobs.id.equals(id));
    return (await q.getSingleOrNull())?.read(db.imageBlobs.thumb);
  }

  /// Dung lượng ảnh trên máy (bộ nhớ đệm ảnh).
  Future<ImageCacheStats> stats() async {
    final r = await db.customSelect(
      'SELECT COUNT(*) AS n, '
      'COALESCE(SUM(length(full)), 0) AS fb, '
      'COALESCE(SUM(length(thumb)), 0) AS tb, '
      'COALESCE(SUM(CASE WHEN uploaded_at IS NOT NULL THEN 1 ELSE 0 END), 0) AS un, '
      'COALESCE(SUM(CASE WHEN uploaded_at IS NOT NULL THEN length(full) ELSE 0 END), 0) AS ub '
      'FROM image_blobs',
      readsFrom: {db.imageBlobs},
    ).getSingle();
    return ImageCacheStats(
      count: r.read<int>('n'),
      fullBytes: r.read<int>('fb'),
      thumbBytes: r.read<int>('tb'),
      uploadedCount: r.read<int>('un'),
      uploadedFullBytes: r.read<int>('ub'),
    );
  }

  /// Xóa ảnh gốc của các ảnh ĐÃ đẩy lên Drive khỏi máy (giữ ảnh nhỏ; tải lại
  /// từ Drive khi cần). Trả về số byte giải phóng.
  Future<int> clearUploadedFull() async {
    final before = (await stats()).uploadedFullBytes;
    await db.customUpdate(
      'UPDATE image_blobs SET "full" = x\'\' '
      'WHERE uploaded_at IS NOT NULL AND length("full") > 0',
      updates: {db.imageBlobs},
      updateKind: UpdateKind.update,
    );
    return before;
  }

  /// Xóa ảnh chưa gắn vào bản ghi nào (chọn trong form rồi bỏ / hủy form).
  Future<void> discard(Iterable<String> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    await (db.delete(db.imageBlobs)..where((t) => t.id.isIn(list))).go();
  }

  Future<Uint8List?> full(String id) async {
    final q = db.selectOnly(db.imageBlobs)
      ..addColumns([db.imageBlobs.full])
      ..where(db.imageBlobs.id.equals(id));
    return (await q.getSingleOrNull())?.read(db.imageBlobs.full);
  }
}
