import '../models/farm_enums.dart';
import '../models/shift.dart';
import 'day.dart';
import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';

/// Quy tắc cho các khối ở trang Hôm nay (thuần, có test).
abstract final class TodayRules {
  /// Lời chào theo buổi.
  static String greeting(int hour) => hour < 11
      ? 'Chào buổi sáng'.tr
      : hour < 14
          ? 'Chào buổi trưa'.tr
          : hour < 18
              ? 'Chào buổi chiều'.tr
              : 'Chào buổi tối'.tr;

  /// Sau 18h khối "Mặt trời & mưa" chuyển sang ngày hôm sau.
  static DateTime sunDay(DateTime now) =>
      now.hour >= 18 ? Day.add(Day.of(now), 1) : Day.of(now);

  /// Ca dự kiến: Đang làm / Chưa làm mọi ngày + ca đã làm hôm nay.
  /// Thứ tự: Đang làm → Chưa làm (ngày gần trước) → Đã làm hôm nay.
  static List<Shift> upcoming(List<Shift> shifts, DateTime now) {
    final today = Day.of(now);
    final list = [
      for (final s in shifts)
        if (s.status.isPending ||
            (s.status == ShiftStatus.done && Day.same(s.date, today)))
          s,
    ];
    list.sort((a, b) {
      final c = a.status.sortOrder.compareTo(b.status.sortOrder);
      return c != 0 ? c : a.date.compareTo(b.date);
    });
    return list;
  }

  /// Giữ ca đầu tiên của mỗi tên (không phân biệt hoa thường), tối đa [max].
  static List<Shift> distinctByName(List<Shift> shifts, {int max = 3}) {
    final seen = <String>{};
    final out = <Shift>[];
    for (final s in shifts) {
      if (!seen.add(s.name.trim().toLowerCase())) continue;
      out.add(s);
      if (out.length >= max) break;
    }
    return out;
  }

  /// Số tên ca khác nhau (để biết còn bao nhiêu ca sau "Xem thêm").
  static int distinctCount(List<Shift> shifts) =>
      {for (final s in shifts) s.name.trim().toLowerCase()}.length;

  /// Ca nằm trong tuần của [now] (Thứ Hai → Chủ Nhật).
  static List<Shift> inWeek(List<Shift> shifts, DateTime now) {
    final start = Day.of(now).subtract(Duration(days: now.weekday - 1));
    final end = Day.add(start, 6);
    return [
      for (final s in shifts)
        if (!Day.of(s.date).isBefore(start) && !Day.of(s.date).isAfter(end)) s,
    ];
  }
}

// ============================================================ Cách ly (PHI)

/// Một lần dùng thuốc có thời gian cách ly.
class PhiRow {
  const PhiRow({
    required this.itemName,
    required this.phiDays,
    required this.shiftDate,
    required this.shiftName,
  });

  final String itemName;
  final int phiDays;
  final DateTime shiftDate;
  final String shiftName;
}

class PhiAlert {
  const PhiAlert({
    required this.itemName,
    required this.until,
    required this.daysLeft,
    required this.shiftName,
  });

  final String itemName;

  /// Ngày hết cách ly (an toàn thu hoạch từ ngày kế tiếp).
  final DateTime until;
  final int daysLeft;
  final String shiftName;
}

abstract final class Phi {
  /// Các thuốc còn đang trong thời gian cách ly tại [now]. Mỗi thuốc giữ lần
  /// dùng muộn nhất; xếp theo ngày hết cách ly gần nhất.
  static List<PhiAlert> compute(List<PhiRow> rows, DateTime now) {
    final today = Day.of(now);
    final best = <String, PhiAlert>{};
    for (final r in rows) {
      if (r.phiDays <= 0) continue;
      final used = Day.of(r.shiftDate);
      if (used.isAfter(today)) continue; // ca tương lai chưa dùng thuốc
      final until = Day.add(used, r.phiDays);
      final left = Day.diff(today, until);
      if (left < 0) continue;
      final old = best[r.itemName];
      if (old == null || until.isAfter(old.until)) {
        best[r.itemName] = PhiAlert(
          itemName: r.itemName,
          until: until,
          daysLeft: left,
          shiftName: r.shiftName,
        );
      }
    }
    return best.values.toList()..sort((a, b) => a.until.compareTo(b.until));
  }
}

// ================================================================== Tưới

class WaterAdvice {
  const WaterAdvice({
    required this.stage,
    required this.intervalDays,
    required this.lastWater,
    required this.dueIn,
    required this.rainHold,
    required this.rainMm,
    this.minutes = Watering.fallbackMinutes,
  });

  final GrowthStage? stage;
  final int intervalDays;

  /// Số phút tưới đặt sẵn cho giai đoạn này.
  final int minutes;
  final DateTime? lastWater;

  /// Số ngày tới hạn tưới; âm = quá hạn; null = chưa từng tưới.
  final int? dueIn;

  /// Có mưa đủ lớn → nên hoãn tưới.
  final bool rainHold;
  final double rainMm;

  /// Đến lúc nhắc: từ trước hạn 1 ngày. Chưa từng ghi ca tưới thì không nhắc.
  bool get shouldRemind => dueIn != null && dueIn! <= 1;

  /// Tên dòng nhắc, vd "Tưới 40p".
  String get title => '{0} {1}p'.trf([WorkType.tuoi.label, minutes]);

  /// Hạn ngắn gọn ở cuối dòng nhắc.
  String get dueLabel {
    final d = dueIn ?? 0;
    if (d < 0) return 'Quá hạn {0} ngày'.trf([-d]);
    return d == 0 ? 'Hôm nay'.tr : 'Ngày mai'.tr;
  }

  /// Dòng phụ của dòng nhắc.
  String get detail => rainHold
      ? 'Có mưa {0} mm, có thể hoãn tưới'.trf([rainMm.round()])
      : [
          'Nhắc tưới'.tr,
          if (lastWater != null)
            'lần trước {0}'.trf([VnFormat.dayMonth(lastWater!)]),
        ].join(' · ');

  /// Dòng chính.
  String get headline {
    if (rainHold) return 'Có mưa {0} mm — có thể hoãn tưới'.trf([rainMm.round()]);
    final d = dueIn;
    if (d == null) return 'Chưa có ca tưới nào'.tr;
    if (d < 0) return 'Quá hạn tưới {0} ngày'.trf([-d]);
    if (d == 0) return 'Hôm nay đến hạn tưới'.tr;
    return 'Còn {0} ngày đến hạn tưới'.trf([d]);
  }
}

abstract final class Watering {
  /// Mưa từ ngưỡng này (mm/ngày) coi như đủ nước.
  static const rainHoldMm = 10.0;

  /// Số phút tưới khi chưa đặt và chưa có ca tưới nào.
  static const fallbackMinutes = 30;

  /// Số phút của ca tưới gần nhất có ghi phút (không tính ca Chưa làm).
  static int defaultMinutes(List<Shift> shifts) {
    Shift? best;
    for (final s in shifts) {
      if (s.status == ShiftStatus.planned ||
          (s.waterMin ?? 0) <= 0 ||
          !s.workCodes.contains(WorkType.tuoi.code)) {
        continue;
      }
      if (best == null || s.date.isAfter(best.date)) best = s;
    }
    return best?.waterMin ?? fallbackMinutes;
  }

  /// Đã có ca Tưới Chưa làm / Đang làm trong lịch (không cần nhắc nữa).
  static bool hasPending(List<Shift> shifts) => shifts.any((s) =>
      s.status.isPending && s.workCodes.contains(WorkType.tuoi.code));

  /// Chu kỳ tưới mặc định theo giai đoạn (ngày), có thể đổi ở Cài đặt vườn
  /// (`garden.waterDays.<mã giai đoạn>`).
  static int defaultInterval(GrowthStage? s) => switch (s) {
        GrowthStage.phucHoi => 3,
        GrowthStage.tichTru => 5,
        GrowthStage.nuoiBong => 4,
        GrowthStage.nuoiTrai => 2,
        GrowthStage.vaoCom => 3,
        GrowthStage.thuHoach => 4,
        null => 3,
      };

  static WaterAdvice advise({
    required GrowthStage? stage,
    required DateTime now,
    DateTime? lastWater,
    double rainMm = 0,
    int? intervalOverride,
    int minutes = fallbackMinutes,
  }) {
    final interval = intervalOverride ?? defaultInterval(stage);
    int? due;
    if (lastWater != null) {
      final next = Day.add(Day.of(lastWater), interval);
      due = Day.diff(Day.of(now), next);
    }
    return WaterAdvice(
      stage: stage,
      intervalDays: interval,
      lastWater: lastWater,
      dueIn: due,
      rainHold: rainMm >= rainHoldMm,
      rainMm: rainMm,
      minutes: minutes,
    );
  }

  /// Ngày tưới gần nhất (ca tưới đã làm, không ở tương lai).
  static DateTime? lastWatering(List<Shift> shifts, DateTime now) {
    DateTime? best;
    final today = Day.of(now);
    for (final s in shifts) {
      if (s.status != ShiftStatus.done && s.status != ShiftStatus.inProgress) {
        continue;
      }
      // Chỉ loại việc "Tưới" (mã `tuoi`); "Tưới phân" là bón phân, không
      // tính là một lần tưới nước.
      if (!s.workCodes.contains(WorkType.tuoi.code)) continue;
      final d = Day.of(s.date);
      if (d.isAfter(today)) continue;
      if (best == null || d.isAfter(best)) best = d;
    }
    return best;
  }
}

// ============================================================= Chu kỳ ra hoa

class CycleInfo {
  const CycleInfo({
    required this.plotName,
    this.bloomStart,
    this.pollination,
  });

  final String plotName;
  final DateTime? bloomStart;
  final DateTime? pollination;
}

class CycleStatus {
  const CycleStatus({
    required this.plotName,
    this.daysSinceBloom,
    this.fruitAge,
    this.harvestFrom,
    this.harvestTo,
  });

  final String plotName;
  final int? daysSinceBloom;

  /// Tuổi trái (ngày từ xổ nhụy).
  final int? fruitAge;
  final DateTime? harvestFrom;
  final DateTime? harvestTo;

  /// 0…1 tới mốc thu hoạch muộn nhất (120 ngày).
  double get progress => fruitAge == null
      ? 0
      : (fruitAge! / CycleRules.harvestToDays).clamp(0.0, 1.0);

  bool get inHarvestWindow =>
      fruitAge != null && fruitAge! >= CycleRules.harvestFromDays;
}

abstract final class CycleRules {
  static const harvestFromDays = 105;
  static const harvestToDays = 120;

  /// Chu kỳ gần nhất theo ngày làm bông (bỏ chu kỳ không có mốc nào).
  static CycleStatus? current(List<CycleInfo> cycles, DateTime now) {
    final list = [
      for (final c in cycles)
        if (c.bloomStart != null || c.pollination != null) c,
    ];
    if (list.isEmpty) return null;
    DateTime key(CycleInfo c) => c.bloomStart ?? c.pollination!;
    list.sort((a, b) => key(b).compareTo(key(a)));
    final c = list.first;
    final today = Day.of(now);
    final p = c.pollination == null ? null : Day.of(c.pollination!);
    return CycleStatus(
      plotName: c.plotName,
      daysSinceBloom:
          c.bloomStart == null ? null : Day.diff(Day.of(c.bloomStart!), today),
      fruitAge: p == null ? null : Day.diff(p, today),
      harvestFrom: p == null ? null : Day.add(p, harvestFromDays),
      harvestTo: p == null ? null : Day.add(p, harvestToDays),
    );
  }
}
