import 'dart:typed_data';

import '../../core/i18n/i18n.dart';

/// Mục xuất: mỗi lần xuất một mục, ra một file PDF.
enum ReportSection {
  shifts('Ca làm', 'ca-lam'),
  items('Phân thuốc', 'phan-thuoc'),
  money('Chi phí, công', 'chi-phi-cong');

  const ReportSection(this.raw, this.slug);

  /// Tên tiếng Việt (ghi trong file).
  final String raw;

  /// Phần tên file.
  final String slug;
  String get label => raw.tr;
}

/// Một dòng chọn được trong bảng Xuất dữ liệu (một ca, một mặt hàng…).
class ReportOption {
  const ReportOption(this.id, this.title, this.detail);

  final String id;
  final String title;
  final String detail;
}

/// Nội dung file PDF, chưa dàn trang. Chữ luôn bằng tiếng Việt.
class ReportDoc {
  const ReportDoc({
    required this.section,
    required this.periodLabel,
    required this.createdAt,
    required this.fileStem,
    required this.parts,
  });

  final ReportSection section;
  final String periodLabel;
  final DateTime createdAt;

  /// Tên file chưa có đuôi.
  final String fileStem;
  final List<ReportPart> parts;

  Iterable<ReportPhoto> get photos => parts.expand((p) => p.photos);
}

/// Một phần (một ca, một mặt hàng…): bắt đầu ở trang mới.
class ReportPart {
  const ReportPart({
    required this.title,
    this.subtitle = '',
    this.blocks = const [],
    this.photos = const [],
  });

  final String title;
  final String subtitle;
  final List<ReportBlock> blocks;
  final List<ReportPhoto> photos;
}

sealed class ReportBlock {
  const ReportBlock();
}

/// Các dòng "tên: giá trị"; dòng trống giá trị tự bỏ.
class ReportFacts extends ReportBlock {
  const ReportFacts(this.rows, {this.title = ''});

  final String title;
  final List<(String, String)> rows;
}

/// Bảng. Cột tên bắt đầu bằng ">" căn phải (số).
class ReportTable extends ReportBlock {
  const ReportTable(
    this.title,
    this.columns,
    this.rows, {
    this.flex = const [],
    this.total,
    this.note = '',
    this.empty = 'Không có.',
  });

  final String title;
  final List<String> columns;
  final List<List<String>> rows;

  /// Tỉ lệ bề rộng từng cột.
  final List<double> flex;
  final List<String>? total;
  final String note;
  final String empty;

  /// Một khúc dòng của bảng; khúc đầu bỏ dòng tổng, khúc sau ghi "(tiếp)".
  ReportTable slice(int from, [int? to]) => ReportTable(
        from == 0 ? title : '$title (tiếp)',
        columns,
        rows.sublist(from, to),
        flex: flex,
        total: to == null ? total : null,
        note: from == 0 ? note : '',
        empty: empty,
      );
}

class ReportText extends ReportBlock {
  const ReportText(this.title, this.text);

  final String title;
  final String text;
}

class ReportPhoto {
  const ReportPhoto({
    required this.date,
    required this.caption,
    required this.blobId,
  });

  final DateTime date;
  final String caption;

  /// Id ở `image_blobs`; null = ảnh chưa có trên máy.
  final String? blobId;
}

/// File đã dựng, sẵn sàng chia sẻ / lưu.
class ExportFile {
  const ExportFile(this.name, this.mimeType, this.bytes);

  final String name;
  final String mimeType;
  final Uint8List bytes;
}
