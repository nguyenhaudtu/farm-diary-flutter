import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/day_reminder.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:farm_diary/domain/services/shift_form_rules.dart';
import 'package:farm_diary/state/diary_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RecentWork: 6 loại gần nhất, bỏ loại đã ẩn, thiếu thì bù theo danh sách', () {
    DateTime d(int n) => DateTime(2026, 12, n);
    expect(
        RecentWork.codes([
          (d(1), ['a']),
          (d(9), ['c', 'an']),
          (d(5), ['b', 'c']),
        ], ['a', 'b', 'c', 'd', 'e', 'f', 'g']),
        ['c', 'b', 'a', 'd', 'e', 'f']);
    expect(RecentWork.codes(const [], ['a', 'b']), ['a', 'b']);
  });

  group('StageSuggest', () {
    final start = DateTime(2026, 1, 1);
    GrowthStage? at(DateTime d, {DateTime? poll}) => StageSuggest.suggest(
        date: d, seasonStart: start, pollinationDate: poll);

    test('theo tháng thứ N của vụ', () {
      expect(at(DateTime(2026, 1, 20)), GrowthStage.phucHoi);
      expect(at(DateTime(2026, 2, 28)), GrowthStage.phucHoi);
      expect(at(DateTime(2026, 3, 1)), GrowthStage.tichTru);
      expect(at(DateTime(2026, 4, 30)), GrowthStage.tichTru);
      expect(at(DateTime(2026, 5, 1)), GrowthStage.nuoiBong);
      expect(at(DateTime(2026, 7, 31)), GrowthStage.nuoiBong);
      expect(at(DateTime(2026, 8, 1)), GrowthStage.nuoiTrai);
      expect(at(DateTime(2026, 10, 31)), GrowthStage.nuoiTrai);
      expect(at(DateTime(2026, 11, 5)), GrowthStage.vaoCom);
    });

    test('tuổi trái ≥ 120 ngày → Thu hoạch; chưa tới thì theo tháng', () {
      final poll = DateTime(2026, 6, 1);
      expect(at(DateTime(2026, 9, 28), poll: poll), GrowthStage.nuoiTrai); // 119
      expect(at(DateTime(2026, 9, 29), poll: poll), GrowthStage.thuHoach); // 120
      expect(at(DateTime(2026, 5, 1), poll: poll), GrowthStage.nuoiBong);
    });

    test('thiếu dữ liệu vụ → null; trước ngày bắt đầu vụ → null', () {
      expect(StageSuggest.suggest(date: DateTime(2026, 5, 1)), isNull);
      expect(at(DateTime(2025, 12, 31)), isNull);
    });
  });

  group('WorkMaterials', () {
    test('Bỏ phân / Tưới phân → chỉ Phân bón gốc', () {
      expect(WorkMaterials.allowedGroups([WorkType.boPhan]),
          WorkMaterials.rootGroups);
      expect(WorkMaterials.allowedGroups([WorkType.boPhan, WorkType.tuoiPhan]),
          WorkMaterials.rootGroups);
    });

    test('Phun lá / Phun thân cành / Xử lý bệnh → Thuốc BVTV + Phân bón lá', () {
      expect(
          WorkMaterials.allowedGroups(
              [WorkType.phunLa, WorkType.phunThan, WorkType.xuLyBenh]),
          WorkMaterials.sprayGroups);
    });

    test('loại việc khác hoặc chưa chọn → không lọc; trộn gốc + phun → hợp', () {
      expect(WorkMaterials.allowedGroups([]), isNull);
      expect(WorkMaterials.allowedGroups([WorkType.phunLa, WorkType.tuoi]),
          isNull);
      expect(
          WorkMaterials.allowedGroups([WorkType.boPhan, WorkType.phunLa]),
          {...WorkMaterials.rootGroups, ...WorkMaterials.sprayGroups});
    });

    test('so nhóm không phân biệt dấu / hoa thường', () {
      expect(WorkMaterials.allows({'Phân bón gốc'}, 'phan bon goc'), isTrue);
      expect(WorkMaterials.allows({'Phân bón gốc'}, 'Thuốc BVTV'), isFalse);
      expect(WorkMaterials.allows(null, 'Bất kỳ'), isTrue);
    });
  });

  group('RecipeMix', () {
    const r1 = [('a', 2.0), ('b', 1.0)];
    const r2 = [('b', 0.5), ('c', 3.0)];

    test('vật tư trùng gộp 1 dòng, nhân số lần pha', () {
      final m = RecipeMix.merge(recipes: [
        const RecipeUseLines(r1, 2),
        const RecipeUseLines(r2, 3),
      ]);
      expect(m, [('a', 4.0), ('b', 3.5), ('c', 9.0)]);
    });

    test('đổi số lần pha tính lại từ đầu, không cộng dồn', () {
      final once = RecipeMix.merge(recipes: [const RecipeUseLines(r1, 1)]);
      final twice = RecipeMix.merge(recipes: [const RecipeUseLines(r1, 2)]);
      final back = RecipeMix.merge(recipes: [const RecipeUseLines(r1, 1)]);
      expect(once, [('a', 2.0), ('b', 1.0)]);
      expect(twice, [('a', 4.0), ('b', 2.0)]);
      expect(back, once);
    });

    test('dòng thêm tay cộng vào cuối / gộp với công thức; làm tròn số lẻ', () {
      final m = RecipeMix.merge(
        recipes: [
          const RecipeUseLines([('a', 0.1)], 3)
        ],
        manual: const [('a', 0.2), ('z', 1.0)],
      );
      expect(m, [('a', 0.5), ('z', 1.0)]);
    });
  });

  group('Lọc ca / WorkStats', () {
    final now = DateTime(2026, 11, 25); // Thứ Tư
    Shift s(String id, DateTime d, ShiftStatus st, List<String> codes,
            {int? water}) =>
        Shift(
          id: id,
          name: id,
          date: d,
          status: st,
          workType: codes.join(', '),
          plot: '',
          workCodes: codes,
          waterMin: water,
        );

    test('lọc theo khoảng ngày + trạng thái (Đã làm gồm Kết thúc sớm)', () {
      final shifts = [
        s('a', DateTime(2026, 11, 23), ShiftStatus.done, ['tuoi']),
        s('b', DateTime(2026, 11, 29), ShiftStatus.endedEarly, ['tuoi']),
        s('c', DateTime(2026, 11, 30), ShiftStatus.planned, ['tuoi']),
        s('d', DateTime(2026, 11, 24), ShiftStatus.planned, ['tuoi']),
      ];
      final week = MoneyPeriod.resolve(kind: MoneyPeriodKind.week, now: now);
      expect(
          shiftsInSpan(shifts, week, {ShiftStatus.done}).map((e) => e.id),
          ['a', 'b']);
      expect(
          shiftsInSpan(shifts, week,
              {ShiftStatus.inProgress, ShiftStatus.planned}).map((e) => e.id),
          ['d']);
    });
    test('chia mục theo trạng thái; ca quá hạn ở mọi kỳ', () {
      final shifts = [
        s('a', DateTime(2026, 11, 23), ShiftStatus.done, ['tuoi']),
        s('b', DateTime(2026, 11, 24), ShiftStatus.endedEarly, ['tuoi']),
        s('c', DateTime(2026, 11, 30), ShiftStatus.planned, ['tuoi']),
        s('d', DateTime(2026, 11, 24), ShiftStatus.planned, ['tuoi']),
        s('e', DateTime(2026, 9, 1), ShiftStatus.planned, ['tuoi']),
        s('f', now, ShiftStatus.planned, ['tuoi']),
      ];
      final g = groupByStatus(shifts);
      expect(g.keys, [ShiftStatus.planned, ShiftStatus.done]);
      expect(g[ShiftStatus.planned]!.map((e) => e.id), ['e', 'd', 'f', 'c']);
      expect(g[ShiftStatus.done]!.map((e) => e.id), ['b', 'a']);
      expect(overdueShifts(shifts, now).map((e) => e.id), ['e', 'd']);
    });
    test('thống kê: chỉ ca đã làm; ca nhiều việc tính cho từng loại; tưới', () {
      final shifts = [
        s('a', DateTime(2026, 11, 3), ShiftStatus.done, ['tuoi'], water: 30),
        s('b', DateTime(2026, 11, 4), ShiftStatus.endedEarly, ['tuoi', 'phun_la'],
            water: 60),
        s('c', DateTime(2026, 11, 5), ShiftStatus.planned, ['tuoi'], water: 99),
        s('d', DateTime(2026, 10, 5), ShiftStatus.done, ['tuoi'], water: 10),
        s('e', DateTime(2026, 11, 6), ShiftStatus.done, ['tuoi']),
      ];
      final done = shiftsInSpan(shifts,
          MoneyPeriod.resolve(kind: MoneyPeriodKind.month, now: now),
          {ShiftStatus.done});
      expect(done.map((e) => e.id), ['a', 'b', 'e']);
      final st = WorkStats.of(done);
      expect(st.byType, {'tuoi': 3, 'phun_la': 1});
      expect(st.waterCount, 2); // ca e không ghi phút
      expect(st.waterMinutes, 90);
      expect(st.waterAvg, 45);
    });
  });

  group('DayReminder', () {
    test('từ 22:00, chưa nhắc hôm nay, còn ca → nhắc', () {
      final d = DateTime(2026, 11, 30, 22, 5);
      expect(DayReminder.due(now: d, shownDay: null, pendingToday: 2), isTrue);
      expect(
          DayReminder.due(now: d, shownDay: '2026-11-29', pendingToday: 1),
          isTrue);
    });

    test('trước 22:00, đã nhắc, hoặc hết ca → không nhắc', () {
      expect(
          DayReminder.due(
              now: DateTime(2026, 11, 30, 21, 59),
              shownDay: null,
              pendingToday: 3),
          isFalse);
      final d = DateTime(2026, 11, 30, 23, 0);
      expect(DayReminder.due(now: d, shownDay: '2026-11-30', pendingToday: 3),
          isFalse);
      expect(DayReminder.due(now: d, shownDay: null, pendingToday: 0), isFalse);
    });

    test('hẹn giờ 22:00 kế tiếp', () {
      expect(DayReminder.nextAt(DateTime(2026, 11, 30, 9)),
          DateTime(2026, 11, 30, 22));
      expect(DayReminder.nextAt(DateTime(2026, 11, 30, 22)),
          DateTime(2026, 12, 1, 22));
    });
  });
}
