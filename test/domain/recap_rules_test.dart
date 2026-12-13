import 'package:farm_diary/domain/models/money_entry.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:farm_diary/domain/services/recap_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 10); // Thứ Năm

  group('MoneyPeriod.previous', () {
    test('tuần / tháng / vụ', () {
      DateSpan prev(MoneyPeriodKind k, {DateTime? from, int season = 0, List<MoneySeason> s = const []}) =>
          MoneyPeriod.previous(kind: k, now: now, seasons: s, from: from, season: season)!;
      final w = prev(MoneyPeriodKind.week);
      expect(w.from, DateTime(2026, 11, 30));
      expect(w.to, DateTime(2026, 12, 6));
      final w2 = prev(MoneyPeriodKind.week, from: DateTime(2026, 12, 9));
      expect(w2.from, DateTime(2026, 12, 2));
      expect(w2.to, DateTime(2026, 12, 8));
      final m = prev(MoneyPeriodKind.month, from: DateTime(2026, 11, 1));
      expect(m.from, DateTime(2026, 10, 1));
      expect(m.to, DateTime(2026, 10, 31));
      final m2 = prev(MoneyPeriodKind.month, from: DateTime(2027, 3, 7));
      expect(m2.from, DateTime(2027, 2, 7));
      expect(m2.to, DateTime(2027, 3, 6));
      final seasons = [
        MoneySeason(id: 'b', name: 'Vụ 2', start: DateTime(2026, 6, 1)),
        MoneySeason(id: 'a', name: 'Vụ 1', start: DateTime(2025, 6, 1), end: DateTime(2026, 5, 31)),
      ];
      expect(prev(MoneyPeriodKind.season, s: seasons).label, 'Vụ 1');
      expect(
          MoneyPeriod.previous(kind: MoneyPeriodKind.season, season: 1, now: now, seasons: seasons),
          isNull);
    });
  });  test('Recap.build: ca, việc, phân thuốc, chi, công, mưa, thu hoạch, ảnh', () {
    final span = MoneyPeriod.resolve(kind: MoneyPeriodKind.month, now: now);
    final prev = MoneyPeriod.previous(kind: MoneyPeriodKind.month, now: now);
    Shift sh(String id, DateTime d, ShiftStatus st, List<String> codes,
            {int? water}) =>
        Shift(
            id: id,
            name: id,
            date: d,
            status: st,
            workType: '',
            plot: '',
            workCodes: codes,
            waterMin: water);
    final r = Recap.build(
      span: span,
      prev: prev,
      shifts: [
        sh('a', DateTime(2026, 12, 1), ShiftStatus.done, ['phun_la', 'tuoi'],
            water: 90),
        sh('b', DateTime(2026, 12, 1), ShiftStatus.done, ['phun_la']),
        sh('c', DateTime(2026, 12, 3), ShiftStatus.inProgress, ['tuoi']),
        sh('d', DateTime(2026, 12, 20), ShiftStatus.planned, ['tuoi']),
        sh('e', DateTime(2026, 11, 20), ShiftStatus.done, ['tuoi']),
      ],
      costFacts: [
        CostFact(date: DateTime(2026, 12, 1), bucket: CostBucket.drug, amount: 300),
        CostFact(date: DateTime(2026, 12, 2), bucket: CostBucket.supply, amount: 100),
        CostFact(
            date: DateTime(2026, 12, 1),
            bucket: CostBucket.labor,
            amount: 400,
            name: 'An',
            units: 2),
        CostFact(
            date: DateTime(2026, 12, 3),
            bucket: CostBucket.labor,
            amount: 200,
            name: 'an ',
            units: 1),
        CostFact(date: DateTime(2026, 11, 5), bucket: CostBucket.drug, amount: 500),
      ],
      usedFacts: [
        CostFact(
            date: DateTime(2026, 12, 1),
            bucket: CostBucket.drug,
            amount: 150,
            itemId: 'k',
            name: 'Kali',
            qty: 2,
            unit: 'kg'),
        CostFact(
            date: DateTime(2026, 12, 3),
            bucket: CostBucket.drug,
            amount: 75,
            itemId: 'k',
            name: 'Kali',
            qty: 1,
            unit: 'kg'),
        CostFact(
            date: DateTime(2026, 11, 3),
            bucket: CostBucket.drug,
            amount: 999,
            itemId: 'x',
            name: 'Cũ'),
      ],
      expenses: [
        ExpenseEntry(id: 'x1', category: 'Điện', date: DateTime(2026, 12, 5), amount: 1000),
        ExpenseEntry(id: 'x2', category: 'Điện', date: DateTime(2026, 11, 5), amount: 500),
      ],
      weather: [
        RecapWeatherDay(DateTime(2026, 12, 1), tmin: 18, tmax: 29, rain: 12),
        RecapWeatherDay(DateTime(2026, 12, 2), tmin: 17, tmax: 31, rain: 0.4),
        RecapWeatherDay(DateTime(2026, 11, 2), tmin: 10, tmax: 40, rain: 50),
      ],
      harvest: [
        HarvestBatchView(
            id: 'h',
            seasonId: null,
            batchNo: 1,
            date: DateTime(2026, 12, 8),
            grades: const []),
      ],
      photoDates: [DateTime(2026, 12, 2), DateTime(2026, 11, 2)],
    );
    expect(r.shiftCount, 3);
    expect(r.workDays, 2);
    expect(r.planned, 1);
    expect(r.waterMin, 90);
    expect(r.topWork.first.count, 2); // Phun lá 2, Tưới 2
    expect(r.topWork.length, 2);
    expect(r.materials.single.qty, 3);
    expect(r.materials.single.amount, 225);
    expect(r.materials.single.unit, 'kg');
    expect([r.drug, r.supply, r.labor, r.other], [300, 100, 600, 1000]);
    expect(r.total, 2000);
    expect(r.prevTotal, 1000);
    expect(r.changePct, 100);
    expect(r.workers.single.label, 'An');
    expect(r.workers.single.qty, 3);
    expect(r.laborUnits, 3);
    expect(r.rain, closeTo(12.4, 1e-9));
    expect(r.rainyDays, 1);
    expect([r.tmin, r.tmax], [17, 31]);
    expect(r.photos, 1);
    expect(r.isEmpty, isFalse);
  });
}
