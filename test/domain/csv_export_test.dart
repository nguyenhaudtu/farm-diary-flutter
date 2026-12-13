import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/money_entry.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/csv_export.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encode: BOM, thoát dấu phẩy / nháy kép / xuống dòng', () {
    final s = Csv.encode([
      ['a', 'b,c', 'd"e', 'f\ng'],
      [1, null, 2.5],
    ]);
    expect(s.startsWith(Csv.bom), isTrue);
    expect(s.substring(1),
        'a,"b,c","d""e","f\ng"\r\n1,,2.5\r\n');
  });

  test('tên tệp theo mục và ngày', () {
    expect(Csv.fileName(CsvSection.stock, DateTime(2026, 11, 5)),
        'farm-diary_ton-kho_20261105.csv');
  });

  test('totals: nhóm, công theo việc, 12 tháng', () {
    final span = DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 30), 'T11');
    final cost = PeriodCost()
      ..drug = 100
      ..supply = 50
      ..labor = 300
      ..other = 20
      ..laborByTask['Tưới'] = (300, 2.0);
    final s = Csv.totals(
      span: span,
      cost: cost,
      months: [MonthCost(2026, 11)..drug = 100],
      trees: 10,
    );
    expect(s, contains('Tổng chi,470'));
    expect(s, contains('Bình quân / cây,47'));
    expect(s, contains('Tưới,2.0,300'));
    expect(s, contains('11/2026,100,0,0,0,100'));
  });

  test('shiftsAndLabor: mỗi người một dòng, ca không công một dòng', () {
    final shifts = [
      Shift(
        id: 's1',
        name: 'Tưới',
        date: DateTime(2026, 11, 3),
        status: ShiftStatus.done,
        workType: 'Tưới',
        plot: 'Lô A',
        laborCost: 600,
        materialCost: 0,
      ),
      Shift(
        id: 's2',
        name: 'Phun',
        date: DateTime(2026, 11, 4),
        status: ShiftStatus.done,
        workType: 'Phun',
        plot: '',
        laborCost: 0,
        materialCost: 100,
      ),
    ];
    final labor = [
      for (final w in ['Tư', 'Năm'])
        LaborEntry(
            id: w,
            worker: w,
            work: 'x',
            date: DateTime(2026, 11, 3),
            amount: 300,
            shiftId: 's1',
            units: 1,
            paid: w == 'Tư'),
    ];
    final lines = Csv.shiftsAndLabor(shifts: shifts, labor: labor)
        .split('\r\n')
        .where((l) => l.isNotEmpty)
        .toList();
    expect(lines, hasLength(4)); // tiêu đề + 2 công + 1 ca không công
    expect(lines[1], contains('Tư'));
    expect(lines[1], contains('Đã trả'));
    expect(lines[2], contains('Chưa trả'));
  });

  test('stock + season', () {
    final st = Csv.stock([
      const StockItem(
        id: 'i',
        name: 'Aliette',
        kind: StockKind.pesticide,
        group: 'Thuốc BVTV',
        unit: 'gói',
        quantity: 5,
        avgPrice: 1000,
      ),
    ]);
    expect(st, contains('Phân thuốc,Aliette,Thuốc BVTV,gói,5.0,1000,5000'));

    final sum = SeasonSummary.of([
      HarvestBatchView(
        id: 'b',
        seasonId: 's',
        batchNo: 1,
        date: DateTime(2026, 6, 1),
        grades: const [
          HarvestGradeLine(grade: HarvestGrade.a, kg: 10, pricePerKg: 1000),
        ],
      ),
    ], PeriodCost()..other = 4000);
    final se = Csv.season(name: 'Vụ 2026', summary: sum);
    expect(se, contains('1,2026-06-01,Hàng A,10.0,1000,10000'));
    expect(se, contains('Lợi nhuận ròng (đ),6000'));
  });
}
