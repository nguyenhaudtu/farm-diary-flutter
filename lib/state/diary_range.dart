import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/services/money_rules.dart' show DateSpan;
import '../domain/models/shift.dart';
import '../domain/services/day.dart';

/// Trạng thái ca hiện ở Nhật ký › Ca làm (Đã làm gồm cả Kết thúc sớm).
/// Mặc định bật cả ba, danh sách chia thành từng mục.
class ShiftStatusFilter extends Notifier<Set<ShiftStatus>> {
  @override
  Set<ShiftStatus> build() =>
      {ShiftStatus.planned, ShiftStatus.inProgress, ShiftStatus.done};

  void setOnly(Set<ShiftStatus> v) {
    if (v.isNotEmpty) state = {...v};
  }

  void toggle(ShiftStatus s) {
    final next = {...state};
    if (!next.remove(s)) next.add(s);
    // Luôn giữ ít nhất một trạng thái.
    if (next.isNotEmpty) state = next;
  }
}

final shiftStatusFilterProvider =
    NotifierProvider<ShiftStatusFilter, Set<ShiftStatus>>(ShiftStatusFilter.new);

/// Ca có trạng thái thuộc [statuses] (Đã làm tính cả Kết thúc sớm) trong [span].
List<Shift> shiftsInSpan(
        List<Shift> shifts, DateSpan span, Set<ShiftStatus> statuses) =>
    [
      for (final s in shifts)
        if ((statuses.contains(s.status) ||
                (s.status == ShiftStatus.endedEarly &&
                    statuses.contains(ShiftStatus.done))) &&
            span.contains(s.date))
          s,
    ];

/// Ca Chưa làm đã qua ngày (mọi kỳ), cũ nhất trước.
List<Shift> overdueShifts(List<Shift> shifts, DateTime now) {
  final today = Day.of(now);
  return [
    for (final s in shifts)
      if (s.status == ShiftStatus.planned && Day.before(s.date, today)) s,
  ]..sort((a, b) => a.date.compareTo(b.date));
}

/// Chia ca thành mục theo thứ tự Chưa làm → Đang làm → Đã làm (gồm Kết thúc
/// sớm), bỏ mục trống. Việc chờ: ngày gần nhất phải làm trước; đã làm: mới trước.
Map<ShiftStatus, List<Shift>> groupByStatus(List<Shift> shifts) {
  final out = <ShiftStatus, List<Shift>>{
    ShiftStatus.planned: [],
    ShiftStatus.inProgress: [],
    ShiftStatus.done: [],
  };
  for (final s in shifts) {
    out[s.status == ShiftStatus.endedEarly ? ShiftStatus.done : s.status]!
        .add(s);
  }
  for (final e in out.entries) {
    e.value.sort((a, b) => e.key == ShiftStatus.done
        ? b.date.compareTo(a.date)
        : a.date.compareTo(b.date));
  }
  return out..removeWhere((_, v) => v.isEmpty);
}

/// Thống kê công việc của các ca đã làm.
class WorkStats {
  const WorkStats({
    required this.byType,
    required this.waterCount,
    required this.waterMinutes,
  });

  /// Mã loại việc → số lần (một ca nhiều loại việc tính cho từng loại).
  final Map<String, int> byType;

  /// Số lần tưới có ghi số phút, và tổng phút.
  final int waterCount;
  final int waterMinutes;

  double get waterAvg => waterCount == 0 ? 0 : waterMinutes / waterCount;

  static WorkStats of(List<Shift> done) {
    final by = <String, int>{};
    var wc = 0, wm = 0;
    for (final s in done) {
      for (final c in s.workCodes.toSet()) {
        by[c] = (by[c] ?? 0) + 1;
      }
      if (s.workCodes.contains('tuoi') && (s.waterMin ?? 0) > 0) {
        wc++;
        wm += s.waterMin!;
      }
    }
    return WorkStats(byType: by, waterCount: wc, waterMinutes: wm);
  }
}



