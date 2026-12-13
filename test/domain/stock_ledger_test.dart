import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/services/stock_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

const _nhap = StockMoveType.nhap;
const _xuat = StockMoveType.xuat;
const _dc = StockMoveType.dieuChinh;

LedgerMove mv(
  String id,
  DateTime date,
  StockMoveType type,
  double qty, {
  double? cost,
  String? source,
  int seq = 0,
}) =>
    LedgerMove(
      id: id,
      date: date,
      type: type,
      qty: qty,
      unitCost: cost,
      source: source ?? (type == _xuat ? 'ca1' : StockSource.tay),
      seq: seq,
    );

void main() {
  final d1 = DateTime(2026, 11, 1);
  final d2 = DateTime(2026, 11, 5);
  final d3 = DateTime(2026, 11, 10);
  final d4 = DateTime(2026, 11, 15);

  group('Bình quân gia quyền', () {
    test('nhập 2 lần khác giá → giá BQ theo trọng số số lượng', () {
      final r = StockLedger.compute([
        mv('a', d1, _nhap, 10, cost: 100000, source: StockSource.nhapMoi),
        mv('b', d2, _nhap, 30, cost: 200000),
      ]);
      expect(r.quantity, 40);
      expect(r.avgCost, closeTo(175000, 1e-6)); // (10×100k + 30×200k) / 40
      expect(r.value, closeTo(7000000, 1e-6));
      expect(r.lastPurchasePrice, 200000);
      expect(r.lastPurchaseDate, d2);
      expect(r.totalPurchaseCost, 7000000);
    });

    test('xuất không đổi giá BQ; giá vốn phiếu xuất = SL × BQ lúc xuất', () {
      final r = StockLedger.compute([
        mv('a', d1, _nhap, 10, cost: 100),
        mv('b', d2, _nhap, 10, cost: 200),
        mv('x', d3, _xuat, 5),
        mv('c', d4, _nhap, 5, cost: 300),
      ]);
      expect(r.outboundCost['x'], closeTo(750, 1e-9)); // 5 × 150
      // (15 × 150 + 5 × 300) / 20 = 187.5
      expect(r.quantity, 20);
      expect(r.avgCost, closeTo(187.5, 1e-9));
    });

    test('phiếu nhập ghi lùi ngày được xếp đúng thời gian', () {
      final r = StockLedger.compute([
        mv('a', d1, _nhap, 10, cost: 100, seq: 1),
        mv('x', d3, _xuat, 10, seq: 2),
        // nhập sau cùng nhưng ngày d2 (trước phiếu xuất)
        mv('b', d2, _nhap, 10, cost: 300, seq: 3),
      ]);
      expect(r.outboundCost['x'], closeTo(2000, 1e-9)); // 10 × 200
      expect(r.quantity, 10);
      expect(r.avgCost, closeTo(200, 1e-9));
      expect(r.lastPurchasePrice, 300);
    });

    test('cùng ngày: nhập tính trước xuất dù nhập ghi sau', () {
      final r = StockLedger.compute([
        mv('x', d1, _xuat, 4, seq: 1),
        mv('a', d1, _nhap, 10, cost: 50, seq: 2),
      ]);
      expect(r.quantity, 6);
      expect(r.outboundCost['x'], closeTo(200, 1e-9));
    });

    test('hết hàng rồi nhập lại → BQ = giá nhập mới', () {
      final r = StockLedger.compute([
        mv('a', d1, _nhap, 5, cost: 100),
        mv('x', d2, _xuat, 5),
        mv('b', d3, _nhap, 2, cost: 400),
      ]);
      expect(r.quantity, 2);
      expect(r.avgCost, 400);
    });

    test('kiểm kê: tồn += (thực tế − sổ sách), giữ BQ', () {
      final r = StockLedger.compute([
        mv('a', d1, _nhap, 10, cost: 100),
        mv('k', d2, _dc, -2.5), // đếm được 7,5
      ]);
      expect(r.quantity, 7.5);
      expect(r.avgCost, 100);
      expect(r.value, 750);
    });

    test('tồn đầu không tính vào tiền mua / giá nhập gần nhất', () {
      final r = StockLedger.compute([
        mv('a', d1, _nhap, 10, cost: 100, source: StockSource.tonDau),
        mv('b', d2, _nhap, 10),
      ]);
      expect(r.quantity, 20);
      expect(r.avgCost, 100); // phiếu không giá → theo BQ
      expect(r.lastPurchasePrice, isNull);
      expect(r.totalPurchaseCost, 0);
    });

    test('số lẻ không sinh sai số dấu phẩy động', () {
      final r = StockLedger.compute([
        mv('a', d1, _nhap, 0.1, cost: 1),
        mv('b', d1, _nhap, 0.2, cost: 1),
      ]);
      expect(r.quantity, 0.3);
    });
  });
}
