import '../models/farm_enums.dart';
import 'day.dart';

/// Một phiếu kho ở dạng thuần cho việc tính toán.
class LedgerMove {
  const LedgerMove({
    required this.id,
    required this.date,
    required this.type,
    required this.qty,
    this.unitCost,
    this.source,
    this.seq = 0,
  });

  final String id;
  final DateTime date;
  final StockMoveType type;

  /// nhap/xuat: dương. dieu_chinh: thực tế − sổ sách (có thể âm).
  final double qty;

  /// nhap: giá nhập; xuat: giá BQ lúc xuất (chỉ để tham khảo).
  final double? unitCost;

  /// `stock_moves.source` (nhap_moi / ton_dau / tay / id ca).
  final String? source;

  /// Thứ tự nhập liệu trong cùng ngày (vd. createdAt.microsecondsSinceEpoch).
  final int seq;

  /// Phiếu mua hàng (tính vào tiền mua, cập nhật giá nhập gần nhất).
  bool get isPurchase =>
      type == StockMoveType.nhap && source != StockSource.tonDau;
}

class LedgerResult {
  const LedgerResult({
    required this.quantity,
    required this.avgCost,
    required this.lastPurchasePrice,
    required this.lastPurchaseDate,
    required this.totalPurchaseCost,
    required this.outboundCost,
  });

  static const empty = LedgerResult(
    quantity: 0,
    avgCost: 0,
    lastPurchasePrice: null,
    lastPurchaseDate: null,
    totalPurchaseCost: 0,
    outboundCost: {},
  );

  /// Tồn hiện tại.
  final double quantity;

  /// Giá vốn bình quân gia quyền / đơn vị.
  final double avgCost;

  /// Giá nhập gần nhất (→ `items.price`) và ngày (→ `items.lastInDate`).
  final double? lastPurchasePrice;
  final DateTime? lastPurchaseDate;

  /// Tổng tiền mua (nhập, trừ tồn đầu) — dùng cho thống kê Tiền chi.
  final double totalPurchaseCost;

  /// Giá vốn của từng phiếu xuất (id → tiền) theo bình quân tại thời điểm xuất.
  final Map<String, double> outboundCost;

  /// Giá trị tồn.
  double get value => quantity > 0 ? quantity * avgCost : 0;
}

/// Tính tồn kho và giá vốn BÌNH QUÂN GIA QUYỀN DI ĐỘNG (CLAUDE.md §3.3).
///
/// - nhap: `avg = tồn <= 0 ? giá : (tồn × avg + q × giá) / (tồn + q)`, rồi
///   `tồn += q`. Phiếu nhập không có giá → theo BQ hiện tại.
/// - xuat: `tồn -= q`, BQ không đổi; giá vốn phiếu = q × BQ lúc xuất.
/// - dieu_chinh: `tồn += (thực tế − sổ sách)`, BQ không đổi.
/// - Thứ tự: theo ngày; trong ngày: nhập → xuất → kiểm kê, rồi theo seq.
///   Nhờ vậy phiếu ghi lùi ngày vẫn cho kết quả đúng.
abstract final class StockLedger {
  static int _phase(StockMoveType t) => switch (t) {
        StockMoveType.nhap => 0,
        StockMoveType.xuat => 1,
        StockMoveType.dieuChinh => 2,
      };

  static List<LedgerMove> ordered(Iterable<LedgerMove> moves) {
    final list = moves.toList();
    list.sort((a, b) {
      final d = Day.diff(b.date, a.date); // a - b theo ngày
      if (d != 0) return d;
      final p = _phase(a.type).compareTo(_phase(b.type));
      if (p != 0) return p;
      return a.seq.compareTo(b.seq);
    });
    return list;
  }

  static LedgerResult compute(Iterable<LedgerMove> moves) {
    var qty = 0.0;
    var avg = 0.0;
    double? lastPrice;
    DateTime? lastPriceDate;
    var purchased = 0.0;
    final outCost = <String, double>{};

    for (final m in ordered(moves)) {
      final q = m.qty;
      switch (m.type) {
        case StockMoveType.nhap:
          final price = m.unitCost ?? avg;
          avg = qty <= 0 ? price : (qty * avg + q * price) / (qty + q);
          qty += q;
          if (m.isPurchase && m.unitCost != null) {
            lastPrice = m.unitCost;
            lastPriceDate = m.date;
            purchased += q * m.unitCost!;
          }
        case StockMoveType.xuat:
          outCost[m.id] = q * avg;
          qty -= q;
        case StockMoveType.dieuChinh:
          qty += q;
      }
    }

    return LedgerResult(
      quantity: _clean(qty),
      avgCost: avg,
      lastPurchasePrice: lastPrice,
      lastPurchaseDate: lastPriceDate,
      totalPurchaseCost: purchased,
      outboundCost: outCost,
    );
  }

  /// Khử sai số dấu phẩy động (vd. 0.30000000000000004).
  static double _clean(double v) {
    final r = (v * 1e6).roundToDouble() / 1e6;
    return r == 0 ? 0 : r;
  }
}
