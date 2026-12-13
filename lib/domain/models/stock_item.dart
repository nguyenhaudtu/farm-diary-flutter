import 'farm_enums.dart' show Coded;
import '../../core/i18n/i18n.dart';

/// `items.kind`.
enum StockKind implements Coded {
  pesticide('phan_thuoc', 'Phân thuốc'),
  supply('vat_tu', 'Vật tư');

  const StockKind(this.code, this._label);
  @override
  final String code;
  final String _label;
  String get label => _label.tr;
}

enum StockLevel {
  ok('Còn'),
  low('Sắp hết'),
  out('Đã hết');

  const StockLevel(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Mặt hàng trong kho. Giá trị tồn tính theo bình quân gia quyền
/// (`avgPrice`) — Giai đoạn 2 sẽ do StockService tính từ phiếu nhập/xuất.
class StockItem {
  const StockItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.group,
    required this.unit,
    required this.quantity,
    required this.avgPrice,
    this.lowThreshold = 2,
    this.plannedQty = 0,
    this.lastInDate,
    this.purchased = 0,
  });

  /// Tổng tiền đã chi mua từ đầu (tổng phiếu nhập: số lượng x đơn giá nhập).
  final int purchased;

  /// Ngày nhập gần nhất (`items.lastInDate`).
  final DateTime? lastInDate;

  /// Lượng dự kiến dùng: tổng số lượng trong các ca Chưa làm (chưa trừ kho).
  final double plannedQty;

  /// Tồn còn lại sau khi làm hết các ca Chưa làm.
  double get freeQty => quantity - plannedQty;

  final String id;
  final String name;
  final StockKind kind;
  final String group;
  final String unit;
  final double quantity;
  final int avgPrice;
  final double lowThreshold;

  int get stockValue => (quantity * avgPrice).round();

  StockLevel get level {
    if (quantity <= 0) return StockLevel.out;
    if (quantity <= lowThreshold) return StockLevel.low;
    return StockLevel.ok;
  }
}
