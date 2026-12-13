import 'package:farm_diary/core/format/vn_text.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/state/inventory/stock_view.dart';
import 'package:flutter_test/flutter_test.dart';

StockItem item(String name, String group, double qty,
        {int price = 1000, DateTime? lastIn}) =>
    StockItem(
      id: name,
      name: name,
      kind: StockKind.pesticide,
      group: group,
      unit: 'chai',
      quantity: qty,
      avgPrice: price,
      lowThreshold: 2,
      lastInDate: lastIn,
    );

void main() {
  group('VnText', () {
    test('bỏ dấu, hoa thường, đ → d, gộp khoảng trắng', () {
      expect(VnText.fold('Lân  Văn Điển '), 'lan van dien');
      expect(VnText.contains('Kali trắng', 'KALI trang'), isTrue);
      expect(VnText.contains('Trichoderma', 'tric'), isTrue);
      expect(VnText.contains('Humic', 'kali'), isFalse);
    });

    test('xếp A→Z theo chữ bỏ dấu', () {
      final names = ['Đạm', 'Bo', 'Ăn', 'Canxi']..sort(VnText.compare);
      expect(names, ['Ăn', 'Bo', 'Canxi', 'Đạm']);
    });
  });

  group('StockView', () {
    final items = [
      item('Humic', 'Phân bón gốc', 0.8, lastIn: DateTime(2026, 9, 22)),
      item('Teen', 'Phân bón lá', 15, price: 5000, lastIn: DateTime(2026, 11, 16)),
      item('Lân Văn Điển', 'Phân bón gốc', 0, lastIn: DateTime(2026, 11, 9)),
      item('Vôi tinh', 'Phân bón gốc', 9, lastIn: DateTime(2026, 9, 15)),
      item('Dây buộc', 'Khác', 3),
    ];

    test('mặc định: nhập gần nhất trước', () {
      final out = const StockView().apply(items);
      expect(out.map((i) => i.name).take(3),
          ['Teen', 'Lân Văn Điển', 'Humic']);
    });

    test('lọc mức tồn + tìm không dấu', () {
      expect(const StockView(filter: StockLevel.out).apply(items).single.name,
          'Lân Văn Điển');
      expect(const StockView(filter: StockLevel.low).apply(items).single.name,
          'Humic');
      expect(const StockView(query: 'van dien').apply(items).single.name,
          'Lân Văn Điển');
      expect(const StockView(query: 'phan bon la').apply(items).single.name,
          'Teen');
    });

    test('xếp theo giá trị giảm dần, tên tăng/giảm', () {
      final byValue =
          const StockView(sort: StockSort.value, desc: true).apply(items);
      expect(byValue.first.name, 'Teen');
      final byName = const StockView(sort: StockSort.name, desc: false)
          .apply(items)
          .map((i) => i.name);
      expect(byName, ['Dây buộc', 'Humic', 'Lân Văn Điển', 'Teen', 'Vôi tinh']);
      final byNameDesc =
          const StockView(sort: StockSort.name, desc: true).apply(items);
      expect(byNameDesc.first.name, 'Vôi tinh');
    });

    test('trạng thái: Sắp hết → Đã hết → Còn', () {
      final out = const StockView(sort: StockSort.level, desc: false)
          .apply(items)
          .map((i) => i.level)
          .toList();
      expect(out.first, StockLevel.low);
      expect(out[1], StockLevel.out);
      expect(out.last, StockLevel.ok);
    });

    test('gom nhóm A→Z, "Khác" cuối, giữ thứ tự đã xếp', () {
      final groups = StockView.groups(const StockView().apply(items));
      expect(groups.map((g) => g.$1),
          ['Phân bón gốc', 'Phân bón lá', 'Khác']);
      expect(groups.first.$2.map((i) => i.name),
          ['Lân Văn Điển', 'Humic', 'Vôi tinh']);
    });
  });
}
