import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/format/vn_format.dart';
import '../../core/theme/glass_style.dart';
import '../../domain/models/money_entry.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/day.dart';
import '../../domain/services/home_widget_rules.dart';
import '../local/app_database.dart';
import '../repositories/farm_queries.dart';
import '../weather/weather_service.dart';

/// Ghi số liệu cho widget màn hình chính (Android) và yêu cầu vẽ lại.
/// Dùng chung cho app đang mở và tác vụ nền (isolate riêng, không Riverpod).
abstract final class HomeWidgetSync {
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _pkg = 'vn.farmdiary.farmoducer.widget';

  /// Lớp `AppWidgetProvider` của 3 widget (khớp AndroidManifest).
  static const providers = [
    '$_pkg.StatsWidgetProvider',
    '$_pkg.QuickAddWidgetProvider',
    '$_pkg.TodayWidgetProvider',
  ];

  /// Khóa chọn cách tính chi phí ở Thống kê (0 = Đã mua, 1 = Đã dùng).
  static const _basisKey = 'ui.view.stats.basis';

  /// Kiểu Kính / Phẳng và độ trong suốt của app (khớp `AppSettings`).
  static const _glassKey = 'ui.glass';
  static const _clearKey = 'ui.glass.clear';

  /// Đọc DB + cache thời tiết → bộ khóa `w.*`.
  static Future<Map<String, Object>> load(
    AppDatabase db, {
    SharedPreferences? prefs,
    DateTime? now,
  }) async {
    final clock = now ?? DateTime.now();
    final q = FarmQueries(db);
    final shifts = await q.watchShifts().first;
    final labor = await q.watchLabor().first;
    final payments = await q.watchPayments().first;
    final expenses = await q.watchExpenses().first;
    final facts = await q.watchCostFacts().first;
    final byPurchase = (prefs?.getInt(_basisKey) ?? 0) == 0;
    final List<CostFact> costFacts = byPurchase
        ? [
            for (final f in facts)
              if (f.bucket == CostBucket.labor) f,
            ...await q.watchPurchaseFacts().first,
          ]
        : facts;
    final look = HomeWidgetRules.look(
      glass: prefs?.getBool(_glassKey) ?? true,
      clear: prefs?.getDouble(_clearKey) ?? GlassStyle.defaultClear,
    );
    return {
      ...look,
      ...HomeWidgetRules.build(
        now: clock,
        shifts: shifts,
        labor: labor,
        payments: payments,
        costFacts: costFacts,
        expenses: expenses,
        weather: await _weather(db, clock),
        materials: await _materials(q, HomeWidgetRules.todayShifts(shifts, clock)),
      ),
    };
  }

  /// Phân thuốc, vật tư của các ca hôm nay theo thứ tự pha.
  static Future<Map<String, String>> _materials(
      FarmQueries q, List<Shift> todays) async {
    final out = <String, String>{};
    for (final s in todays.take(HomeWidgetRules.maxShifts)) {
      final lines = await q.watchShiftLines(s.id).first;
      out[s.id] = [
        for (final m in lines.materials)
          '${m.itemName} ${VnFormat.number(m.qty)} ${m.unit}'.trim(),
      ].join(' · ');
    }
    return out;
  }

  /// Thời tiết hôm nay: cache Open-Meteo, thiếu thì bảng `weather_daily`.
  static Future<WidgetWeather?> _weather(AppDatabase db, DateTime now) async {
    final snap = await WeatherService(db: db).cached();
    final day = snap?.on(now);
    if (day != null) {
      final fresh = now.difference(snap!.fetchedAt) < const Duration(hours: 2);
      return WidgetWeather(
        tmin: day.tmin,
        tmax: day.tmax,
        rain: day.rain,
        rainProb: day.rainProb,
        now: fresh ? snap.tempNow : null,
      );
    }
    final today = Day.of(now);
    final rows = await (db.select(db.weatherDaily)
          ..where((w) => w.deleted.equals(false)))
        .get();
    for (final r in rows) {
      if (Day.same(r.date, today)) {
        return WidgetWeather(tmin: r.tmin, tmax: r.tmax, rain: r.rain);
      }
    }
    return null;
  }

  /// Ghi khóa và vẽ lại cả 3 widget. Lỗi (chưa có widget nào) thì bỏ qua.
  static Future<void> push(Map<String, Object> data) async {
    if (!supported) return;
    try {
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData<Object>(e.key, e.value);
      }
      for (final p in providers) {
        await HomeWidget.updateWidget(qualifiedAndroidName: p);
      }
    } on Object catch (e) {
      debugPrint('Không cập nhật được widget: $e');
    }
  }

  static Future<void> refresh(AppDatabase db, {SharedPreferences? prefs}) async {
    if (!supported) return;
    await push(await load(db, prefs: prefs));
  }
}
