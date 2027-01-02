import 'package:flutter/foundation.dart' show immutable;

import '../../core/format/vn_text.dart';
import '../../core/i18n/i18n.dart';
import 'photo.dart' show PhotoDates;

/// Nhãn ảnh mặt hàng: 5 nhãn có sẵn + nhãn do chủ vườn tự thêm
/// (Cài đặt → Kết nối → Hình ảnh; nhãn tự thêm dùng chính tên làm mã).
@immutable
class ImageTag {
  const ImageTag(this.code, this._label);

  final String code;
  final String _label;
  String get label => _label.tr;

  /// Nhãn gốc tiếng Việt (so khớp với dữ liệu đã lưu).
  String get rawLabel => _label;

  static const packaging = ImageTag('bao_bi', 'Bao bì');
  static const backLabel = ImageTag('nhan_sau', 'Nhãn sau');
  static const composition = ImageTag('thanh_phan', 'Thành phần');
  static const invoice = ImageTag('hoa_don', 'Hóa đơn');
  static const other = ImageTag('khac', 'Khác');

  static const values = [packaging, backLabel, composition, invoice, other];

  bool get isBuiltIn => values.contains(this);

  /// Mã lạ (nhãn tự thêm hoặc từ máy khác) giữ nguyên, không rơi về "Khác".
  static ImageTag fromCode(Object? code) {
    for (final t in values) {
      if (t.code == code) return t;
    }
    final s = '${code ?? ''}'.trim();
    return s.isEmpty ? other : ImageTag(s, s);
  }

  @override
  bool operator ==(Object other) => other is ImageTag && other.code == code;

  @override
  int get hashCode => code.hashCode;
}
/// Một ảnh trong cột `images` (JSON) của mặt hàng.
/// Giữ nguyên các khóa lạ (ví dụ của bản PWA / Drive) khi ghi lại.
class ItemImage {
  const ItemImage({
    required this.id,
    required this.name,
    required this.tag,
    required this.shotDate,
    this.local,
    this.extra = const {},
  });

  final String id;

  /// Tên file, ví dụ `lan-van-dien_bao-bi_27112026_1.jpg`.
  final String name;
  final ImageTag tag;
  /// Ngày thêm ảnh; null nếu dữ liệu cũ không ghi (không tự đặt ngày giả).
  final DateTime? shotDate;

  /// Id dữ liệu ảnh trên máy (bảng `image_blobs`).
  final String? local;
  final Map<String, Object?> extra;

  static const _known = {'id', 'name', 'tag', 'shotDate', 'local'};

  factory ItemImage.fromJson(Map<Object?, Object?> j) => ItemImage(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? ''}',
        tag: ImageTag.fromCode(j['tag']),
        shotDate: PhotoDates.parse(j['shotDate']),
        local: j['local'] as String?,
        extra: {
          for (final e in j.entries)
            if (!_known.contains(e.key)) '${e.key}': e.value,
        },
      );

  Map<String, Object?> toJson() => {
        ...extra,
        'id': id,
        'name': name,
        'tag': tag.code,
        if (shotDate case final d?) 'shotDate': _ymd(d),
        if (local != null) 'local': local,
      };

  ItemImage copyWith({String? name, ImageTag? tag}) => ItemImage(
        id: id,
        name: name ?? this.name,
        tag: tag ?? this.tag,
        shotDate: shotDate,
        local: local,
        extra: extra,
      );

  static List<ItemImage> listFrom(List<Object?> raw) => [
        for (final e in raw)
          if (e is Map) ItemImage.fromJson(e),
      ];

  static String _ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// "Lân Văn Điển" → "lan-van-dien".
  static String slug(String s) {
    final f = VnText.fold(s).replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    final t = f.replaceAll(RegExp(r'^-+|-+$'), '');
    return t.isEmpty ? 'anh' : t;
  }

  /// Tên file gợi ý: `ten-mat-hang_nhan_ddmmyyyy_n.jpg`, n = số thứ tự
  /// nhỏ nhất chưa dùng trong [taken].
  static String fileName(
    String itemName,
    ImageTag tag,
    DateTime date, {
    Iterable<String> taken = const [],
  }) {
    final d = '${date.day.toString().padLeft(2, '0')}'
        '${date.month.toString().padLeft(2, '0')}${date.year}';
    final base = '${slug(itemName)}_${slug(tag.label)}_$d';
    final used = taken.map((e) => e.toLowerCase()).toSet();
    var n = 1;
    while (used.contains('${base}_$n.jpg')) {
      n++;
    }
    return '${base}_$n.jpg';
  }

  /// Chuẩn hóa tên người dùng sửa: bỏ ký tự lạ, luôn có đuôi .jpg.
  static String cleanName(String input) {
    var s = input.trim().replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-');
    s = s.replaceAll(RegExp(r'\s+'), '-');
    if (s.toLowerCase().endsWith('.jpg')) s = s.substring(0, s.length - 4);
    if (s.isEmpty) s = 'anh';
    return '$s.jpg';
  }
}
