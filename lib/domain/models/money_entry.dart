import 'farm_enums.dart';
import '../../core/i18n/i18n.dart';

/// Một ngày công của người làm (ngày công = ngày ca).
class LaborEntry {
  const LaborEntry({
    required this.id,
    required this.worker,
    required this.work,
    required this.date,
    required this.amount,
    this.paid = false,
    this.shiftId = '',
    this.task = '',
    this.units = 1,
    this.paidBy,
  });

  final String id;
  final String worker;

  /// Tên hiển thị của việc (đầu việc hoặc tên ca).
  final String work;
  final DateTime date;
  final int amount;
  final bool paid;
  final String shiftId;

  /// Đầu việc để gom nhóm "Theo việc" (Cắt cành, Đánh cỏ…); không rỗng.
  final String task;
  final double units;

  /// Id phiếu trả đã thanh toán dòng công này.
  final String? paidBy;
}

/// Chi phí khác (Điện, Xăng, Dầu, Sửa chữa, Thuế đất, Lãi vay, Khác).
class ExpenseEntry {
  const ExpenseEntry({
    required this.id,
    required this.category,
    required this.date,
    required this.amount,
    this.note = '',
    this.name = '',
    this.categoryCode = 'khac',
  });

  static const categories = [
    'Điện',
    'Xăng',
    'Dầu',
    'Sửa chữa',
    'Thuế đất',
    'Lãi vay',
    'Khác',
  ];

  final String id;
  final String category;
  final String categoryCode;
  final DateTime date;
  final int amount;
  final String note;
  final String name;
}

/// Phiếu trả công. [amount] = tổng tiền; [debt] = phần trả nợ riêng
/// (không gắn với ngày công nào).
class PaymentEntry {
  const PaymentEntry({
    required this.id,
    required this.worker,
    required this.date,
    required this.amount,
    this.debt = 0,
    this.note = '',
    this.laborIds = const [],
  });

  final String id;
  final String worker;
  final DateTime date;
  final int amount;
  final int debt;
  final String note;

  /// Các ngày công được phiếu này thanh toán.
  final List<String> laborIds;
}

/// Nhóm chi phí trong thống kê.
enum CostBucket {
  drug('Phân thuốc'),
  supply('Vật tư'),
  labor('Công');

  const CostBucket(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Một khoản chi sinh ra từ ca đã làm / đang làm (không gồm ca Chưa làm).
class CostFact {
  const CostFact({
    required this.date,
    required this.bucket,
    required this.amount,
    this.task = '',
    this.units = 0,
    this.shiftId = '',
    this.itemId = '',
    this.name = '',
    this.group = '',
    this.qty = 0,
    this.unit = '',
  });

  final DateTime date;
  final CostBucket bucket;
  final int amount;

  /// Ca sinh ra khoản chi.
  final String shiftId;

  /// Mặt hàng (rỗng với công).
  final String itemId;

  /// Tên mặt hàng (phân thuốc / vật tư) hoặc tên người làm (công).
  final String name;

  /// Nhóm mặt hàng (vd. Phân bón gốc); rỗng với công.
  final String group;

  /// Số lượng mặt hàng đã dùng.
  final double qty;

  /// Đơn vị mặt hàng.
  final String unit;

  /// Chỉ với công: đầu việc.
  final String task;

  /// Chỉ với công: số công.
  final double units;
}

/// Một đợt thu hoạch kèm các hạng.
class HarvestBatchView {
  const HarvestBatchView({
    required this.id,
    required this.seasonId,
    required this.batchNo,
    required this.date,
    this.cycleId,
    this.note = '',
    this.grades = const [],
  });

  final String id;
  final String? seasonId;
  final int batchNo;
  final DateTime date;
  final String? cycleId;
  final String note;
  final List<HarvestGradeLine> grades;

  double get kg => grades.fold(0.0, (s, g) => s + g.kg);
  int get revenue => grades.fold(0, (s, g) => s + g.revenue);
}

class HarvestGradeLine {
  const HarvestGradeLine({
    required this.grade,
    required this.kg,
    required this.pricePerKg,
  });

  final HarvestGrade grade;
  final double kg;
  final int pricePerKg;

  int get revenue => (kg * pricePerKg).round();
}
