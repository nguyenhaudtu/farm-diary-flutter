/// Tiện ích ngày theo lịch (không giờ), an toàn với đổi giờ mùa hè.
abstract final class Day {
  static DateTime of(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime add(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);

  /// Số ngày lịch từ [a] tới [b] (b - a).
  static int diff(DateTime a, DateTime b) =>
      DateTime.utc(b.year, b.month, b.day)
          .difference(DateTime.utc(a.year, a.month, a.day))
          .inDays;

  static bool same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool before(DateTime a, DateTime b) => diff(a, b) > 0;

  static DateTime max(DateTime a, DateTime b) => before(a, b) ? b : a;
}
