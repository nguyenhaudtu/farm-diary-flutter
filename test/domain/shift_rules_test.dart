import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/day.dart';
import 'package:farm_diary/domain/services/shift_rules.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime d(int day) => DateTime(2026, 11, day);

ShiftState st(String id, int day, ShiftStatus s, {ShiftSeries? ser}) =>
    ShiftState(id: id, date: d(day), status: s, series: ser);

ShiftSeries ser(int i, int n, {bool useLeft = false, bool more = true}) =>
    ShiftSeries(id: 's', i: i, n: n, useLeft: useLeft, more: more);

/// Chuỗi 5 ca 22–26/11 với trạng thái cho trước.
List<ShiftState> chain(List<ShiftStatus> statuses, {int from = 22}) => [
      for (var i = 0; i < statuses.length; i++)
        st('c${i + 1}', from + i, statuses[i], ser: ser(i + 1, statuses.length)),
    ];

Map<String, ShiftState> updates(List<ShiftOp> ops) => {
      for (final op in ops)
        if (op is UpdateShiftOp) op.next.id: op.next,
    };

Set<String> removed(List<ShiftOp> ops) => {
      for (final op in ops)
        if (op is RemoveShiftOp) op.id,
    };

const p = ShiftStatus.planned;
const ip = ShiftStatus.inProgress;
const dn = ShiftStatus.done;
const ee = ShiftStatus.endedEarly;

void main() {
  final today = d(24);

  group('Trừ kho theo trạng thái', () {
    test('chỉ Chưa làm là không trừ kho', () {
      expect(ShiftRules.deductsStock(st('a', 24, p)), isFalse);
      expect(ShiftRules.deductsStock(st('a', 24, ip)), isTrue);
      expect(ShiftRules.deductsStock(st('a', 24, dn)), isTrue);
      expect(ShiftRules.deductsStock(st('a', 24, ee)), isTrue);
    });

    test('ca thứ 2+ "dùng phần còn lại" mà không pha thêm → không trừ kho', () {
      expect(
          ShiftRules.deductsStock(
              st('a', 24, ip, ser: ser(2, 3, useLeft: true, more: false))),
          isFalse);
      expect(
          ShiftRules.deductsStock(
              st('a', 24, ip, ser: ser(2, 3, useLeft: true, more: true))),
          isTrue);
      // Ca đầu chuỗi luôn trừ kho dù tick nhầm.
      expect(
          ShiftRules.deductsStock(
              st('a', 24, ip, ser: ser(1, 3, useLeft: true, more: false))),
          isTrue);
    });
  });

  group('Ngày mặc định & ca tương lai', () {
    test('trước 21h → hôm nay; từ 21h → ngày mai', () {
      expect(ShiftRules.defaultNewShiftDate(now: DateTime(2026, 11, 26, 20, 59)),
          d(26));
      expect(ShiftRules.defaultNewShiftDate(now: DateTime(2026, 11, 26, 21)),
          d(27));
      expect(ShiftRules.defaultNewShiftDate(now: DateTime(2026, 11, 30, 22)),
          DateTime(2026, 12, 1));
    });

    test('đang xem ngày khác ở Nhật ký → dùng ngày đó', () {
      expect(
          ShiftRules.defaultNewShiftDate(
              now: DateTime(2026, 11, 26, 22), diarySelectedDay: d(20)),
          d(20));
    });

    test('ca tương lai luôn Chưa làm', () {
      expect(ShiftRules.normalizeStatus(d(25), dn, today), p);
      expect(ShiftRules.normalizeStatus(d(24), ip, today), ip);
      expect(() => ShiftRules.setStatus(st('a', 25, p), ip, today),
          throwsA(isA<ShiftRuleException>()));
      // Về Chưa làm thì luôn được.
      expect(updates(ShiftRules.setStatus(st('a', 25, p), p, today))['a']!.status,
          p);
    });

    test('hoàn thành ca quá hạn vào ngày chọn', () {
      final op = ShiftRules.completeOn(st('a', 20, p), d(22), today);
      expect(Day.same(op.next.date, d(22)), isTrue);
      expect(op.next.status, dn);
      expect(() => ShiftRules.completeOn(st('a', 20, p), d(25), today),
          throwsA(isA<ShiftRuleException>()));
    });
  });

  group('Tạo chuỗi ca dài ngày', () {
    test('5 ngày từ 22/11, hôm nay 24/11, Đang làm', () {
      final plan = ShiftRules.seriesPlan(
          start: d(22), n: 5, status: ip, today: today);
      expect([for (final (day, _) in plan) day.day], [22, 23, 24, 25, 26]);
      expect([for (final (_, s) in plan) s], [dn, dn, ip, p, p]);
    });

    test('tạo ở Chưa làm thì các ngày đã qua vẫn Chưa làm', () {
      final plan = ShiftRules.seriesPlan(
          start: d(23), n: 3, status: p, today: today);
      expect([for (final (_, s) in plan) s], [p, p, p]);
    });

    test('số ngày 1…60', () {
      expect(
          () => ShiftRules.seriesPlan(start: d(1), n: 61, status: p, today: today),
          throwsA(isA<ShiftRuleException>()));
    });

    test('nhãn chuỗi như bản PWA', () {
      expect(ser(1, 5).tag, ' (5 ngày - ca đầu tiên)');
      expect(ser(3, 5).tag, ' (5 ngày - ca thứ 3)');
      expect(ser(5, 5).tag, ' (5 ngày - ca cuối cùng)');
      expect(ser(1, 1).tag, '');
    });
  });

  group('Kết thúc sớm', () {
    test('ca đang làm → Kết thúc sớm, bỏ các ca Chưa làm phía sau', () {
      final c = chain([dn, dn, ip, p, p]);
      final ops = ShiftRules.setStatus(c[2], ee, today, members: c);
      expect(updates(ops)['c3']!.status, ee);
      expect(removed(ops), {'c4', 'c5'});
    });

    test('ca cuối / ca lẻ không Kết thúc sớm được', () {
      final c = chain([dn, ip]);
      expect(() => ShiftRules.setStatus(c[1], ee, today, members: c),
          throwsA(isA<ShiftRuleException>()));
      expect(() => ShiftRules.setStatus(st('a', 24, ip), ee, today),
          throwsA(isA<ShiftRuleException>()));
    });
  });

  group('Chưa làm hôm nay (dời lịch)', () {
    test('dời ca này + các ca Chưa làm phía sau 1 ngày', () {
      final c = chain([dn, dn, ip, p, p]);
      final u = updates(ShiftRules.slip(c[2], today, members: c));
      expect(u.keys, {'c3', 'c4', 'c5'});
      expect([for (final k in ['c3', 'c4', 'c5']) u[k]!.date.day], [25, 26, 27]);
      expect(u['c3']!.status, p); // Đang làm → về Chưa làm (hoàn kho)
    });

    test('ca quá hạn → sang ngày mai', () {
      final u = updates(ShiftRules.slip(st('a', 20, p), today));
      expect(Day.same(u['a']!.date, d(25)), isTrue);
    });
  });

  group('Mốc 23h', () {
    test('ngày đã khép sổ: trước 23h là hôm qua, từ 23h là hôm nay', () {
      expect(ShiftRules.lastClosedDay(DateTime(2026, 11, 24, 22, 59)), d(23));
      expect(ShiftRules.lastClosedDay(DateTime(2026, 11, 24, 23)), d(24));
    });

    test('23h: Đang làm → Đã làm, Chưa làm dời sang ngày sau', () {
      final r = ShiftRules.rollover(
        shifts: [st('a', 24, ip), st('b', 24, p), st('c', 25, p)],
        now: DateTime(2026, 11, 24, 23, 5),
      );
      final u = updates(r.ops);
      expect(u['a']!.status, dn);
      expect(Day.same(u['b']!.date, d(25)), isTrue);
      expect(u.containsKey('c'), isFalse);
      expect(r.processedThrough, d(24));
    });

    test('mở app sau nhiều ngày: ca cũ chưa làm dời về sau ngày khép sổ', () {
      final r = ShiftRules.rollover(
        shifts: [st('a', 18, p), st('b', 20, ip)],
        now: DateTime(2026, 11, 24, 8),
      );
      final u = updates(r.ops);
      expect(Day.same(u['a']!.date, d(24)), isTrue);
      expect(u['b']!.status, dn);
    });

    test('dời ca Chưa làm quá hạn kéo theo các ca Chưa làm phía sau trong chuỗi',
        () {
      // Chuỗi 22–26: ca 1 Đã làm, ca 2 (23/11) lỡ chưa làm, ca 3–5 Chưa làm.
      final c = chain([dn, p, p, p, p]).where((s) => s.status == p).toList();
      final r = ShiftRules.rollover(
          shifts: c, now: DateTime(2026, 11, 24, 23, 30)); // khép sổ 24/11
      final u = updates(r.ops);
      // 23 → 25 (k = 2): cả chuỗi phía sau dời 2 ngày, mỗi ca một lần.
      expect({for (final e in u.entries) e.key: e.value.date.day},
          {'c2': 25, 'c3': 26, 'c4': 27, 'c5': 28});
      expect(r.ops.length, 4);
    });

    test('ca Đang làm trong chuỗi không bị kéo theo', () {
      final c = chain([p, ip, p], from: 23);
      final r =
          ShiftRules.rollover(shifts: c, now: DateTime(2026, 11, 24, 23, 30));
      final u = updates(r.ops);
      expect(u['c1']!.date.day, 25); // 23 → 25
      expect(u['c2']!.status, dn); // 24 Đang làm → Đã làm
      expect(u['c3']!.date.day, 27); // kéo theo 25 → 27
    });

    test('ca tương lai lỡ ở Đang làm → Chưa làm, kể cả khi đã chốt ngày', () {
      final r = ShiftRules.rollover(
        shifts: [st('a', 26, ip), st('b', 24, ip)],
        now: DateTime(2026, 11, 24, 10),
        closeDay: false,
      );
      final u = updates(r.ops);
      expect(u.keys, {'a'});
      expect(u['a']!.status, p);
    });

    test('trước 23h không đụng tới ca hôm nay', () {
      final r = ShiftRules.rollover(
        shifts: [st('a', 24, ip), st('b', 24, p)],
        now: DateTime(2026, 11, 24, 22),
      );
      expect(r.ops, isEmpty);
    });
  });

  test('gợi ý giai đoạn theo tháng của vụ / tuổi trái', () {
    final start = DateTime(2026, 1, 10);
    GrowthStage at(DateTime day) =>
        ShiftRules.suggestStage(day: day, seasonStart: start);
    expect(at(DateTime(2026, 2, 1)), GrowthStage.phucHoi);
    expect(at(DateTime(2026, 4, 1)), GrowthStage.tichTru);
    expect(at(DateTime(2026, 6, 15)), GrowthStage.nuoiBong);
    expect(at(DateTime(2026, 9, 15)), GrowthStage.nuoiTrai);
    expect(at(DateTime(2026, 12, 15)), GrowthStage.vaoCom);
    expect(
      ShiftRules.suggestStage(
        day: DateTime(2026, 11, 26),
        seasonStart: start,
        pollinationDate: DateTime(2026, 7, 29),
      ),
      GrowthStage.thuHoach,
    );
  });
}
