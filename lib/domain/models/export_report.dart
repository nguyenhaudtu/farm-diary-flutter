import 'dart:typed_data';

/// Kiểu dữ liệu một cột của báo cáo xuất ra.
enum ExportType {
  text,

  /// Tiền (đồng, số nguyên).
  money,

  /// Số lượng (có thể lẻ).
  number,
  date,
}

class ExportColumn {
  const ExportColumn(this.name, [this.type = ExportType.text]);

  final String name;
  final ExportType type;
}

/// Một bảng: một trang tính ở Excel, một mục ở Markdown.
/// Ô nhận String, num, DateTime hoặc null, đúng kiểu của cột.
class ExportSheet {
  const ExportSheet({
    required this.name,
    required this.columns,
    required this.rows,
    this.note = '',
  });

  final String name;
  final String note;
  final List<ExportColumn> columns;
  final List<List<Object?>> rows;
}

/// Một ảnh trong báo cáo. [code] (A001…) ghi dưới ảnh ở file PDF và ở bảng Ảnh.
class ExportPhoto {
  const ExportPhoto({
    required this.code,
    required this.date,
    required this.caption,
    required this.blobId,
  });

  final String code;
  final DateTime date;
  final String caption;

  /// Id ở `image_blobs`; null = ảnh chưa có trên máy.
  final String? blobId;
}

class ExportReport {
  const ExportReport({
    required this.periodLabel,
    required this.from,
    required this.to,
    required this.createdAt,
    required this.fileStem,
    required this.sheets,
    this.photos = const [],
    this.anonymous = false,
  });

  final String periodLabel;

  /// null = không giới hạn (Tất cả).
  final DateTime? from;

  /// null = đến nay (Tất cả, vụ chưa kết thúc).
  final DateTime? to;
  final DateTime createdAt;

  /// Tên file chưa có đuôi.
  final String fileStem;
  final List<ExportSheet> sheets;
  final List<ExportPhoto> photos;
  final bool anonymous;
}

/// File đã dựng, sẵn sàng chia sẻ / lưu.
class ExportFile {
  const ExportFile(this.name, this.mimeType, this.bytes);

  final String name;
  final String mimeType;
  final Uint8List bytes;
}
