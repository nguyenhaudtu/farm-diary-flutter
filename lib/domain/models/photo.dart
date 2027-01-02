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

/// Ngày của ảnh, giống nhau trên mọi máy. Ảnh ca theo ngày ca; ảnh phân thuốc /
/// vật tư theo phiếu nhập ([ofItem]).
abstract final class PhotoDates {
  /// Ngày thêm ảnh ghi trong ảnh: `shotDate` (YYYY-MM-DD, ISO — giờ UTC đổi về
  /// giờ máy — hoặc dd/mm/yyyy) → `ts` (ms); không có thì null.
  static DateTime? added(Map<Object?, Object?> img) {
    final ts = PhotoDates.ts(img['ts']);
    final d = parse(img['shotDate']) ??
        (ts == null ? null : DateTime.fromMillisecondsSinceEpoch(ts));
    return d == null ? null : DateTime(d.year, d.month, d.day);
  }

  /// Ngày của ảnh mặt hàng: phiếu nhập gần nhất trước hoặc đúng ngày thêm ảnh
  /// ([added]); không rõ ngày thêm, hoặc thêm trước mọi phiếu, thì phiếu đầu
  /// tiên; chưa có phiếu nhập thì ngày thêm ảnh, cuối cùng mới tới [fallback].
  static DateTime ofItem(
      DateTime? added, Iterable<DateTime> receipts, DateTime fallback) {
    DateTime? first, near;
    for (final r in receipts) {
      final d = DateTime(r.year, r.month, r.day);
      if (first == null || d.isBefore(first)) first = d;
      if (added != null &&
          !d.isAfter(added) &&
          (near == null || d.isAfter(near))) {
        near = d;
      }
    }
    final d = near ?? first ?? added ?? fallback;
    return DateTime(d.year, d.month, d.day);
  }

  /// Đọc `shotDate`. Năm 2000 trở về trước là ngày giả do bản cũ ghi khi ảnh
  /// thiếu ngày: coi như không có.
  static DateTime? parse(Object? v) {
    final raw = '${v ?? ''}'.trim();
    var d = DateTime.tryParse(raw) ?? _dmy(raw);
    if (d != null && d.isUtc) d = d.toLocal();
    return d == null || d.year <= 2000 ? null : d;
  }

  static int? ts(Object? v) {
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
