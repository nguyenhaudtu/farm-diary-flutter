import 'package:farm_diary/domain/models/money_entry.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/app_link.dart';
import 'package:farm_diary/domain/services/home_widget_rules.dart';
import 'package:farm_diary/ui/shell/home_widget_host.dart';
import 'package:farm_diary/ui/shell/quick_add.dart';
import 'package:farm_diary/state/navigation/app_tab.dart';
import 'package:flutter_test/flutter_test.dart';

Shift _shift(String id, DateTime d, ShiftStatus st, {String name = 'Ca'}) =>
    Shift(
      id: id,
      name: name,
      date: d,
      status: st,
      workType: 'Phun',
      plot: 'Lô A',
    );

void main() {
  final now = DateTime(2026, 12, 12, 9, 5);

  group('HomeWidgetRules', () {
    test('kiểu nền: Phẳng đặc, Kính trong dần nhưng không dưới 40%', () {
      expect(HomeWidgetRules.look(glass: false, clear: 1),
          {'w.glass': false, 'w.glassAlpha': 255});
      expect(HomeWidgetRules.look(glass: true, clear: 0)['w.glassAlpha'], 255);
      expect(HomeWidgetRules.look(glass: true, clear: 1)['w.glassAlpha'], 102);
    });

    test('thống kê tháng này: chi phí, công, nợ, ca đã làm', () {
      final d = HomeWidgetRules.build(
        now: now,
        shifts: [
          _shift('a', DateTime(2026, 12, 3), ShiftStatus.done),
          _shift('b', DateTime(2026, 12, 4), ShiftStatus.endedEarly),
          _shift('c', DateTime(2026, 11, 30), ShiftStatus.done),
          _shift('d', DateTime(2026, 12, 20), ShiftStatus.planned),
        ],
        labor: [
          LaborEntry(id: 'l1', worker: 'An', work: 'x',
              date: DateTime(2026, 12, 3), amount: 400000),
          LaborEntry(id: 'l2', worker: 'An', work: 'x',
              date: DateTime(2026, 11, 3), amount: 300000),
        ],
        payments: [
          PaymentEntry(id: 'p', worker: 'An',
              date: DateTime(2026, 11, 5), amount: 300000),
        ],
        costFacts: [
          CostFact(date: DateTime(2026, 12, 3), bucket: CostBucket.drug,
              amount: 800000),
          CostFact(date: DateTime(2026, 11, 3), bucket: CostBucket.drug,
              amount: 999000),
        ],
        expenses: [
          ExpenseEntry(id: 'e', category: 'Điện',
              date: DateTime(2026, 12, 1), amount: 400000),
        ],
      );
      expect(d['w.cost'], '1,2tr đ');
      expect(d['w.labor'], '400k đ');
      expect(d['w.owed'], '400k đ');
      expect(d['w.owedPos'], true);
      expect(d['w.done'], '2');
      expect(d['w.updated'], 'Cập nhật 09:05');
      // Chi tiết thêm khi widget to.
      expect(d['w.costSub'], 'Tháng trước 999k đ');
      expect(d['w.laborSub'], '1 công');
      expect(d['w.owedSub'], '1 người');
      expect(d['w.doneSub'], 'Còn 1 ca chưa xong');
      expect(d['w.partCount'], 2);
      expect(d['w.p0.name'], 'Phân thuốc');
      expect(d['w.p0.val'], '800k đ');
      expect(d['w.p0.pct'], 67);
      expect(d['w.p1.pct'], 33);
      expect(d['w.p2.name'], '');
    });

    test('ca hôm nay: Đang làm trước, giới hạn 8 dòng', () {
      final shifts = [
        for (var i = 0; i < 10; i++)
          _shift('s$i', DateTime(2026, 12, 12),
              i == 3 ? ShiftStatus.inProgress : ShiftStatus.planned,
              name: 'Ca $i'),
        _shift('x', DateTime(2026, 12, 11), ShiftStatus.planned),
      ];
      final d = HomeWidgetRules.build(
        now: now,
        shifts: shifts,
        labor: const [],
        payments: const [],
        costFacts: const [],
        expenses: const [],
        materials: const {'s3': 'NPK 20 kg · Ridomil 2 gói'},
      );
      expect(d['w.shiftCount'], 8);
      expect(d['w.shiftTotal'], 10);
      expect(d['w.s0.mat'], 'NPK 20 kg · Ridomil 2 gói');
      expect(d['w.s1.mat'], '');
      expect(d['w.s0.id'], 's3');
      expect(d['w.s0.code'], 'inProgress');
      expect(d['w.s0.sub'], 'Phun · Lô A');
      expect(d['w.moreTpl'], '+{0} ca khác');
      expect(d['w.daySub'], '10 ca · còn 10 chưa xong');
    });

    test('tiết khí đang diễn ra, tiết kế tiếp và âm lịch', () {
      final k = HomeWidgetRules.termKeys(now);
      expect(k['w.term'], 'Tiết Đại tuyết');
      expect(k['w.termNext'], contains('Đông chí sau 10 ngày'));
      expect(k['w.termNext'], startsWith('Âm lịch '));
    });

    test('không có ca, không có thời tiết', () {
      final d = HomeWidgetRules.build(
        now: now,
        shifts: const [],
        labor: const [],
        payments: const [],
        costFacts: const [],
        expenses: const [],
      );
      expect(d['w.shiftCount'], 0);
      expect(d['w.daySub'], 'Hôm nay chưa có ca');
      expect(d['w.wxIcon'], 'none');
      expect(d['w.owedPos'], false);
    });

    test('biểu tượng và chữ thời tiết', () {
      expect(
          HomeWidgetRules.weatherIcon(
              const WidgetWeather(tmin: 20, tmax: 31, rain: 0, rainProb: 10)),
          'sun');
      expect(
          HomeWidgetRules.weatherIcon(
              const WidgetWeather(tmin: 20, tmax: 26, rain: 4.2)),
          'rain');
      expect(
          HomeWidgetRules.weatherIcon(
              const WidgetWeather(tmin: 20, tmax: 27, rain: 0)),
          'cloud');
      final k = HomeWidgetRules.weatherKeys(const WidgetWeather(
          tmin: 19.6, tmax: 28.2, rain: 3.4, rainProb: 70, now: 24.4));
      expect(k['w.wxTemp'], '20° – 28°');
      expect(k['w.wxNow'], '24°');
      expect(k['w.wxRain'], 'Mưa 3.4 mm · 70%');
    });
  });

  group('WidgetLink', () {
    test('đọc lệnh từ widget', () {
      final add = WidgetLink.parse(Uri.parse('farmdiary://widget/add/drug'));
      expect(add, isA<WidgetAdd>());
      expect((add! as WidgetAdd).action, QuickAddAction.pesticide);
      expect((WidgetLink.parse(Uri.parse('farmdiary://widget/add/shift'))!
              as WidgetAdd)
          .action, QuickAddAction.addShift);
      expect((WidgetLink.parse(Uri.parse('farmdiary://widget/stats'))!
              as WidgetTab)
          .tab, AppTab.stats);
      final s = WidgetLink.parse(Uri.parse('farmdiary://widget/shift?id=a%20b'));
      expect((s! as WidgetShift).id, 'a b');
      // Đường dẫn trong thông báo.
      expect(WidgetLink.parse(Uri.parse(AppLink.remind)), isA<WidgetRemind>());
      expect(
          (WidgetLink.parse(Uri.parse(AppLink.shift('a b&c')))! as WidgetShift)
              .id,
          'a b&c');
      expect(WidgetLink.parse(Uri.parse('https://x.vn/add/shift')), isNull);
      expect(WidgetLink.parse(null), isNull);
    });
  });
}
