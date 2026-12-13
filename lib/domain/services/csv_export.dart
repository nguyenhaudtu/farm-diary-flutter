import '../../core/format/vn_format.dart';
import '../models/farm_enums.dart';
import '../models/money_entry.dart';
import '../models/shift.dart';
import '../models/stock_item.dart';
import 'money_rules.dart';
import '../../core/i18n/i18n.dart';

/// Mục xuất CSV (nhớ lựa chọn cuối).
enum CsvSection {
  totals('Tổng chi', 'tong-chi'),
  season('Tổng kết cuối mùa', 'tong-ket-mua'),
  shifts('Danh sách ca làm + công làm', 'ca-lam-cong-lam'),
  stock('Tồn kho phân thuốc / vật tư', 'ton-kho');

  const CsvSection(this._label, this.slug);
  final String _label;
  String get label => _label.tr;
  final String slug;
}

/// Dựng nội dung CSV (UTF-8 có BOM để Excel đọc đúng tiếng Việt).
abstract final class Csv {
  static const bom = '﻿';

  static String _cell(Object? v) {
    final s = v == null ? '' : '$v';
    if (s.contains(',') ||
        s.contains('"') ||
        s.contains('\n') ||
        s.contains('\r')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  static String encode(List<List<Object?>> rows) =>
      '$bom${rows.map((r) => r.map(_cell).join(',')).join('\r\n')}\r\n';

  static String _d(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  /// Tổng chi trong kỳ + 12 tháng gần nhất.
  static String totals({
    required DateSpan span,
    required PeriodCost cost,
    required List<MonthCost> months,
    int trees = 0,
  }) =>
      encode([
        ['Kỳ'.tr, span.label, _d(span.from), _d(span.to)],
        [],
        ['Nhóm'.tr, 'Số tiền (đ)'.tr],
        ['Phân thuốc'.tr, cost.drug],
        ['Vật tư'.tr, cost.supply],
        ['Công'.tr, cost.labor],
        ['Chi phí khác'.tr, cost.other],
        ['Tổng chi'.tr, cost.total],
        if (trees > 0) ['Bình quân / cây'.tr, cost.perTree(trees)],
        [],
        ['Công làm theo việc'.tr, 'Số công'.tr, 'Số tiền (đ)'.tr],
        for (final e in cost.laborByTask.entries)
          [e.key, e.value.$2, e.value.$1],
        [],
        ['Chi phí khác theo loại'.tr, 'Số tiền (đ)'.tr],
        for (final e in cost.otherByCategory.entries) [e.key, e.value],
        [],
        ['Tháng'.tr, 'Phân thuốc'.tr, 'Vật tư'.tr, 'Công'.tr, 'Chi phí khác'.tr, 'Tổng'.tr],
        for (final m in months)
          [
            '${m.month}/${m.year}',
            m.drug,
            m.supply,
            m.labor,
            m.other,
            m.total,
          ],
      ]);

  /// Tổng kết một vụ.
  static String season({
    required String name,
    required SeasonSummary summary,
  }) =>
      encode([
        ['Vụ'.tr, name],
        [],
        ['Đợt'.tr, 'Ngày'.tr, 'Hạng'.tr, 'Sản lượng (kg)'.tr, 'Đơn giá (đ/kg)'.tr, 'Thành tiền (đ)'.tr],
        for (final b in summary.batches)
          for (final g in b.grades)
            [b.batchNo, _d(b.date), g.grade.label, g.kg, g.pricePerKg, g.revenue],
        [],
        ['Hạng'.tr, 'Sản lượng (kg)'.tr, 'Doanh thu (đ)'.tr],
        for (final g in HarvestGrade.values)
          [g.label, summary.kgByGrade[g] ?? 0, summary.revenueByGrade[g] ?? 0],
        [],
        ['Tổng sản lượng (kg)'.tr, summary.totalKg],
        ['Doanh thu (đ)'.tr, summary.revenue],
        ['Tổng chi phí (đ)'.tr, summary.cost.total],
        ['Lợi nhuận ròng (đ)'.tr, summary.profit],
      ]);

  /// Ca làm kèm công làm (ca Chưa làm không có công).
  static String shiftsAndLabor({
    required List<Shift> shifts,
    required List<LaborEntry> labor,
  }) {
    final byShift = <String, List<LaborEntry>>{};
    for (final l in labor) {
      (byShift[l.shiftId] ??= []).add(l);
    }
    final rows = <List<Object?>>[
      [
        'Ngày'.tr,
        'Ca'.tr,
        'Trạng thái'.tr,
        'Việc'.tr,
        'Lô'.tr,
        'Phân thuốc/vật tư (đ)'.tr,
        'Công (đ)'.tr,
        'Người làm'.tr,
        'Số công'.tr,
        'Tiền công (đ)'.tr,
        'Đã trả'.tr,
      ],
    ];
    for (final s in shifts) {
      final ls = byShift[s.id] ?? const <LaborEntry>[];
      if (ls.isEmpty) {
        rows.add([
          _d(s.date),
          s.name,
          s.status.label,
          s.workType,
          s.plot,
          s.materialCost,
          s.laborCost,
        ]);
      } else {
        for (final l in ls) {
          rows.add([
            _d(s.date),
            s.name,
            s.status.label,
            s.workType,
            s.plot,
            s.materialCost,
            s.laborCost,
            l.worker,
            l.units,
            l.amount,
            l.paid ? 'Đã trả'.tr : 'Chưa trả'.tr,
          ]);
        }
      }
    }
    return encode(rows);
  }

  /// Tồn kho hiện tại.
  static String stock(List<StockItem> items) => encode([
        [
          'Loại'.tr,
          'Tên'.tr,
          'Nhóm'.tr,
          'Đơn vị'.tr,
          'Tồn'.tr,
          'Giá BQ (đ)'.tr,
          'Giá trị tồn (đ)'.tr,
          'Mức cảnh báo'.tr,
          'Tình trạng'.tr,
        ],
        for (final i in items)
          [
            i.kind.label,
            i.name,
            i.group,
            i.unit,
            i.quantity,
            i.avgPrice,
            i.stockValue,
            i.lowThreshold,
            i.level.label,
          ],
      ]);

  /// Tên tệp: `farm-diary_<slug>_<yyyyMMdd>.csv`.
  static String fileName(CsvSection s, DateTime now) {
    final d = _d(now).replaceAll('-', '');
    return 'farm-diary_${s.slug}_$d.csv';
  }

  /// Dùng cho nhãn kỳ ở tên hiển thị.
  static String dateLabel(DateTime d) => VnFormat.date(d);
}
