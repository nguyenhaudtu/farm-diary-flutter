import '../models/farm_enums.dart';
import '../models/shift.dart';
import 'day.dart';
import '../../core/i18n/i18n.dart';

/// Phần lõi của một ca dùng cho quy tắc trạng thái (thuần, không phụ thuộc DB).
/// Mỗi ca = MỘT ngày (bản PWA 121+).
class ShiftState {
  ShiftState({
    required this.id,
    required DateTime date,
    required this.status,
    this.series,
  }) : date = Day.of(date);

  final String id;
  final DateTime date;
  final ShiftStatus status;
  final ShiftSeries? series;

  ShiftState copyWith({DateTime? date, ShiftStatus? status}) => ShiftState(
        id: id,
        date: date ?? this.date,
        status: status ?? this.status,
        series: series,
      );

  @override
  String toString() =>
      'ShiftState($id ${date.toIso8601String().substring(0, 10)} '
      '${status.name}${series == null ? '' : ' ${series!.i}/${series!.n}'})';
}

/// Thao tác cần áp dụng xuống DB.
sealed class ShiftOp {
  const ShiftOp();
}

/// Ghi ngày / trạng thái mới của ca có sẵn.
class UpdateShiftOp extends ShiftOp {
  const UpdateShiftOp(this.next);
  final ShiftState next;

  @override
  String toString() => 'Update($next)';
}

/// Bỏ ca (ca chưa làm phía sau khi Kết thúc sớm).
class RemoveShiftOp extends ShiftOp {
  const RemoveShiftOp(this.id);
  final String id;

  @override
  String toString() => 'Remove($id)';
}

class ShiftRuleException implements Exception {
  const ShiftRuleException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Quy tắc nghiệp vụ ca làm — giữ đúng bản PWA (ca.js v121+).
abstract final class ShiftRules {
  /// Giờ chốt cuối ngày.
  static const int closingHour = 23;

  /// Sau giờ này, ca mới mặc định là ngày mai.
  static const int nextDayHour = 21;

  /// Ca dài ngày tối đa (bản PWA).
  static const int maxSeriesDays = 60;

  // ------------------------------------------------------------ Kho

  /// Ca có được tính trừ kho không: khác Chưa làm, và không phải ca thứ 2+
  /// chỉ "dùng phần còn lại" mà không pha thêm.
  static bool deductsStock(ShiftState s) =>
      s.status != ShiftStatus.planned && (s.series?.deductsStock ?? true);

  // ------------------------------------------------------------ Ngày mặc định

  /// Ngày gợi ý cho ca mới: đang xem ngày khác hôm nay ở Nhật ký → ngày đó;
  /// sau 21h → ngày mai; còn lại → hôm nay.
  static DateTime defaultNewShiftDate({
    required DateTime now,
    DateTime? diarySelectedDay,
  }) {
    final today = Day.of(now);
    if (diarySelectedDay != null && !Day.same(diarySelectedDay, today)) {
      return Day.of(diarySelectedDay);
    }
    return now.hour >= nextDayHour ? Day.add(today, 1) : today;
  }

  /// Trạng thái hợp lệ khi lưu: ca ở tương lai luôn Chưa làm.
  static ShiftStatus normalizeStatus(
    DateTime date,
    ShiftStatus status,
    DateTime today,
  ) =>
      Day.before(Day.of(today), Day.of(date)) ? ShiftStatus.planned : status;

  // ------------------------------------------------------------ Tạo chuỗi

  /// Ngày + trạng thái từng ca khi tạo ca dài [n] ngày từ [start].
  /// - Ca tương lai: Chưa làm.
  /// - Ca đã qua: Đã làm (trừ khi tạo ở trạng thái Chưa làm).
  /// - Ca hôm nay: theo trạng thái chọn.
  static List<(DateTime, ShiftStatus)> seriesPlan({
    required DateTime start,
    required int n,
    required ShiftStatus status,
    required DateTime today,
  }) {
    if (n < 1 || n > maxSeriesDays) {
      throw const ShiftRuleException('Số ngày từ 1 đến $maxSeriesDays.');
    }
    final t = Day.of(today);
    return [
      for (var i = 0; i < n; i++)
        (() {
          final d = Day.add(Day.of(start), i);
          if (Day.before(t, d)) return (d, ShiftStatus.planned);
          if (Day.before(d, t) && status != ShiftStatus.planned) {
            return (d, ShiftStatus.done);
          }
          return (d, status == ShiftStatus.endedEarly ? ShiftStatus.done : status);
        })(),
    ];
  }

  // ------------------------------------------------------------ Trạng thái

  /// Đổi trạng thái ca. [members] = các ca cùng chuỗi (để Kết thúc sớm bỏ
  /// các ca Chưa làm phía sau).
  static List<ShiftOp> setStatus(
    ShiftState s,
    ShiftStatus status,
    DateTime today, {
    Iterable<ShiftState> members = const [],
  }) {
    if (status != ShiftStatus.planned && Day.before(Day.of(today), s.date)) {
      throw const ShiftRuleException('Ca ở tương lai luôn là Chưa làm.');
    }
    if (status != ShiftStatus.endedEarly) {
      return [UpdateShiftOp(s.copyWith(status: status))];
    }
    final ser = s.series;
    if (ser == null || !ser.isChain || ser.isLast) {
      throw ShiftRuleException(
          'Chỉ ca dài ngày (chưa phải ca cuối) mới Kết thúc sớm.'.tr);
    }
    return [
      UpdateShiftOp(s.copyWith(status: ShiftStatus.endedEarly)),
      for (final m in members)
        if (m.id != s.id &&
            m.series?.id == ser.id &&
            (m.series?.i ?? 0) > ser.i &&
            m.status == ShiftStatus.planned)
          RemoveShiftOp(m.id),
    ];
  }

  /// Ca dự kiến quá hạn → "Hoàn thành vào ngày…" (bản 89).
  static UpdateShiftOp completeOn(ShiftState s, DateTime day, DateTime today) {
    final d = Day.of(day);
    if (Day.before(Day.of(today), d)) {
      throw const ShiftRuleException('Không thể hoàn thành ở ngày tương lai.');
    }
    return UpdateShiftOp(s.copyWith(date: d, status: ShiftStatus.done));
  }

  /// "Chưa làm hôm nay" (slipShift bản PWA): dời ca này và các ca Chưa làm
  /// phía sau trong chuỗi thêm 1 ngày (ca đã quá hạn → sang ngày mai).
  /// Ca đang làm về Chưa làm (hoàn kho).
  static List<ShiftOp> slip(
    ShiftState s,
    DateTime today, {
    Iterable<ShiftState> members = const [],
  }) {
    final t = Day.of(today);
    final target = Day.before(s.date, t) ? Day.add(t, 1) : Day.add(s.date, 1);
    return moveTo(s, target, members: members);
  }

  /// Dời ca (và các ca Chưa làm phía sau trong chuỗi, cùng số ngày) sang
  /// [target]. Dùng cho "Dời sang hôm nay" của ca quá hạn.
  static List<ShiftOp> moveTo(
    ShiftState s,
    DateTime target, {
    Iterable<ShiftState> members = const [],
  }) {
    final k = Day.diff(s.date, Day.of(target));
    final ser = s.series;
    final group = ser == null
        ? [s]
        : [
            s,
            for (final m in members)
              if (m.id != s.id &&
                  m.series?.id == ser.id &&
                  (m.series?.i ?? 0) > ser.i &&
                  m.status == ShiftStatus.planned)
                m,
          ];
    return [
      for (final m in group)
        UpdateShiftOp(ShiftState(
          id: m.id,
          date: Day.add(m.date, k),
          status: ShiftStatus.planned,
          series: m.series,
        )),
    ];
  }

  // ------------------------------------------------------------ Mốc 23h

  /// Ngày cuối cùng đã "khép sổ" tại thời điểm [now]: sau 23h là hôm nay,
  /// trước 23h là hôm qua.
  static DateTime lastClosedDay(DateTime now) => now.hour >= closingHour
      ? Day.of(now)
      : Day.add(Day.of(now), -1);

  /// Chốt cuối ngày (dayRoll bản PWA). [shifts]: các ca Chưa làm / Đang làm.
  ///
  /// 1. Luôn chạy: ca TƯƠNG LAI lỡ ở Đang làm → Chưa làm (repository hoàn kho).
  /// 2. Khi [closeDay] (đã qua mốc 23h chưa chốt), với D = [lastClosedDay],
  ///    xét các ca theo ngày tăng dần:
  ///    - Đang làm có ngày ≤ D → Đã làm.
  ///    - Chưa làm có ngày ≤ D → dời sang D+1, KÉO THEO các ca Chưa làm phía
  ///      sau trong cùng chuỗi (cùng số ngày dời). Mỗi ca chỉ dời một lần.
  static RolloverResult rollover({
    required Iterable<ShiftState> shifts,
    required DateTime now,
    bool closeDay = true,
  }) {
    final today = Day.of(now);
    final closed = lastClosedDay(now);
    final next = Day.add(closed, 1);

    // Trạng thái đang tính (id → ca) + ca nào đã đổi.
    final cur = <String, ShiftState>{
      for (final s in shifts)
        if (s.status.isPending) s.id: s,
    };
    final changed = <String>{};

    for (final s in cur.values.toList()) {
      if (s.status == ShiftStatus.inProgress && Day.before(today, s.date)) {
        cur[s.id] = s.copyWith(status: ShiftStatus.planned);
        changed.add(s.id);
      }
    }

    if (closeDay) {
      final order = cur.values.toList()
        ..sort((a, b) {
          final c = a.date.compareTo(b.date);
          return c != 0 ? c : (a.series?.i ?? 0).compareTo(b.series?.i ?? 0);
        });
      final moved = <String>{};
      for (final o in order) {
        final s = cur[o.id]!;
        if (moved.contains(s.id) || Day.before(closed, s.date)) continue;
        if (s.status == ShiftStatus.inProgress) {
          cur[s.id] = s.copyWith(status: ShiftStatus.done);
          changed.add(s.id);
          continue;
        }
        final k = Day.diff(s.date, next);
        final ser = s.series;
        final group = ser == null
            ? [s]
            : [
                for (final m in cur.values)
                  if (m.series?.id == ser.id &&
                      (m.series?.i ?? 0) >= ser.i &&
                      m.status == ShiftStatus.planned &&
                      !moved.contains(m.id))
                    m,
              ];
        for (final m in group) {
          cur[m.id] = m.copyWith(date: Day.add(m.date, k));
          moved.add(m.id);
          changed.add(m.id);
        }
      }
    }

    return RolloverResult(
      [for (final id in changed) UpdateShiftOp(cur[id]!)],
      closed,
    );
  }

  // ------------------------------------------------------------ Giai đoạn

  /// Gợi ý giai đoạn: trái ≥120 ngày từ xổ nhụy → Thu hoạch; còn lại theo
  /// tháng thứ N của vụ (1–2, 3–4, 5–7, 8–10, 11+).
  static GrowthStage suggestStage({
    required DateTime day,
    DateTime? seasonStart,
    DateTime? pollinationDate,
  }) {
    if (pollinationDate != null && Day.diff(pollinationDate, day) >= 120) {
      return GrowthStage.thuHoach;
    }
    if (seasonStart == null) return GrowthStage.phucHoi;
    final month = (day.year - seasonStart.year) * 12 +
        (day.month - seasonStart.month) +
        (day.day >= seasonStart.day ? 1 : 0);
    return switch (month) {
      <= 2 => GrowthStage.phucHoi,
      <= 4 => GrowthStage.tichTru,
      <= 7 => GrowthStage.nuoiBong,
      <= 10 => GrowthStage.nuoiTrai,
      _ => GrowthStage.vaoCom,
    };
  }
}

/// Kết quả chốt cuối ngày.
class RolloverResult {
  const RolloverResult(this.ops, this.processedThrough);

  final List<ShiftOp> ops;

  /// Lưu lại làm mốc đã chốt cho lần sau.
  final DateTime processedThrough;
}
