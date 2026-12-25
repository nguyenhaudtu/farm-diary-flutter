import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';
import '../models/money_entry.dart';
import '../models/shift.dart';
import 'day.dart';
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
  /// Số dòng ca tối đa ghi cho widget Hôm nay.
  static const maxShifts = 6;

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

    final today = Day.of(now);
    final todays = [
      for (final s in shifts)
        if (Day.same(s.date, today)) s,
    ]..sort((a, b) {
        final c = a.status.sortOrder.compareTo(b.status.sortOrder);
        return c != 0 ? c : a.name.compareTo(b.name);
      });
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
      'w.shiftCount': todays.length > maxShifts ? maxShifts : todays.length,
      'w.shiftMore': todays.length > maxShifts
          ? '+{0} ca khác'.trf([todays.length - maxShifts])
          : '',
    };
    for (var i = 0; i < maxShifts; i++) {
      final s = i < todays.length ? todays[i] : null;
      data['w.s$i.id'] = s?.id ?? '';
      data['w.s$i.name'] = s?.displayName ?? '';
      data['w.s$i.sub'] = s == null
          ? ''
          : [s.workType, s.plot].where((x) => x.trim().isNotEmpty).join(' · ');
      data['w.s$i.status'] = s?.status.label ?? '';
      data['w.s$i.code'] = s?.status.name ?? '';
    }
    return data;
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
