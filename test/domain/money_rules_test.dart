import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/money_entry.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:flutter_test/flutter_test.dart';

LaborEntry lab(String id, String w, DateTime d, int amt,
        {String task = 'Cắt cành', String? paidBy}) =>
    LaborEntry(
      id: id,
      worker: w,
      work: task,
      date: d,
      amount: amt,
      task: task,
      paidBy: paidBy,
      paid: paidBy != null,
    );

PaymentEntry pay(String id, String w, DateTime d, int amt) =>
    PaymentEntry(id: id, worker: w, date: d, amount: amt);

void main() {
  final now = DateTime(2026, 11, 26); // Thứ Năm

  group('MoneyPeriod', () {
    test('tuần: mặc định T2 → CN; chọn ngày đầu bất kỳ → 7 ngày', () {
      final d = MoneyPeriod.resolve(
          kind: MoneyPeriodKind.day, now: now, from: DateTime(2026, 11, 26));
      expect((d.from, d.to), (DateTime(2026, 11, 26), DateTime(2026, 11, 26)));
      expect(
          MoneyPeriod.previous(
                  kind: MoneyPeriodKind.day,
                  now: now,
                  from: DateTime(2026, 11, 26))!
              .from,
          DateTime(2026, 11, 25));
      final s = MoneyPeriod.resolve(kind: MoneyPeriodKind.week, now: now);
      expect(s.from, DateTime(2026, 11, 23));
      expect(s.to, DateTime(2026, 11, 29));
      final p = MoneyPeriod.resolve(
          kind: MoneyPeriodKind.week, now: now, from: DateTime(2026, 11, 26));
      expect(p.from, DateTime(2026, 11, 26));
      expect(p.to, DateTime(2026, 12, 2));
    });

    test('tháng: mặc định tháng này; ngày đầu bất kỳ → đủ số ngày của tháng', () {
      final s = MoneyPeriod.resolve(kind: MoneyPeriodKind.month, now: now);
      expect(s.from, DateTime(2026, 11, 1));
      expect(s.to, DateTime(2026, 11, 30));
      // 7/2 → 6/3 (tháng 2 có 28 ngày).
      final f = MoneyPeriod.resolve(
          kind: MoneyPeriodKind.month, now: now, from: DateTime(2027, 2, 7));
      expect(f.to, DateTime(2027, 3, 6));
      // 31/1 → 2/3 (31 ngày).
      final j = MoneyPeriod.resolve(
          kind: MoneyPeriodKind.month, now: now, from: DateTime(2027, 1, 31));
      expect(j.to, DateTime(2027, 3, 2));
      expect(MoneyPeriod.addMonths(DateTime(2027, 3, 31), -1),
          DateTime(2027, 2, 28));
    });

    test('vụ: theo vị trí, kẹp trong danh sách; cùng kỳ năm trước', () {
      final seasons = [
        MoneySeason(
            id: 'b', name: 'Vụ 2026', start: DateTime(2026, 1, 1)),
        MoneySeason(
            id: 'a',
            name: 'Vụ 2025',
            start: DateTime(2025, 1, 1),
            end: DateTime(2025, 12, 31)),
      ];
      final s = MoneyPeriod.resolve(
          kind: MoneyPeriodKind.season, season: 1, now: now, seasons: seasons);
      expect(s.label, 'Vụ 2025');
      expect(s.contains(DateTime(2025, 6, 1)), isTrue);
      expect(s.contains(DateTime(2026, 1, 1)), isFalse);
      expect(s.lastYear().from, DateTime(2024, 1, 1));
      final far = MoneyPeriod.resolve(
          kind: MoneyPeriodKind.season, season: 9, now: now, seasons: seasons);
      expect(far.label, 'Vụ 2025');
    });
  });
  group('LaborLedger', () {
    final span = DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 30), 'T11');
    final labor = [
      lab('1', 'Tư', DateTime(2026, 11, 5), 300000),
      lab('2', 'Tư', DateTime(2026, 11, 6), 300000),
      lab('3', 'Tư', DateTime(2026, 10, 6), 200000),
      lab('4', 'Năm', DateTime(2026, 11, 7), 250000, task: 'Đánh cỏ'),
    ];

    test('Công – Trả trong kỳ, Còn là tổng nợ mọi thời gian', () {
      final list = LaborLedger.byWorker(
        labor: labor,
        payments: [
          pay('p1', 'Tư', DateTime(2026, 11, 10), 300000),
          pay('p0', 'Tư', DateTime(2026, 10, 20), 100000),
        ],
        span: span,
      );
      final tu = list.firstWhere((t) => t.worker == 'Tư');
      expect(tu.earned, 600000);
      expect(tu.count, 2);
      expect(tu.paid, 300000);
      expect(tu.owed, 800000 - 400000);
      // Nợ lớn xếp trước.
      expect(list.first.worker, 'Tư');
    });

    test('Trả nợ riêng làm giảm Còn, không đổi Công trong kỳ', () {
      final list = LaborLedger.byWorker(
        labor: labor,
        payments: [
          PaymentEntry(
              id: 'd',
              worker: 'Năm',
              date: DateTime(2026, 11, 8),
              amount: 50000,
              debt: 50000),
        ],
        span: span,
      );
      final nam = list.firstWhere((t) => t.worker == 'Năm');
      expect(nam.earned, 250000);
      expect(nam.owed, 200000);
    });

    test('theo việc: gom tiền / công / số người', () {
      final t = LaborLedger.byTask(labor: labor, span: span);
      expect(t.first.task, 'Cắt cành');
      expect(t.first.amount, 600000);
      expect(t.first.workers, {'Tư'});
      expect(t.last.task, 'Đánh cỏ');
    });

    test('unpaid: chỉ công chưa gắn phiếu, cũ trước', () {
      final u = LaborLedger.unpaid([
        lab('1', 'Tư', DateTime(2026, 11, 6), 1),
        lab('2', 'Tư', DateTime(2026, 11, 5), 1),
        lab('3', 'Tư', DateTime(2026, 11, 4), 1, paidBy: 'p'),
      ], 'Tư');
      expect([for (final l in u) l.id], ['2', '1']);
    });
  });

  group('ExpenseSummary', () {
    ExpenseEntry ex(String id, String cat, DateTime d, int a) => ExpenseEntry(
        id: id, category: cat, date: d, amount: a);
    final span = DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 30), 'T11');

    test('tổng, số khoản, bình quân, tỷ trọng, theo ngày', () {
      final s = ExpenseSummary.of([
        ex('1', 'Điện', DateTime(2026, 11, 3), 600000),
        ex('2', 'Xăng', DateTime(2026, 11, 3), 200000),
        ex('3', 'Điện', DateTime(2026, 11, 9), 200000),
        ex('4', 'Điện', DateTime(2026, 10, 9), 999999),
      ], span);
      expect(s.total, 1000000);
      expect(s.count, 3);
      expect(s.average, 333333);
      expect(s.byCategory.first.key, 'Điện');
      expect(s.byCategory.first.pct(s.total), 80);
      expect(s.byDay.first.key, '09/11/2026');
      expect(s.byDay.length, 2);
    });
  });

  group('CostBreakdown', () {
    final span = DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 30), 'T11');
    CostFact item(int day, String name, String group, double qty, int amount,
            {String shift = 's1', CostBucket b = CostBucket.drug}) =>
        CostFact(
            date: DateTime(2026, 11, day),
            bucket: b,
            amount: amount,
            shiftId: shift,
            itemId: name,
            name: name,
            group: group,
            qty: qty,
            unit: 'chai');
    final facts = [
      item(3, 'Lazio', 'Thuốc BVTV', 2, 200),
      item(9, 'Lazio', 'Thuốc BVTV', 1, 100, shift: 's2'),
      item(5, 'NPK', 'Phân bón gốc', 5, 500, shift: 's2'),
      item(6, 'Dây', '', 1, 50, b: CostBucket.supply),
      CostFact(
          date: DateTime(2026, 11, 4),
          bucket: CostBucket.labor,
          amount: 300,
          task: 'Tưới',
          units: 1,
          shiftId: 's1',
          name: 'An'),
      CostFact(
          date: DateTime(2026, 11, 7),
          bucket: CostBucket.labor,
          amount: 200,
          task: 'Đánh cỏ',
          units: 1,
          shiftId: 's3',
          name: 'An'),
      CostFact(date: DateTime(2026, 12, 1), bucket: CostBucket.drug, amount: 999, name: 'Ngoài kỳ'),
    ];

    test('phân thuốc theo mặt hàng: tổng, số lượng, số ca, dòng mới trước', () {
      final r = CostBreakdown.of(facts, span,
          buckets: {CostBucket.drug, CostBucket.supply}, by: CostGroupBy.item);
      expect([for (final c in r) c.key], ['NPK', 'Lazio', 'Dây']);
      final lazio = r[1];
      expect(lazio.amount, 300);
      expect(lazio.qty, 3);
      expect(lazio.unit, 'chai');
      expect(lazio.shiftIds, {'s1', 's2'});
      expect(lazio.facts.first.date, DateTime(2026, 11, 9));
      expect(r.fold<int>(0, (s, c) => s + c.amount), 850);
    });

    test('theo nhóm: nhóm rỗng → Khác; gồm cả mặt hàng / nhóm chưa dùng', () {
      final r = CostBreakdown.of(facts, span,
          buckets: {CostBucket.drug, CostBucket.supply},
          by: CostGroupBy.itemGroup,
          items: const [
            CostSeed(id: 'x', name: 'Humic', group: 'Phân bón lá', bucket: CostBucket.drug),
            CostSeed(id: 'y', name: 'Kali', group: ' phân bón gốc ', bucket: CostBucket.drug),
          ]);
      expect({for (final c in r) c.key: c.amount},
          {'Phân bón gốc': 500, 'Thuốc BVTV': 300, 'Khác': 50, 'Phân bón lá': 0});
      expect(r.last.key, 'Phân bón lá');
      expect(r.first.itemIds, {'y', 'NPK'});
      final byItem = CostBreakdown.of(facts, span,
          buckets: {CostBucket.drug},
          by: CostGroupBy.item,
          items: const [
            CostSeed(id: 'x', name: 'Humic', group: 'Phân bón lá', bucket: CostBucket.drug, unit: 'lít'),
          ]);
      expect([for (final c in byItem) c.key], ['NPK', 'Lazio', 'Humic']);
      expect(byItem.last.amount, 0);
      expect(byItem.last.unit, 'lít');
    });

    test('công theo việc và theo người làm', () {
      final byTask = CostBreakdown.of(facts, span,
          buckets: {CostBucket.labor}, by: CostGroupBy.task);
      expect([for (final c in byTask) c.key], ['Tưới', 'Đánh cỏ']);
      final byWorker = CostBreakdown.of(facts, span,
          buckets: {CostBucket.labor}, by: CostGroupBy.worker);
      expect(byWorker.single.key, 'An');
      expect(byWorker.single.amount, 500);
      expect(byWorker.single.units, 2);
    });
  });

  group('CostStats', () {
    final facts = [
      CostFact(date: DateTime(2026, 11, 3), bucket: CostBucket.drug, amount: 100),
      CostFact(date: DateTime(2026, 11, 4), bucket: CostBucket.supply, amount: 50),
      CostFact(
          date: DateTime(2026, 11, 5),
          bucket: CostBucket.labor,
          amount: 300,
          task: 'Tưới',
          units: 1),
      CostFact(
          date: DateTime(2026, 11, 6),
          bucket: CostBucket.labor,
          amount: 300,
          task: 'Tưới',
          units: 1),
      CostFact(date: DateTime(2025, 11, 3), bucket: CostBucket.drug, amount: 400),
    ];
    final exps = [
      ExpenseEntry(
          id: 'e', category: 'Điện', date: DateTime(2026, 11, 8), amount: 150),
    ];
    final span = DateSpan(DateTime(2026, 11, 1), DateTime(2026, 11, 30), 'T11');

    test('gộp theo nhóm, công theo việc, bình quân/cây, so cùng kỳ', () {
      final c = CostStats.of(facts: facts, expenses: exps, span: span);
      expect(c.drug, 100);
      expect(c.supply, 50);
      expect(c.labor, 600);
      expect(c.laborUnits, 2);
      expect(c.laborByTask['Tưới'], (600, 2.0));
      expect(c.other, 150);
      expect(c.total, 900);
      expect(c.perTree(300), 3);
      expect(c.perTree(0), 0);
      final before =
          CostStats.of(facts: facts, expenses: exps, span: span.lastYear());
      expect(before.total, 400);
      expect(c.changeVs(before), 125.0);
      expect(PeriodCost().changeVs(PeriodCost()), isNull);
    });

    test('12 tháng gần nhất, cũ → mới', () {
      final m = CostStats.last12(facts: facts, expenses: exps, now: now);
      expect(m.length, 12);
      expect(m.last.month, 11);
      expect(m.last.year, 2026);
      expect(m.last.total, 900);
      expect(m.first.year, 2025);
      expect(m.first.month, 12);
      // Tháng 11/2025 nằm ngoài 12 tháng (12/2025 → 11/2026).
      expect(m.fold<int>(0, (s, x) => s + x.drug), 100);
    });
  });

  group('SeasonSummary', () {
    test('sản lượng, doanh thu, lợi nhuận theo hạng', () {
      final batches = [
        HarvestBatchView(
          id: 'b1',
          seasonId: 's',
          batchNo: 1,
          date: DateTime(2026, 6, 1),
          grades: const [
            HarvestGradeLine(grade: HarvestGrade.a, kg: 100, pricePerKg: 100000),
            HarvestGradeLine(grade: HarvestGrade.kem, kg: 10, pricePerKg: 20000),
          ],
        ),
        HarvestBatchView(
          id: 'b2',
          seasonId: 's',
          batchNo: 2,
          date: DateTime(2026, 6, 10),
          grades: const [
            HarvestGradeLine(grade: HarvestGrade.a, kg: 50, pricePerKg: 90000),
          ],
        ),
      ];
      final cost = PeriodCost()..labor = 5000000;
      final s = SeasonSummary.of(batches, cost);
      expect(s.totalKg, 160);
      expect(s.kgByGrade[HarvestGrade.a], 150);
      expect(s.revenue, 10000000 + 200000 + 4500000);
      expect(s.profit, 14700000 - 5000000);
      expect(SeasonSummary.nextBatchNo([1, 2, 4]), 5);
      expect(SeasonSummary.nextBatchNo([]), 1);
    });
  });
}
