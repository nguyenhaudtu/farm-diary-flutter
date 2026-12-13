import '../../core/i18n/i18n.dart';
/// Nguồn của ảnh trong Thư viện.
enum PhotoSource {
  pesticide('Phân thuốc'),
  supply('Vật tư'),
  shift('Ca làm');

  const PhotoSource(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Ngày của ảnh, giống nhau trên mọi máy: `shotDate` (YYYY-MM-DD, ISO — giờ
/// UTC đổi về giờ máy — hoặc dd/mm/yyyy) → `ts` (ms) → [fallback] (ngày ca /
/// ngày sửa mặt hàng, cũng đồng bộ).
abstract final class PhotoDates {
  static (DateTime, int?) of(Map<Object?, Object?> img, DateTime fallback) {
    final ts = _ts(img['ts']);
    final raw = '${img['shotDate'] ?? ''}'.trim();
    var shot = DateTime.tryParse(raw) ?? _dmy(raw);
    if (shot != null && shot.isUtc) shot = shot.toLocal();
    final base = shot ??
        (ts != null ? DateTime.fromMillisecondsSinceEpoch(ts) : fallback);
    return (DateTime(base.year, base.month, base.day), ts);
  }

  static int? _ts(Object? v) {
    final n = switch (v) {
      num x => x,
      String s => num.tryParse(s.trim()),
      _ => null,
    };
    if (n == null || n <= 0) return null;
    // Giây → mili giây.
    return (n < 100000000000 ? n * 1000 : n).round();
  }

  static DateTime? _dmy(String s) {
    final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(s);
    if (m == null) return null;
    return DateTime(
        int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  }
}

/// Ảnh trong Thư viện. Chưa có dữ liệu ảnh thật thì hiện ô màu [colorValue].
class Photo {
  const Photo({
    required this.id,
    required this.date,
    this.ts,
    required this.label,
    required this.colorValue,
    this.localPath,
    this.shiftId,
    this.itemId,
    this.source = PhotoSource.shift,
    this.tag = '',
    this.fileName = '',
  });

  final String id;
  final DateTime date;

  /// Thời điểm chụp / thêm (ms, nếu có) để xếp các ảnh cùng ngày.
  final int? ts;

  /// Tên mặt hàng / ca (hiện ở dải nhãn dưới ảnh).
  final String label;
  final int colorValue;

  /// Id dữ liệu ảnh trên máy (`image_blobs`).
  final String? localPath;
  final String? shiftId;
  final String? itemId;
  final PhotoSource source;

  /// Nhãn ảnh (Bao bì, Nhãn sau, Thành phần, Hóa đơn, Khác); rỗng nếu không có.
  final String tag;

  /// Tên tệp gợi ý khi tải về.
  final String fileName;
}
