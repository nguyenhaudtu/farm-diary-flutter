import '../../core/i18n/i18n.dart';
import '../models/farm_enums.dart';
import '../models/money_entry.dart';
import '../models/shift.dart';
import 'day.dart';
import 'money_rules.dart';

/// Một dòng xếp hạng: nhãn, số lần / số lượng, tiền.
class RecapLine {
  const RecapLine(this.label,
      {this.key = '', this.count = 0, this.qty = 0, this.unit = '', this.amount = 0});

  final String label;

  /// Mã (loại việc / mặt hàng) để mở danh sách tương ứng.
  final String key;
  final int count;
  final double qty;
  final String unit;
  final int amount;
}

/// Thời tiết một ngày (bảng `weather_daily`).
class RecapWeatherDay {
  const RecapWeatherDay(this.date, {this.tmin, this.tmax, this.rain});

  final DateTime date;
  final double? tmin;
  final double? tmax;
  final double? rain;
}

/// Các mục của trang Tổng kết (bật / tắt được).
enum RecapSection {
  overview('Tổng quan'),
  work('Việc đã làm'),
  materials('Phân thuốc đã dùng'),
  cost('Tổng chi'),
  labor('Công làm'),
  weather('Thời tiết'),
  harvest('Thu hoạch'),
  photos('Hình ảnh');

  const RecapSection(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Tổng hợp dữ liệu Việc (ca làm) + Tổng chi (tiền) của một kỳ.
class Recap {
  const Recap({
    required this.span,
    required this.prev,
    required this.shiftCount,
    required this.workDays,
    required this.planned,
    required this.waterMin,
    required this.topWork,
    required this.materials,
    required this.drug,
    required this.supply,
    required this.labor,
    required this.other,
    required this.prevTotal,
    required this.laborUnits,
    required this.workers,
    required this.rain,
    required this.rainyDays,
    required this.tmin,
    required this.tmax,
    required this.harvestKg,
    required this.revenue,
    required this.photos,
  });

  final DateSpan span;

  /// Kỳ trước để so sánh (null: không có, vd. vụ đầu tiên).
  final DateSpan? prev;

  /// Ca đã làm / đang làm / kết thúc sớm trong kỳ.
  final int shiftCount;

  /// Số ngày có ca đã làm.
  final int workDays;

  /// Ca Chưa làm còn lại trong kỳ.
  final int planned;
  final int waterMin;

  /// Loại việc: số ca, nhiều nhất trước.
  final List<RecapLine> topWork;

  /// Phân thuốc / vật tư đã dùng theo ca: lượng + tiền, tiền lớn trước.
  final List<RecapLine> materials;

  final int drug;
  final int supply;
  final int labor;
  final int other;
  int get total => drug + supply + labor + other;

  /// Tổng chi kỳ trước (cùng cách tính; 0 khi không có kỳ trước).
  final int prevTotal;

  /// % tăng (+) / giảm (-) so với kỳ trước; null khi kỳ trước không có chi.
  int? get changePct =>
      prevTotal <= 0 ? null : ((total - prevTotal) * 100 / prevTotal).round();

  final double laborUnits;

  /// Người làm: số công + tiền, tiền lớn trước.
  final List<RecapLine> workers;

  final double rain;
  final int rainyDays;
  final double? tmin;
  final double? tmax;

  final double harvestKg;
  final int revenue;
  final int photos;

  bool get isEmpty =>
      shiftCount == 0 && planned == 0 && total == 0 && harvestKg == 0 && photos == 0;

  /// [costFacts]: khoản chi theo cách tính đang chọn (Đã mua / Đã dùng);
  /// [usedFacts]: khoản chi theo ca (lượng phân thuốc thực dùng).
  static Recap build({
    required DateSpan span,
    DateSpan? prev,
    required List<Shift> shifts,
    required List<CostFact> costFacts,
    required List<CostFact> usedFacts,
    required List<ExpenseEntry> expenses,
    List<RecapWeatherDay> weather = const [],
    List<HarvestBatchView> harvest = const [],
    List<DateTime> photoDates = const [],
  }) {
    final worked = [
      for (final s in shifts)
        if (span.contains(s.date) && s.status != ShiftStatus.planned) s,
    ];
    final planned = shifts
        .where((s) => span.contains(s.date) && s.status == ShiftStatus.planned)
        .length;

    final work = <String, int>{};
    var water = 0;
    for (final s in worked) {
      for (final c in s.workCodes.toSet()) {
        work[c] = (work[c] ?? 0) + 1;
      }
      water += s.waterMin ?? 0;
    }
    final topWork = [
      for (final e in work.entries) RecapLine(WorkType.labelOf(e.key), key: e.key, count: e.value),
    ]..sort((a, b) => b.count.compareTo(a.count));

    final mats = <String, (String, double, String, int)>{};
    for (final f in usedFacts) {
      if (f.bucket == CostBucket.labor || !span.contains(f.date)) continue;
      final k = f.itemId.isNotEmpty ? f.itemId : f.name.toLowerCase();
      final o = mats[k];
      mats[k] = (
        o?.$1 ?? (f.name.isEmpty ? 'Khác'.tr : f.name),
        (o?.$2 ?? 0) + f.qty,
        o?.$3 ?? f.unit,
        (o?.$4 ?? 0) + f.amount,
      );
    }
    final materials = [
      for (final m in mats.values) RecapLine(m.$1, qty: m.$2, unit: m.$3, amount: m.$4),
    ]..sort((a, b) => b.amount != a.amount
        ? b.amount.compareTo(a.amount)
        : b.qty.compareTo(a.qty));

    var drug = 0, supply = 0, labor = 0, prevTotal = 0;
    var units = 0.0;
    final ws = <String, (String, double, int)>{};
    for (final f in costFacts) {
      if (prev?.contains(f.date) ?? false) prevTotal += f.amount;
      if (!span.contains(f.date)) continue;
      switch (f.bucket) {
        case CostBucket.drug:
          drug += f.amount;
        case CostBucket.supply:
          supply += f.amount;
        case CostBucket.labor:
          labor += f.amount;
          units += f.units;
          final name = f.name.trim().isEmpty ? 'Khác'.tr : f.name.trim();
          final o = ws[name.toLowerCase()];
          ws[name.toLowerCase()] =
              (o?.$1 ?? name, (o?.$2 ?? 0) + f.units, (o?.$3 ?? 0) + f.amount);
      }
    }
    var other = 0;
    for (final e in expenses) {
      if (span.contains(e.date)) other += e.amount;
      if (prev?.contains(e.date) ?? false) prevTotal += e.amount;
    }
    final workers = [
      for (final w in ws.values) RecapLine(w.$1, qty: w.$2, amount: w.$3),
    ]..sort((a, b) => b.amount.compareTo(a.amount));

    var rain = 0.0, rainy = 0;
    double? tmin, tmax;
    for (final w in weather) {
      if (!span.contains(w.date)) continue;
      final r = w.rain ?? 0;
      rain += r;
      if (r >= 1) rainy++;
      if (w.tmin != null && (tmin == null || w.tmin! < tmin)) tmin = w.tmin;
      if (w.tmax != null && (tmax == null || w.tmax! > tmax)) tmax = w.tmax;
    }

    var kg = 0.0, revenue = 0;
    for (final h in harvest) {
      if (!span.contains(h.date)) continue;
      kg += h.kg;
      revenue += h.revenue;
    }

    return Recap(
      span: span,
      prev: prev,
      shiftCount: worked.length,
      workDays: {for (final s in worked) Day.of(s.date)}.length,
      planned: planned,
      waterMin: water,
      topWork: topWork,
      materials: materials,
      drug: drug,
      supply: supply,
      labor: labor,
      other: other,
      prevTotal: prevTotal,
      laborUnits: units,
      workers: workers,
      rain: rain,
      rainyDays: rainy,
      tmin: tmin,
      tmax: tmax,
      harvestKg: kg,
      revenue: revenue,
      photos: photoDates.where(span.contains).length,
    );
  }
}
