import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';
import '../models/money_entry.dart';
import '../models/shift.dart';
import 'day.dart';
import 'lunar.dart';
import 'money_rules.dart';

/// Thời tiết một ngày cho widget (lấy từ cache Open-Meteo hoặc `weather_daily`).
class WidgetWeather {
  const WidgetWeather({this.tmin, this.tmax, this.rain, this.rainProb, this.now});

  final double? tmin;
  final double? tmax;
  final double? rain;
  final int? rainProb;

  /// Nhiệt độ hiện tại (chỉ khi cache còn mới).
  final double? now;
}

/// Số liệu cho 3 widget màn hình chính (Android). Khóa dạng `w.*`, giá trị
/// là chuỗi đã định dạng sẵn — phần Kotlin chỉ việc gán vào ô chữ.
abstract final class HomeWidgetRules {
  /// Số dòng ca tối đa ghi cho widget Hôm nay (hiện mấy dòng tùy cỡ widget).
  static const maxShifts = 8;

  /// Ca trong ngày của [now]: Đang làm → Chưa làm → Đã làm → Kết thúc sớm.
  static List<Shift> todayShifts(List<Shift> shifts, DateTime now) => [
        for (final s in shifts)
          if (Day.same(s.date, now)) s,
      ]..sort((a, b) {
          final c = a.status.sortOrder.compareTo(b.status.sortOrder);
          return c != 0 ? c : a.name.compareTo(b.name);
        });

  /// Kiểu nền theo Cài đặt › Giao diện. Android không làm mờ được hình nền phía
  /// sau widget nên Kính giữ độ đậm tối thiểu 40% cho chữ còn đọc được.
  static Map<String, Object> look({required bool glass, required double clear}) => {
        'w.glass': glass,
        'w.glassAlpha':
            glass ? (255 * (1 - clear.clamp(0.0, 1.0) * 0.6)).round() : 255,
      };

  static Map<String, Object> build({
    required DateTime now,
    required List<Shift> shifts,
    required List<LaborEntry> labor,
    required List<PaymentEntry> payments,
    required List<CostFact> costFacts,
    required List<ExpenseEntry> expenses,
    WidgetWeather? weather,

    /// Id ca → phân thuốc, vật tư theo thứ tự pha (hiện khi widget đủ lớn).
    Map<String, String> materials = const {},
  }) {
    final span = MoneyPeriod.resolve(kind: MoneyPeriodKind.month, now: now);
    final cost = CostStats.of(facts: costFacts, expenses: expenses, span: span);
    final workers =
        LaborLedger.byWorker(labor: labor, payments: payments, span: span);
    final earned = workers.fold<int>(0, (s, w) => s + w.earned);
    final owed = workers.fold<int>(0, (s, w) => s + (w.owed > 0 ? w.owed : 0));
    final done = shifts
        .where((s) =>
            (s.status == ShiftStatus.done ||
                s.status == ShiftStatus.endedEarly) &&
            span.contains(s.date))
        .length;

    final todo = shifts
        .where((s) => s.status.isPending && span.contains(s.date))
        .length;
    final units = workers.fold<double>(
        0, (s, w) => s + w.labor.fold<double>(0, (t, l) => t + l.units));
    final debtors = workers.where((w) => w.owed > 0).length;
    final before = CostStats.of(
        facts: costFacts,
        expenses: expenses,
        span: MoneyPeriod.resolve(
            kind: MoneyPeriodKind.month,
            now: now,
            from: DateTime(now.year, now.month - 1)));
    final parts = [
      (CostBucket.drug.label, cost.drug),
      (CostBucket.supply.label, cost.supply),
      (CostBucket.labor.label, cost.labor),
      ('Khác'.tr, cost.other),
    ].where((p) => p.$2 > 0).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));

    final todays = todayShifts(shifts, now);
    final pending = todays.where((s) => s.status.isPending).length;

    String two(int v) => v.toString().padLeft(2, '0');
    final data = <String, Object>{
      'w.updated': 'Cập nhật {0}'.trf(['${two(now.hour)}:${two(now.minute)}']),
      // Thống kê tháng này.
      'w.statTitle': span.label,
      'w.cost': VnFormat.moneyCompact(cost.total),
      'w.labor': VnFormat.moneyCompact(earned),
      'w.owed': VnFormat.moneyCompact(owed),
      'w.owedPos': owed > 0,
      'w.done': '$done',
      // Dòng phụ và cơ cấu chi phí: hiện khi widget đủ lớn.
      'w.costSub':
          'Tháng trước {0}'.trf([VnFormat.moneyCompact(before.total)]),
      'w.laborSub': '{0} công'.trf([VnFormat.number(units)]),
      'w.owedSub': debtors == 0 ? 'Đã trả hết'.tr : '{0} người'.trf([debtors]),
      'w.doneSub': 'Còn {0} ca chưa xong'.trf([todo]),
      'w.partCount': parts.length,
      for (var i = 0; i < 4; i++) ...{
        'w.p$i.name': i < parts.length ? parts[i].$1 : '',
        'w.p$i.val':
            i < parts.length ? VnFormat.moneyCompact(parts[i].$2) : '',
        'w.p$i.pct': i < parts.length && cost.total > 0
            ? (parts[i].$2 * 100 / cost.total).round()
            : 0,
      },
      'w.lCost': 'Chi phí'.tr,
      'w.lLabor': 'Tiền công'.tr,
      'w.lOwed': 'Còn nợ'.tr,
      'w.lDone': 'Ca đã làm'.tr,
      // Thêm nhanh.
      'w.aShift': 'Thêm ca'.tr,
      'w.aDrug': 'Phân thuốc'.tr,
      'w.aSupply': 'Vật tư'.tr,
      // Hôm nay.
      'w.dayTitle': '${VnFormat.weekdayLong(now)}, ${VnFormat.dayMonth(now)}',
      'w.daySub': todays.isEmpty
          ? 'Hôm nay chưa có ca'.tr
          : pending == 0
              ? '{0} ca · đã xong'.trf([todays.length])
              : '{0} ca · còn {1} chưa xong'.trf([todays.length, pending]),
      ...weatherKeys(weather),
      ...termKeys(now),
      'w.shiftCount': todays.length > maxShifts ? maxShifts : todays.length,
      'w.shiftTotal': todays.length,
      // Kotlin thay {0} bằng số ca không đủ chỗ hiện.
      'w.moreTpl': '+{0} ca khác'.tr,
    };
    for (var i = 0; i < maxShifts; i++) {
      final s = i < todays.length ? todays[i] : null;
      data['w.s$i.id'] = s?.id ?? '';
      data['w.s$i.name'] = s?.displayName ?? '';
      data['w.s$i.sub'] = s == null
          ? ''
          : [s.workType, s.plot].where((x) => x.trim().isNotEmpty).join(' · ');
      data['w.s$i.mat'] = s == null ? '' : materials[s.id] ?? '';
      data['w.s$i.status'] = s?.status.label ?? '';
      data['w.s$i.code'] = s?.status.name ?? '';
    }
    return data;
  }

  /// Tiết khí đang diễn ra, tiết kế tiếp và ngày âm lịch.
  static Map<String, Object> termKeys(DateTime now) {
    final (next, days) = SolarTerm.next(now);
    final lunar = LunarDate.fromSolar(now);
    return {
      'w.term': 'Tiết {0}'.trf([SolarTerm.on(now).name]),
      'w.termNext': [
        'Âm lịch {0}/{1}'.trf([lunar.day, lunar.month]),
        '{0} sau {1} ngày'.trf([next.name, days]),
      ].join(' · '),
    };
  }

  /// Biểu tượng thời tiết: `rain`, `sun`, `cloud` hoặc `none` (chưa có số liệu).
  static String weatherIcon(WidgetWeather? w) {
    if (w == null || (w.tmax == null && w.rain == null)) return 'none';
    if ((w.rain ?? 0) >= 1 || (w.rainProb ?? 0) >= 60) return 'rain';
    if ((w.tmax ?? 0) >= 30 && (w.rainProb ?? 0) < 30) return 'sun';
    return 'cloud';
  }

  static Map<String, Object> weatherKeys(WidgetWeather? w) {
    String deg(double? v) => v == null ? '–' : '${v.round()}°';
    final icon = weatherIcon(w);
    if (icon == 'none') {
      return {
        'w.wxIcon': icon,
        'w.wxTemp': '',
        'w.wxNow': '',
        'w.wxRain': 'Chưa có thời tiết'.tr,
      };
    }
    final rain = w!.rain ?? 0;
    final parts = <String>[
      if (rain >= 0.1) 'Mưa {0} mm'.trf([rain.toStringAsFixed(rain < 10 ? 1 : 0)])
      else 'Không mưa'.tr,
      if (w.rainProb != null && w.rainProb! > 0) '${w.rainProb}%',
    ];
    return {
      'w.wxIcon': icon,
      'w.wxTemp': '${deg(w.tmin)} – ${deg(w.tmax)}',
      'w.wxNow': w.now == null ? '' : deg(w.now),
      'w.wxRain': parts.join(' · '),
    };
  }
}
