import '../../core/format/vn_format.dart';
import '../models/farm_enums.dart';
import '../models/money_entry.dart';
import 'day.dart';
import '../../core/i18n/i18n.dart';

/// Kiểu kỳ ở trang Tiền (dùng chung Công · Chi phí · Thống kê).
enum MoneyPeriodKind {
  week('Tuần'),
  month('Tháng'),
  season('Vụ'),
  day('Ngày'),
  year('Năm'),
  all('Tất cả');

  /// Kỳ dài (Nhật ký, Tổng quan); Thống kê có thêm kỳ một ngày. Năm và Tất cả
  /// chỉ có khi mở từ widget Tổng quan đang xem kỳ đó.
  static const ranges = [week, month, season];
  static const withDay = [day, week, month, season];

  const MoneyPeriodKind(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Vụ dùng để chọn kỳ (mới nhất đứng đầu).
class MoneySeason {
  const MoneySeason({
    required this.id,
    required this.name,
    required this.start,
    this.end,
  });

  final String id;
  final String name;
  final DateTime start;
  final DateTime? end;
}

/// Khoảng ngày [from]..[to] (gồm cả hai đầu, chỉ tính ngày).
class DateSpan {
  DateSpan(DateTime from, DateTime to, this.label)
      : from = Day.of(from),
        to = Day.of(to);

  final DateTime from;
  final DateTime to;
  final String label;

  bool contains(DateTime d) {
    final x = Day.of(d);
    return !x.isBefore(from) && !x.isAfter(to);
  }

  /// Không giới hạn đầu (Tất cả, chưa có vụ): không so được với năm trước.
  bool get unbounded => from.year <= 2000;

  /// Cùng kỳ năm trước.
  DateSpan lastYear() => DateSpan(
        DateTime(from.year - 1, from.month, from.day),
        DateTime(to.year - 1, to.month, to.day),
        'Cùng kỳ năm trước'.tr,
      );
}

abstract final class MoneyPeriod {
  /// Số ngày của tháng chứa [d].
  static int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

  /// Ngày cuối của "1 tháng" bắt đầu từ [from]: đủ số ngày của tháng chứa
  /// [from] (7/2 → 6/3: tháng 2 có 28 ngày; 1/1 → 31/1).
  static DateTime monthEnd(DateTime from) =>
      Day.add(Day.of(from), daysInMonth(from) - 1);

  /// Ngày đầu mặc định: tuần này (thứ Hai) / tháng này (mùng 1).
  static DateTime defaultFrom(MoneyPeriodKind kind, DateTime now) =>
      kind == MoneyPeriodKind.month
          ? DateTime(now.year, now.month, 1)
          : kind == MoneyPeriodKind.day
              ? Day.of(now)
              : VnFormat.startOfWeek(now);

  /// Lùi / tiến [months] tháng, giữ ngày (ngày không có thì lấy ngày cuối).
  static DateTime addMonths(DateTime d, int months) {
    final first = DateTime(d.year, d.month + months, 1);
    final day = d.day.clamp(1, daysInMonth(first));
    return DateTime(first.year, first.month, day);
  }

  /// Kỳ đang chọn. Tuần: 7 ngày từ [from]; Tháng: [monthEnd]; [from] null =
  /// tuần này / tháng này. Vụ: [season] = vị trí trong [seasons] (0 = mới nhất).
  static DateSpan resolve({
    required MoneyPeriodKind kind,
    required DateTime now,
    List<MoneySeason> seasons = const [],
    DateTime? from,
    int season = 0,
  }) {
    switch (kind) {
      case MoneyPeriodKind.day:
        final d = Day.of(from ?? now);
        return DateSpan(d, d, VnFormat.fullDate(d));
      case MoneyPeriodKind.week:
        final start = Day.of(from ?? defaultFrom(kind, now));
        final end = Day.add(start, 6);
        return DateSpan(
            start,
            end,
            start.weekday == DateTime.monday
                ? VnFormat.weekLabel(start, now: now)
                : '${VnFormat.dayMonth(start)} – ${VnFormat.dateShort(end)}');
      case MoneyPeriodKind.month:
        final start = Day.of(from ?? defaultFrom(kind, now));
        final end = monthEnd(start);
        return DateSpan(
            start,
            end,
            start.day == 1
                ? VnFormat.monthYear(start)
                : '${VnFormat.dayMonth(start)} – ${VnFormat.dateShort(end)}');
      case MoneyPeriodKind.season:
        if (seasons.isEmpty) {
          return DateSpan(DateTime(2000), Day.add(now, 3650), 'Chưa có vụ'.tr);
        }
        final s = seasons[season.clamp(0, seasons.length - 1)];
        return DateSpan(s.start, s.end ?? Day.add(now, 3650), s.name);
      case MoneyPeriodKind.year:
        return _year(now.year);
      case MoneyPeriodKind.all:
        return DateSpan(DateTime(2000), Day.add(now, 3650), 'Tất cả'.tr);
    }
  }

  static DateSpan _year(int y) =>
      DateSpan(DateTime(y), DateTime(y, 12, 31), 'Năm {0}'.trf([y]));

  /// Kỳ liền trước để so sánh: 7 ngày / 1 tháng ngay trước, vụ cũ hơn.
  /// Không có vụ cũ hơn → null.
  static DateSpan? previous({
    required MoneyPeriodKind kind,
    required DateTime now,
    List<MoneySeason> seasons = const [],
    DateTime? from,
    int season = 0,
  }) {
    final start = Day.of(from ?? defaultFrom(kind, now));
    switch (kind) {
      case MoneyPeriodKind.day:
        return resolve(kind: kind, now: now, from: Day.add(start, -1));
      case MoneyPeriodKind.week:
        return resolve(kind: kind, now: now, from: Day.add(start, -7));
      case MoneyPeriodKind.month:
        return resolve(kind: kind, now: now, from: addMonths(start, -1));
      case MoneyPeriodKind.season:
        final i = season.clamp(0, seasons.isEmpty ? 0 : seasons.length - 1);
        if (i + 1 >= seasons.length) return null;
        return resolve(
            kind: kind, now: now, seasons: seasons, season: i + 1);
      case MoneyPeriodKind.year:
        return _year(now.year - 1);
      case MoneyPeriodKind.all:
        return null;
    }
  }
}

// ============================================================== Công & trả

class WorkerTotals {
  WorkerTotals(this.worker);

  final String worker;

  /// Công / Trả trong kỳ.
  int earned = 0;
  int paid = 0;
  int count = 0;

  /// Còn nợ thực tế (tất cả thời gian) = tổng công − tổng đã trả.
  int owed = 0;

  final List<LaborEntry> labor = [];
  final List<PaymentEntry> payments = [];
}

class TaskTotals {
  TaskTotals(this.task);

  final String task;
  int amount = 0;
  double units = 0;
  final Set<String> workers = {};
  final List<LaborEntry> labor = [];
}

abstract final class LaborLedger {
  /// Mỗi người một thẻ; nợ xếp trước.
  static List<WorkerTotals> byWorker({
    required List<LaborEntry> labor,
    required List<PaymentEntry> payments,
    required DateSpan span,
  }) {
    final map = <String, WorkerTotals>{};
    WorkerTotals of(String w) => map.putIfAbsent(w, () => WorkerTotals(w));

    for (final l in labor) {
      final t = of(l.worker);
      t.owed += l.amount;
      if (span.contains(l.date)) {
        t.earned += l.amount;
        t.count++;
        t.labor.add(l);
      }
    }
    for (final p in payments) {
      final t = of(p.worker);
      t.owed -= p.amount;
      if (span.contains(p.date)) {
        t.paid += p.amount;
        t.payments.add(p);
      }
    }
    final list = [
      for (final t in map.values)
        if (t.count > 0 || t.payments.isNotEmpty || t.owed > 0) t,
    ];
    list.sort((a, b) {
      final c = b.owed.compareTo(a.owed);
      return c != 0 ? c : a.worker.compareTo(b.worker);
    });
    return list;
  }

  /// Gom theo đầu việc trong kỳ; tiền nhiều xếp trước.
  static List<TaskTotals> byTask({
    required List<LaborEntry> labor,
    required DateSpan span,
  }) {
    final map = <String, TaskTotals>{};
    for (final l in labor) {
      if (!span.contains(l.date)) continue;
      final t = map.putIfAbsent(l.task, () => TaskTotals(l.task));
      t.amount += l.amount;
      t.units += l.units;
      t.workers.add(l.worker);
      t.labor.add(l);
    }
    return map.values.toList()..sort((a, b) => b.amount.compareTo(a.amount));
  }

  /// Công chưa trả của [worker], cũ trước.
  static List<LaborEntry> unpaid(List<LaborEntry> labor, String worker) => [
        for (final l in labor)
          if (l.worker == worker && l.paidBy == null) l,
      ]..sort((a, b) => a.date.compareTo(b.date));
}

// ============================================================== Chi phí khác

class ExpenseGroup {
  ExpenseGroup(this.key);

  final String key;
  int amount = 0;
  final List<ExpenseEntry> items = [];

  int pct(int total) => total == 0 ? 0 : (amount * 100 / total).round();
}

class ExpenseSummary {
  ExpenseSummary({
    required this.total,
    required this.count,
    required this.byCategory,
    required this.byDay,
  });

  final int total;
  final int count;
  final List<ExpenseGroup> byCategory;
  final List<ExpenseGroup> byDay;

  int get average => count == 0 ? 0 : (total / count).round();

  static ExpenseSummary of(List<ExpenseEntry> all, DateSpan span) {
    final list = [for (final e in all) if (span.contains(e.date)) e];
    final cat = <String, ExpenseGroup>{};
    final day = <String, ExpenseGroup>{};
    var total = 0;
    for (final e in list) {
      total += e.amount;
      (cat[e.category] ??= ExpenseGroup(e.category))
        ..amount += e.amount
        ..items.add(e);
      final dk = VnFormat.date(e.date);
      (day[dk] ??= ExpenseGroup(dk))
        ..amount += e.amount
        ..items.add(e);
    }
    final byCat = cat.values.toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    // Ngày: mới trước (list đã mới trước theo nguồn; sắp lại cho chắc).
    final byDay = day.values.toList()
      ..sort((a, b) => b.items.first.date.compareTo(a.items.first.date));
    return ExpenseSummary(
        total: total, count: list.length, byCategory: byCat, byDay: byDay);
  }
}

// ========================================================= Chi tiết theo cụm

/// Cách gom khoản chi từ ca (Phân thuốc & vật tư / Công làm).
enum CostGroupBy {
  item('Mặt hàng'),
  itemGroup('Nhóm'),
  task('Việc'),
  worker('Người làm');

  const CostGroupBy(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Một cụm khoản chi: tổng tiền, tổng số lượng / số công, các dòng (mới trước).
class CostCluster {
  CostCluster(this.key);

  final String key;
  int amount = 0;
  double qty = 0;
  double units = 0;
  final Set<String> unitNames = {};
  final Set<String> shiftIds = {};

  /// Mặt hàng thuộc cụm (kể cả chưa dùng trong kỳ).
  final Set<String> itemIds = {};
  final List<CostFact> facts = [];

  /// Đơn vị chung nếu mọi dòng cùng đơn vị, ngược lại rỗng.
  String get unit => unitNames.length == 1 ? unitNames.first : '';

  int pct(int total) => total == 0 ? 0 : (amount * 100 / total).round();
}

/// Mặt hàng trong kho: luôn có cụm (mặt hàng / nhóm) dù chưa dùng trong kỳ.
class CostSeed {
  const CostSeed({
    required this.id,
    required this.name,
    required this.group,
    required this.bucket,
    this.unit = '',
  });

  final String id;
  final String name;
  final String group;
  final CostBucket bucket;
  final String unit;
}

abstract final class CostBreakdown {
  /// Gom khoản chi trong [span] thuộc [buckets] theo [by]; cụm lớn trước.
  /// [items]: mọi mặt hàng (kể cả tự tạo, chưa dùng) → cụm 0 đ ở cuối khi
  /// gom theo mặt hàng / nhóm. Nhóm so khớp bỏ khoảng trắng, hoa/thường.
  static List<CostCluster> of(
    List<CostFact> facts,
    DateSpan span, {
    required Set<CostBucket> buckets,
    required CostGroupBy by,
    List<CostSeed> items = const [],
  }) {
    final map = <String, CostCluster>{};
    String label(String raw) => raw.trim().isEmpty ? 'Khác'.tr : raw.trim();
    CostCluster cluster(String id, String raw) {
      final l = label(raw);
      final k = id.isNotEmpty ? id : l.toLowerCase();
      return map.putIfAbsent(k, () => CostCluster(l));
    }

    CostCluster clusterOf({
      required String itemId,
      required String name,
      required String group,
      String task = '',
    }) =>
        switch (by) {
          CostGroupBy.item => cluster(itemId, name),
          CostGroupBy.itemGroup => cluster('', group),
          CostGroupBy.task => cluster('', task),
          CostGroupBy.worker => cluster('', name),
        };

    for (final f in facts) {
      if (!buckets.contains(f.bucket) || !span.contains(f.date)) continue;
      final c = clusterOf(
          itemId: f.itemId, name: f.name, group: f.group, task: f.task)
        ..amount += f.amount
        ..qty += f.qty
        ..units += f.units
        ..facts.add(f);
      if (f.itemId.isNotEmpty) c.itemIds.add(f.itemId);
      if (f.unit.isNotEmpty) c.unitNames.add(f.unit);
      if (f.shiftId.isNotEmpty) c.shiftIds.add(f.shiftId);
    }
    // Mặt hàng chưa dùng trong kỳ (sau khoản chi: nhãn ưu tiên theo khoản chi).
    if (by == CostGroupBy.item || by == CostGroupBy.itemGroup) {
      for (final s in items) {
        if (!buckets.contains(s.bucket)) continue;
        final c = clusterOf(itemId: s.id, name: s.name, group: s.group)
          ..itemIds.add(s.id);
        if (s.unit.isNotEmpty && by == CostGroupBy.item) c.unitNames.add(s.unit);
      }
    }
    final list = map.values.toList()
      ..sort((a, b) => b.amount != a.amount
          ? b.amount.compareTo(a.amount)
          : a.key.compareTo(b.key));
    for (final c in list) {
      c.facts.sort((a, b) => b.date.compareTo(a.date));
    }
    return list;
  }
}

// ================================================================ Thống kê

class MonthCost {
  MonthCost(this.year, this.month);

  final int year;
  final int month;
  int drug = 0;
  int supply = 0;
  int labor = 0;
  int other = 0;

  int get total => drug + supply + labor + other;
}

class PeriodCost {
  int drug = 0;
  int supply = 0;
  int labor = 0;
  int other = 0;
  double laborUnits = 0;

  /// Đầu việc → (tiền, số công).
  final Map<String, (int, double)> laborByTask = {};

  /// Loại chi phí khác → tiền.
  final Map<String, int> otherByCategory = {};

  int get total => drug + supply + labor + other;

  /// Chi bình quân mỗi cây; 0 nếu chưa biết số cây.
  int perTree(int trees) => trees <= 0 ? 0 : (total / trees).round();

  /// % thay đổi so với [before]; null nếu kỳ trước bằng 0.
  double? changeVs(PeriodCost before) =>
      before.total == 0 ? null : (total - before.total) * 100 / before.total;
}

abstract final class CostStats {
  static PeriodCost of({
    required List<CostFact> facts,
    required List<ExpenseEntry> expenses,
    required DateSpan span,
  }) {
    final r = PeriodCost();
    for (final f in facts) {
      if (!span.contains(f.date)) continue;
      switch (f.bucket) {
        case CostBucket.drug:
          r.drug += f.amount;
        case CostBucket.supply:
          r.supply += f.amount;
        case CostBucket.labor:
          r.labor += f.amount;
          r.laborUnits += f.units;
          final key = f.task.isEmpty ? 'Khác' : f.task;
          final old = r.laborByTask[key] ?? (0, 0.0);
          r.laborByTask[key] = (old.$1 + f.amount, old.$2 + f.units);
      }
    }
    for (final e in expenses) {
      if (!span.contains(e.date)) continue;
      r.other += e.amount;
      r.otherByCategory[e.category] =
          (r.otherByCategory[e.category] ?? 0) + e.amount;
    }
    return r;
  }

  /// 12 tháng gần nhất kết thúc ở tháng của [now], cũ → mới.
  static List<MonthCost> last12({
    required List<CostFact> facts,
    required List<ExpenseEntry> expenses,
    required DateTime now,
  }) {
    final months = [
      for (var i = 11; i >= 0; i--)
        MonthCost(DateTime(now.year, now.month - i, 1).year,
            DateTime(now.year, now.month - i, 1).month),
    ];
    MonthCost? find(DateTime d) {
      for (final m in months) {
        if (m.year == d.year && m.month == d.month) return m;
      }
      return null;
    }

    for (final f in facts) {
      final m = find(f.date);
      if (m == null) continue;
      switch (f.bucket) {
        case CostBucket.drug:
          m.drug += f.amount;
        case CostBucket.supply:
          m.supply += f.amount;
        case CostBucket.labor:
          m.labor += f.amount;
      }
    }
    for (final e in expenses) {
      find(e.date)?.other += e.amount;
    }
    return months;
  }
}

// ============================================================ Tổng kết mùa

class SeasonSummary {
  SeasonSummary({
    required this.batches,
    required this.kgByGrade,
    required this.revenueByGrade,
    required this.cost,
  });

  final List<HarvestBatchView> batches;
  final Map<HarvestGrade, double> kgByGrade;
  final Map<HarvestGrade, int> revenueByGrade;
  final PeriodCost cost;

  double get totalKg => kgByGrade.values.fold(0.0, (s, v) => s + v);
  int get revenue => revenueByGrade.values.fold(0, (s, v) => s + v);
  int get profit => revenue - cost.total;

  static SeasonSummary of(List<HarvestBatchView> batches, PeriodCost cost) {
    final kg = {for (final g in HarvestGrade.values) g: 0.0};
    final rev = {for (final g in HarvestGrade.values) g: 0};
    for (final b in batches) {
      for (final l in b.grades) {
        kg[l.grade] = kg[l.grade]! + l.kg;
        rev[l.grade] = rev[l.grade]! + l.revenue;
      }
    }
    return SeasonSummary(
        batches: batches, kgByGrade: kg, revenueByGrade: rev, cost: cost);
  }

  /// Số thứ tự đợt kế tiếp trong danh sách [batches].
  static int nextBatchNo(Iterable<int> existing) =>
      existing.isEmpty ? 1 : existing.reduce((a, b) => a > b ? a : b) + 1;
}
