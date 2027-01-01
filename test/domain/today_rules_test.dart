import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/lunar.dart';
import 'package:farm_diary/domain/services/sun_times.dart';
import 'package:farm_diary/domain/services/today_rules.dart';
import 'package:flutter_test/flutter_test.dart';

Shift sh(String id, String name, DateTime d, ShiftStatus st,
        {List<String> codes = const []}) =>
    Shift(
      id: id,
      name: name,
      date: d,
      status: st,
      workType: '',
      plot: '',
      workCodes: codes,
    );

void main() {
  final now = DateTime(2026, 11, 26, 9);

  group('Âm lịch', () {
    test('mùng 1 Tết Bính Ngọ = 17/02/2026', () {
      final l = LunarDate.fromSolar(DateTime(2026, 2, 17));
      expect((l.day, l.month, l.year, l.leap), (1, 1, 2026, false));
      expect(l.canChiYear, 'Bính Ngọ');
    });

    test('Tết Ất Tỵ 29/01/2025; Giáp Thìn 10/02/2024', () {
      expect(LunarDate.fromSolar(DateTime(2025, 1, 29)).shortText, '1/1');
      expect(LunarDate.fromSolar(DateTime(2025, 1, 29)).canChiYear, 'Ất Tỵ');
      final t = LunarDate.fromSolar(DateTime(2024, 2, 10));
      expect(t.shortText, '1/1');
      expect(t.canChiYear, 'Giáp Thìn');
    });

    test('ngày cuối năm âm và Can Chi ngày 01/01/2000 = Mậu Ngọ', () {
      final l = LunarDate.fromSolar(DateTime(2026, 2, 16));
      expect(l.month, 12);
      expect(l.year, 2025);
      expect(LunarDate.fromSolar(DateTime(2000, 1, 1)).canChiDay, 'Mậu Ngọ');
    });

    test('26/11/2026 là ngày 17 tháng 10 âm lịch (Bính Ngọ)', () {
      final l = LunarDate.fromSolar(DateTime(2026, 11, 26));
      expect(l.year, 2026);
      expect(l.month, inInclusiveRange(10, 11));
      expect(l.day, inInclusiveRange(1, 30));
    });

    test('tháng nhuận được nhận ra (nhuận tháng 6 năm 2025)', () {
      // 2025: nhuận tháng 6 âm lịch, từ 25/07/2025 đến 22/08/2025.
      expect(LunarDate.fromSolar(DateTime(2025, 8, 1)).leap, isTrue);
      expect(LunarDate.fromSolar(DateTime(2025, 8, 1)).month, 6);
      expect(LunarDate.fromSolar(DateTime(2025, 9, 1)).leap, isFalse);
    });
  });

  group('Tiết khí', () {
    test('26/11/2026: Tiểu tuyết, tiết kế tiếp là Đại tuyết', () {
      final t = SolarTerm.on(DateTime(2026, 11, 26));
      expect(t.name, 'Tiểu tuyết');
      final (n, d) = SolarTerm.next(DateTime(2026, 11, 26));
      expect(n.name, 'Đại tuyết');
      expect(d, inInclusiveRange(9, 12));
    });

    test('21/12/2026 đã vào Đông chí; 20/03/2026 vào Xuân phân', () {
      expect(SolarTerm.on(DateTime(2026, 12, 23)).name, 'Đông chí');
      expect(SolarTerm.on(DateTime(2026, 3, 22)).name, 'Xuân phân');
    });
  });

  group('Mặt trời', () {
    test('Tây Nguyên cuối tháng 11: mọc ~5h50, lặn ~17h20', () {
      final s = SunTimes.of(DateTime(2026, 11, 26));
      expect(s.sunrise, inInclusiveRange(5 * 60 + 40, 6 * 60 + 10));
      expect(s.sunset, inInclusiveRange(17 * 60 + 5, 17 * 60 + 40));
      expect(s.noon, inInclusiveRange(11 * 60 + 25, 11 * 60 + 50));
      expect(s.daylight, inInclusiveRange(11 * 60, 11 * 60 + 40));
      expect(SunTimes.hhmm(5 * 60 + 7), '05:07');
    });
  });

  group('TodayRules', () {
    test('lời chào theo buổi; sau 18h xem ngày mai', () {
      expect(TodayRules.greeting(8), 'Chào buổi sáng');
      expect(TodayRules.greeting(12), 'Chào buổi trưa');
      expect(TodayRules.greeting(15), 'Chào buổi chiều');
      expect(TodayRules.greeting(20), 'Chào buổi tối');
      expect(TodayRules.sunDay(DateTime(2026, 11, 26, 17, 59)),
          DateTime(2026, 11, 26));
      expect(TodayRules.sunDay(DateTime(2026, 11, 26, 18)),
          DateTime(2026, 11, 27));
    });

    test('ca dự kiến: đang làm → chưa làm → đã làm hôm nay; 3 ca không trùng tên',
        () {
      final today = DateTime(2026, 11, 26);
      final shifts = [
        sh('1', 'Tưới 20p', DateTime(2026, 11, 28), ShiftStatus.planned),
        sh('2', 'Tưới 20p', DateTime(2026, 11, 27), ShiftStatus.planned),
        sh('3', 'Phun lá', DateTime(2026, 11, 27), ShiftStatus.planned),
        sh('4', 'Bỏ phân', today, ShiftStatus.inProgress),
        sh('5', 'Đánh cỏ', today, ShiftStatus.done),
        sh('6', 'Cắt cỏ cũ', DateTime(2026, 11, 20), ShiftStatus.done),
        sh('7', 'Dọn lá', DateTime(2026, 12, 1), ShiftStatus.planned),
      ];
      final up = TodayRules.upcoming(shifts, now);
      expect(up.map((s) => s.id), ['4', '2', '3', '1', '7', '5']);
      final three = TodayRules.distinctByName(up);
      expect(three.map((s) => s.id), ['4', '2', '3']);
      expect(TodayRules.distinctCount(up), 5);
    });

    test('ca trong tuần: Thứ Hai → Chủ Nhật', () {
      final w = TodayRules.inWeek([
        sh('a', 'x', DateTime(2026, 11, 22), ShiftStatus.done),
        sh('b', 'x', DateTime(2026, 11, 23), ShiftStatus.done),
        sh('c', 'x', DateTime(2026, 11, 29), ShiftStatus.planned),
        sh('d', 'x', DateTime(2026, 11, 30), ShiftStatus.planned),
      ], now);
      expect(w.map((s) => s.id), ['b', 'c']);
    });
  });

  group('Cách ly thuốc', () {
    test('còn cách ly: giữ lần dùng muộn nhất, bỏ hết hạn / ca tương lai', () {
      final rows = [
        PhiRow(
            itemName: 'Abamectin',
            phiDays: 7,
            shiftDate: DateTime(2026, 11, 22),
            shiftName: 'Phun lá'),
        PhiRow(
            itemName: 'Abamectin',
            phiDays: 7,
            shiftDate: DateTime(2026, 11, 25),
            shiftName: 'Phun lá 2'),
        PhiRow(
            itemName: 'Cũ',
            phiDays: 5,
            shiftDate: DateTime(2026, 11, 10),
            shiftName: 'x'),
        PhiRow(
            itemName: 'Sắp dùng',
            phiDays: 7,
            shiftDate: DateTime(2026, 11, 28),
            shiftName: 'x'),
        PhiRow(
            itemName: 'Không PHI',
            phiDays: 0,
            shiftDate: DateTime(2026, 11, 25),
            shiftName: 'x'),
      ];
      final a = Phi.compute(rows, now);
      expect(a, hasLength(1));
      expect(a.single.itemName, 'Abamectin');
      expect(a.single.until, DateTime(2026, 12, 2));
      expect(a.single.daysLeft, 6);
      expect(a.single.shiftName, 'Phun lá 2');
    });

    test('hết cách ly đúng ngày vẫn hiện (còn 0 ngày)', () {
      final a = Phi.compute([
        PhiRow(
            itemName: 'A',
            phiDays: 3,
            shiftDate: DateTime(2026, 11, 23),
            shiftName: 's'),
      ], now);
      expect(a.single.daysLeft, 0);
    });
  });

  group('Lịch tưới', () {
    test('theo giai đoạn: đến hạn / quá hạn / còn ngày', () {
      var a = Watering.advise(
          stage: GrowthStage.nuoiTrai,
          now: now,
          lastWater: DateTime(2026, 11, 25));
      expect(a.intervalDays, 2);
      expect(a.dueIn, 1);
      expect(a.headline, 'Còn 1 ngày đến hạn tưới');
      a = Watering.advise(
          stage: GrowthStage.nuoiTrai,
          now: now,
          lastWater: DateTime(2026, 11, 24));
      expect(a.headline, 'Hôm nay đến hạn tưới');
      a = Watering.advise(
          stage: GrowthStage.nuoiTrai,
          now: now,
          lastWater: DateTime(2026, 11, 20));
      expect(a.headline, 'Quá hạn tưới 4 ngày');
      expect(Watering.advise(stage: null, now: now).headline,
          'Chưa có ca tưới nào');
    });

    test('dòng nhắc: từ trước hạn 1 ngày, nhãn hạn và số phút', () {
      WaterAdvice at(int day, {double? rain}) => Watering.advise(
          stage: GrowthStage.nuoiTrai,
          now: now,
          lastWater: DateTime(2026, 11, day),
          rainMm: rain ?? 0,
          minutes: 40);
      expect(at(26).shouldRemind, isFalse);
      expect(at(25).shouldRemind, isTrue);
      expect(at(25).dueLabel, 'Ngày mai');
      expect(at(24).dueLabel, 'Hôm nay');
      expect(at(22).dueLabel, 'Quá hạn 2 ngày');
      expect(at(24).title, 'Tưới 40p');
      expect(at(24, rain: 15).detail, 'Có mưa 15 mm, có thể hoãn tưới');
      // Chưa từng ghi ca tưới: không biết hạn nên không nhắc.
      expect(
          Watering.advise(stage: GrowthStage.nuoiTrai, now: now).shouldRemind,
          isFalse);
    });

    test('số phút mặc định theo ca tưới gần nhất; đã có ca Tưới chờ làm', () {
      Shift w(String id, int day, ShiftStatus st, int? min) => Shift(
          id: id,
          name: 'Tưới',
          date: DateTime(2026, 11, day),
          status: st,
          workType: 'Tưới',
          plot: '',
          workCodes: const ['tuoi'],
          waterMin: min);
      final done = [
        w('1', 20, ShiftStatus.done, 25),
        w('2', 22, ShiftStatus.done, 45),
        w('3', 23, ShiftStatus.done, null),
      ];
      expect(Watering.defaultMinutes(const []), 30);
      expect(Watering.defaultMinutes(done), 45);
      expect(Watering.hasPending(done), isFalse);
      final plan = [...done, w('4', 27, ShiftStatus.planned, 90)];
      expect(Watering.defaultMinutes(plan), 45);
      expect(Watering.hasPending(plan), isTrue);
    });

    test('mưa lớn → hoãn; chu kỳ tùy chỉnh', () {
      final a = Watering.advise(
          stage: GrowthStage.tichTru,
          now: now,
          lastWater: DateTime(2026, 11, 10),
          rainMm: 22,
          intervalOverride: 7);
      expect(a.rainHold, isTrue);
      expect(a.intervalDays, 7);
      expect(a.headline, contains('hoãn tưới'));
    });

    test('ngày tưới gần nhất: chỉ "Tưới", không tính "Tưới phân"', () {
      final last = Watering.lastWatering([
        sh('1', 'a', DateTime(2026, 11, 20), ShiftStatus.done, codes: ['tuoi']),
        sh('2', 'b', DateTime(2026, 11, 24), ShiftStatus.done,
            codes: ['tuoi_phan']),
        sh('3', 'c', DateTime(2026, 11, 30), ShiftStatus.planned,
            codes: ['tuoi']),
        sh('4', 'd', DateTime(2026, 11, 25), ShiftStatus.done, codes: ['phun_la']),
      ], now);
      expect(last, DateTime(2026, 11, 20));
    });
  });

  group('Chu kỳ ra hoa & tuổi trái', () {
    test('chọn chu kỳ gần nhất; tuổi trái, cửa sổ thu hoạch +105…120', () {
      final s = CycleRules.current([
        CycleInfo(plotName: 'Cũ', bloomStart: DateTime(2025, 1, 1)),
        CycleInfo(
            plotName: 'Lô A',
            bloomStart: DateTime(2026, 7, 1),
            pollination: DateTime(2026, 8, 5)),
      ], now)!;
      expect(s.plotName, 'Lô A');
      expect(s.daysSinceBloom, 148);
      expect(s.fruitAge, 113);
      expect(s.harvestFrom, DateTime(2026, 11, 18));
      expect(s.harvestTo, DateTime(2026, 12, 3));
      expect(s.inHarvestWindow, isTrue);
      expect(s.progress, closeTo(113 / 120, 1e-9));
      expect(CycleRules.current(const [], now), isNull);
    });
  });
}
