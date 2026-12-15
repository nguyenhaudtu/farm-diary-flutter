import '../models/farm_enums.dart';
import '../models/shift.dart';
import 'day.dart';

/// Một loại việc trong mục "Việc gần nhất" của trang Lịch sử.
class RecentWork {
  const RecentWork({
    required this.code,
    required this.label,
    required this.last,
    required this.daysAgo,
    required this.count30,
    required this.countSeason,
    required this.shifts,
  });

  final String code;
  final String label;

  /// Ngày làm gần nhất và số ngày tính tới hôm nay.
  final DateTime last;
  final int daysAgo;

  /// Số lần làm trong 30 ngày gần nhất và trong vụ hiện tại (null = chưa có vụ).
  final int count30;
  final int? countSeason;

  /// Các ca đã làm của loại việc này, mới nhất trước.
  final List<Shift> shifts;
}

abstract final class RecentWorkRules {
  /// Ca được tính là "đã làm": Đã làm / Đang làm / Kết thúc sớm, không ở
  /// tương lai.
  static bool counts(Shift s, DateTime today) =>
      s.status != ShiftStatus.planned && !Day.before(today, s.date);

  /// Gom ca theo mã loại việc (một ca nhiều loại việc tính cho mỗi loại),
  /// loại việc làm gần nhất đứng trước.
  static List<RecentWork> build(
    List<Shift> shifts,
    DateTime now, {
    DateTime? seasonStart,
  }) {
    final today = Day.of(now);
    final from30 = Day.add(today, -29);
    final by = <String, List<Shift>>{};
    for (final s in shifts) {
      if (!counts(s, today)) continue;
      for (final c in {...s.workCodes}) {
        (by[c] ??= []).add(s);
      }
    }
    final out = <RecentWork>[];
    for (final e in by.entries) {
      final list = [...e.value]..sort((a, b) => b.date.compareTo(a.date));
      final last = Day.of(list.first.date);
      out.add(RecentWork(
        code: e.key,
        label: WorkType.labelOf(e.key),
        last: last,
        daysAgo: today.difference(last).inDays,
        count30: list.where((s) => !Day.before(s.date, from30)).length,
        countSeason: seasonStart == null
            ? null
            : list.where((s) => !Day.before(s.date, seasonStart)).length,
        shifts: list,
      ));
    }
    out.sort((a, b) {
      final c = b.last.compareTo(a.last);
      return c != 0 ? c : a.label.compareTo(b.label);
    });
    return out;
  }

  /// Số lần làm theo tháng (mới nhất trước): ("12/2026", 3).
  static List<(DateTime, int)> byMonth(List<Shift> shifts) {
    final m = <DateTime, int>{};
    for (final s in shifts) {
      final k = DateTime(s.date.year, s.date.month);
      m[k] = (m[k] ?? 0) + 1;
    }
    final keys = m.keys.toList()..sort((a, b) => b.compareTo(a));
    return [for (final k in keys) (k, m[k]!)];
  }
}
