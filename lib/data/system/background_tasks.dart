import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../core/i18n/i18n.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/app_link.dart';
import '../../domain/services/day.dart';
import '../../domain/services/day_reminder.dart';
import '../../domain/services/shift_rules.dart';
import '../local/app_database.dart';
import '../weather/weather_service.dart';
import 'home_widget_sync.dart';
import 'notification_port.dart';

/// Số ca Chưa làm / Đang làm trong ngày [day].
Future<int> pendingShiftsOn(AppDatabase db, DateTime day) async {
  final rows = await (db.select(db.shifts)
        ..where((s) =>
            s.deleted.equals(false) &
            s.status.isInValues([ShiftStatus.planned, ShiftStatus.inProgress])))
      .get();
  return rows.where((s) => Day.same(s.date, day)).length;
}

/// Việc chạy lúc 23h khi app tắt: hẹn lại thông báo nhắc ca kế tiếp. Không sửa
/// dữ liệu (chạy nền không đồng bộ được → dễ ghi đè bản mới ở máy khác). Dùng chung cho tác vụ nền và test.
Future<void> runDailyCloseJob(
  AppDatabase db,
  NotificationPort port, {
  required bool remindOn,
  required int remindMinutes,
  DateTime? now,
}) async {
  final clock = now ?? DateTime.now();
  if (!remindOn) {
    await port.cancelReminder();
    return;
  }
  final today = await pendingShiftsOn(db, clock);
  final at = DayReminder.scheduleTarget(
      now: clock, pendingToday: today, minutes: remindMinutes);
  final pending = await pendingShiftsOn(db, at);
  await port.scheduleReminder(
      at, 'Nhật ký nông nghiệp', DayReminder.notificationBody(pending),
      link: AppLink.remind);
}

const kDailyCloseTask = 'dailyClose';
const kWidgetTask = 'widgetRefresh';

/// Tọa độ vườn đã khai báo (`garden.lat/lng`, hoặc `lat/lon` của Code12.gs).
Future<(double, double)?> _gardenLatLng(AppDatabase db) async {
  final rows = await (db.select(db.settings)
        ..where((s) =>
            s.id.isIn(['garden.lat', 'garden.lng', 'lat', 'lon']) &
            s.deleted.equals(false)))
      .get();
  final m = {for (final r in rows) r.id: r.value};
  double? num(String? v) =>
      v == null ? null : double.tryParse(v.replaceAll('"', ''));
  final lat = num(m['garden.lat']) ?? num(m['lat']);
  final lng = num(m['garden.lng']) ?? num(m['lon']);
  return lat == null || lng == null ? null : (lat, lng);
}

/// Làm mới widget màn hình chính khi app tắt: tải lại thời tiết (cache quá
/// hạn, vườn đã có tọa độ) rồi ghi số liệu mới.
Future<void> runWidgetJob(AppDatabase db, SharedPreferences prefs) async {
  final lang = AppLang.fromCode(prefs.getString(LanguageController.key));
  I18n.lang = lang ??
      (PlatformDispatcher.instance.locale.languageCode == 'vi'
          ? AppLang.vi
          : AppLang.en);
  final loc = await _gardenLatLng(db);
  if (loc != null) await WeatherService(db: db).load(loc.$1, loc.$2);
  await HomeWidgetSync.refresh(db, prefs: prefs);
}

/// Điểm vào của tác vụ nền (workmanager) — chạy ở isolate riêng.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    final db = AppDatabase.open();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (task == kWidgetTask) {
        await runWidgetJob(db, prefs);
        return true;
      }
      await runDailyCloseJob(
        db,
        LocalNotificationPort(),
        remindOn: prefs.getBool('ui.dayRemind.on') ?? true,
        remindMinutes:
            prefs.getInt('ui.dayRemind.at') ?? DayReminder.defaultMinutes,
      );
      // Sau 23h: widget Hôm nay sang trạng thái mới.
      await HomeWidgetSync.refresh(db, prefs: prefs);
      return true;
    } on Object catch (e, st) {
      debugPrint('Tác vụ nền $task lỗi: $e\n$st');
      return false;
    } finally {
      await db.close();
    }
  });
}

/// Đăng ký chốt sổ định kỳ mỗi ngày sau mốc 23h và làm mới widget mỗi giờ (Android).
abstract final class BackgroundTasks {
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Lần chạy đầu: 23:05 gần nhất (sau mốc chốt 23h).
  static Duration firstDelay(DateTime now) {
    var t = DateTime(now.year, now.month, now.day, ShiftRules.closingHour, 5);
    if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
    return t.difference(now);
  }

  static Future<void> register() async {
    if (!supported) return;
    try {
      await Workmanager().initialize(backgroundDispatcher);
      await Workmanager().registerPeriodicTask(
        'farm-diary-daily-close',
        kDailyCloseTask,
        frequency: const Duration(hours: 24),
        initialDelay: firstDelay(DateTime.now()),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
      await Workmanager().registerPeriodicTask(
        'farm-diary-widget',
        kWidgetTask,
        frequency: const Duration(hours: 1),
        // Không chạy ngay lúc mở app lần đầu (app đang tạo CSDL).
        initialDelay: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.notRequired),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } on Object catch (e) {
      debugPrint('Không đăng ký được tác vụ nền: $e');
    }
  }
}
