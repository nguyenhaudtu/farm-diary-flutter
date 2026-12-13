import '../../core/format/vn_format.dart';
import '../models/photo.dart';
import 'day.dart';
import '../../core/i18n/i18n.dart';

/// Lọc theo nguồn ảnh.
enum PhotoKindFilter {
  all('Tất cả'),
  pesticide('Phân thuốc'),
  supply('Vật tư'),
  shift('Ca làm');

  const PhotoKindFilter(this._label);
  final String _label;
  String get label => _label.tr;

  bool matches(Photo p) => switch (this) {
        PhotoKindFilter.all => true,
        PhotoKindFilter.pesticide => p.source == PhotoSource.pesticide,
        PhotoKindFilter.supply => p.source == PhotoSource.supply,
        PhotoKindFilter.shift => p.source == PhotoSource.shift,
      };
}

/// Gom nhóm khi xem.
enum PhotoGroupMode {
  day('Ngày'),
  week('Tuần'),
  month('Tháng');

  const PhotoGroupMode(this._label);
  final String _label;
  String get label => _label.tr;
}

class PhotoGroup {
  PhotoGroup(this.start, this.label);

  /// Ngày đầu của nhóm (ngày / Thứ Hai / mùng 1).
  final DateTime start;
  final String label;
  final List<Photo> photos = [];
}

abstract final class PhotoRules {
  /// Lọc theo nguồn và nhãn ([tag] rỗng = mọi nhãn).
  static List<Photo> filter(
    List<Photo> all, {
    PhotoKindFilter kind = PhotoKindFilter.all,
    String tag = '',
  }) =>
      [
        for (final p in all)
          if (kind.matches(p) && (tag.isEmpty || p.tag == tag)) p,
      ];

  /// Các nhãn đang có (theo thứ tự xuất hiện đầu tiên), bỏ rỗng.
  static List<String> tags(List<Photo> all) {
    final seen = <String>{};
    return [
      for (final p in all)
        if (p.tag.isNotEmpty && seen.add(p.tag)) p.tag,
    ];
  }

  /// Thứ tự ảnh, giống nhau trên mọi máy: ngày → giờ chụp (`ts`) → tên mặt
  /// hàng / ca → tên tệp (_1, _2…) → id. [newestFirst] đảo chiều ngày và giờ.
  static int compare(Photo a, Photo b, bool newestFirst) {
    var c = a.date.compareTo(b.date);
    if (c == 0 && a.ts != null && b.ts != null) c = a.ts!.compareTo(b.ts!);
    if (c == 0 && (a.ts == null) != (b.ts == null)) {
      c = a.ts == null ? -1 : 1; // ảnh cũ không có giờ coi như sớm hơn
    }
    if (newestFirst) c = -c;
    if (c != 0) return c;
    // Cùng thời điểm: theo tên (tăng dần) để thứ tự luôn ổn định.
    c = a.label.toLowerCase().compareTo(b.label.toLowerCase());
    if (c != 0) return c;
    c = _natural(a.fileName, b.fileName);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  /// So tên có số theo giá trị số ("_2" trước "_10").
  static int _natural(String a, String b) {
    final re = RegExp(r'\d+|\D+');
    final x = re.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
    final y = re.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
    for (var i = 0; i < x.length && i < y.length; i++) {
      final nx = int.tryParse(x[i]), ny = int.tryParse(y[i]);
      final c = nx != null && ny != null ? nx.compareTo(ny) : x[i].compareTo(y[i]);
      if (c != 0) return c;
    }
    return x.length.compareTo(y.length);
  }

  /// Gom theo Ngày / Tuần / Tháng; [newestFirst] quyết định chiều sắp xếp
  /// cả nhóm lẫn ảnh trong nhóm.
  static List<PhotoGroup> group(
    List<Photo> photos, {
    PhotoGroupMode mode = PhotoGroupMode.day,
    bool newestFirst = true,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final sorted = [...photos]..sort((a, b) => compare(a, b, newestFirst));
    final groups = <DateTime, PhotoGroup>{};
    for (final p in sorted) {
      final d = Day.of(p.date);
      final start = switch (mode) {
        PhotoGroupMode.day => d,
        PhotoGroupMode.week => VnFormat.startOfWeek(d),
        PhotoGroupMode.month => DateTime(d.year, d.month, 1),
      };
      final g = groups.putIfAbsent(
        start,
        () => PhotoGroup(
          start,
          switch (mode) {
            PhotoGroupMode.day => VnFormat.relativeDay(start, now: today),
            PhotoGroupMode.week => VnFormat.weekLabel(start, now: today),
            PhotoGroupMode.month => VnFormat.monthYear(start),
          },
        ),
      );
      g.photos.add(p);
    }
    return groups.values.toList();
  }
}
