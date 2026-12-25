import 'farm_enums.dart';
import 'stock_item.dart';

/// Một dòng phân thuốc/vật tư trong ca (khung chi tiết ca).
class ShiftMaterialLine {
  const ShiftMaterialLine({
    this.itemId = '',
    required this.itemName,
    required this.qty,
    required this.unit,
    required this.amount,
    this.kind = StockKind.pesticide,
  });

  final String itemId;
  final StockKind kind;
  final String itemName;
  final double qty;
  final String unit;
  final int amount;
}

/// Một dòng công trong ca.
class ShiftLaborLine {
  const ShiftLaborLine({
    required this.worker,
    required this.task,
    required this.amount,
    required this.paid,
  });

  final String worker;
  final String? task;
  final int amount;
  final bool paid;
}

class ShiftLines {
  const ShiftLines({this.materials = const [], this.labor = const []});

  final List<ShiftMaterialLine> materials;
  final List<ShiftLaborLine> labor;
}

/// Phiếu kho cho lịch sử mặt hàng (mới nhất trước).
class StockMoveView {
  const StockMoveView({
    required this.id,
    required this.date,
    required this.type,
    required this.qty,
    required this.unitCost,
    required this.fromShift,
    required this.note,
  });

  final String id;
  final DateTime date;
  final StockMoveType type;
  final double qty;
  final double? unitCost;

  /// Phiếu xuất tự động theo ca (`source` = id ca).
  final bool fromShift;
  final String? note;
}
