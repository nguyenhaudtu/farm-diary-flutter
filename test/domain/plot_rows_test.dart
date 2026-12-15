import 'package:farm_diary/domain/services/plot_rows.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 15);

  test('mã hóa / giải mã, bỏ hàng hỏng', () {
    final rows = [const PlotRowSpec(30, 2019), const PlotRowSpec(28)];
    expect(PlotRows.decode(PlotRows.encode(rows)), rows);
    expect(PlotRows.encode(const []), isNull);
    expect(PlotRows.decode('[{"n":0},{"n":5,"y":2020},"x"]'),
        [const PlotRowSpec(5, 2020)]);
    expect(PlotRows.decode('không phải json'), isEmpty);
    expect(PlotRows.decode(null), isEmpty);
  });

  test('tạo nhanh hàng × cây, gộp theo năm, tổng', () {
    final rows = [
      ...PlotRows.grid(10, 30, 2018),
      ...PlotRows.grid(2, 25, 2025),
      const PlotRowSpec(12),
    ];
    expect(PlotRows.total(rows), 300 + 50 + 12);
    expect(PlotRows.byYear(rows), [(2018, 10, 300), (2025, 2, 50), (null, 1, 12)]);
    expect(PlotRows.grid(999, 5).length, PlotRows.maxRows);
  });

  test('cây kinh doanh / cây tơ theo năm trồng từng hàng', () {
    final c = PlotRows.counts(
      [const PlotRowSpec(30, 2018), const PlotRowSpec(20, 2025), const PlotRowSpec(5)],
      now: now,
      matureAge: 3,
    );
    expect(c.mature, 35); // 2018 đủ tuổi + hàng chưa rõ năm
    expect(c.young, 20);
  });
}
