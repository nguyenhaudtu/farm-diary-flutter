import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/system/notification_port.dart';
import '../domain/models/shift.dart';
import '../domain/services/app_link.dart';
import '../domain/services/day.dart';
import '../domain/services/day_reminder.dart';
import 'data_providers.dart';
import 'settings/app_settings.dart';
import '../core/i18n/i18n.dart';

/// Cổng thông báo hệ thống; test ghi đè bằng bản giả.
final notificationPortProvider =
    Provider<NotificationPort>((ref) => LocalNotificationPort());

/// Bật / tắt thông báo hệ thống (test tắt để không gọi plugin).
final systemNotificationsEnabledProvider = Provider<bool>((ref) => true);

/// Hẹn thông báo nhắc ca làm bằng hệ thống (hiện cả khi app đã tắt).
/// Hẹn lại khi mở app, khi quay lại app, khi đổi giờ / bật tắt và khi số ca
/// chờ trong ngày đổi. Việc hẹn tiếp lúc app tắt do tác vụ nền 23h đảm nhiệm.
class DayReminderScheduler with WidgetsBindingObserver {
  DayReminderScheduler(this._ref);

  final Ref _ref;
  bool _started = false;
  ProviderSubscription<Object?>? _subs;
  ProviderSubscription<Object?>? _subs2;

  void start() {
    if (_started || !_ref.read(systemNotificationsEnabledProvider)) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _subs = _ref.listen(
      appSettingsProvider.select(
          (s) => (s.dayRemindOn, s.dayRemindMinutes, s.remindChannel)),
      (a, b) => unawaited(reschedule()),
    );
    _subs2 = _ref.listen(
      shiftsProvider.select((l) => (
            _pendingIn(l),
            l
                .where((x) => x.status.isPending)
                .map((x) => '${x.id}@${x.date.millisecondsSinceEpoch}:${x.name}')
                .join('|')
          )),
      (a, b) => unawaited(reschedule()),
    );
    unawaited(reschedule());
  }

  static int _pendingIn(List<Shift> shifts, [DateTime? on]) {
    final today = Day.of(on ?? DateTime.now());
    return shifts
        .where((s) => s.status.isPending && Day.same(s.date, today))
        .length;
  }

  int _pendingToday() => _pendingIn(_ref.read(shiftsProvider));

  static const _kShiftIds = 'sys.shiftNotifIds';

  /// Thông báo riêng từng ca Chưa làm / Đang làm (7h sáng ngày của ca) khi
  /// kênh nhắc có "Thông báo app"; hủy khi ca xong / xóa / đổi ngày / đổi kênh.
  Future<void> _syncShiftNotifs(AppSettings s, NotificationPort port) async {
    final prefs = _ref.read(sharedPreferencesProvider);
    final old = (prefs.getString(_kShiftIds) ?? '')
        .split(',')
        .where((e) => e.isNotEmpty)
        .map(int.parse)
        .toSet();
    final now = DateTime.now();
    final want = <int, Shift>{};
    if (s.remindByApp) {
      for (final sh in _ref.read(shiftsProvider)) {
        if (!sh.status.isPending) continue;
        final at = DateTime(sh.date.year, sh.date.month, sh.date.day, 7);
        if (at.isAfter(now)) want[shiftNotificationId(sh.id)] = sh;
      }
    }
    for (final id in old.difference(want.keys.toSet())) {
      await port.cancelOnce(id);
    }
    for (final e in want.entries) {
      final d = e.value.date;
      await port.scheduleOnce(
        e.key,
        DateTime(d.year, d.month, d.day, 7),
        'Nhắc ca làm'.tr,
        'Hôm nay cần làm: {0}'.trf([e.value.name]),
        link: AppLink.shift(e.value.id),
      );
    }
    await prefs.setString(_kShiftIds, want.keys.join(','));
  }

  Future<void> reschedule() async {
    if (!_started) return;
    final s = _ref.read(appSettingsProvider);
    final port = _ref.read(notificationPortProvider);
    try {
      await _syncShiftNotifs(s, port);
    } on Object catch (e) {
      debugPrint('ShiftNotifs: $e');
    }
    try {
      if (!s.dayRemindOn) {
        await port.cancelReminder();
        return;
      }
      final pending = _pendingToday();
      final at = DayReminder.scheduleTarget(
          now: DateTime.now(),
          pendingToday: pending,
          minutes: s.dayRemindMinutes);
      final atPending = _pendingIn(_ref.read(shiftsProvider), at);
      await port.scheduleReminder(
        at,
        'Nhật ký nông nghiệp'.tr,
        DayReminder.notificationBody(atPending),
        link: AppLink.remind,
      );
    } on Object catch (e) {
      debugPrint('DayReminderScheduler: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(reschedule());
  }

  void dispose() {
    _started = false;
    _subs?.close();
    _subs2?.close();
    WidgetsBinding.instance.removeObserver(this);
  }
}

final dayReminderSchedulerProvider = Provider<DayReminderScheduler>((ref) {
  final s = DayReminderScheduler(ref);
  ref.onDispose(s.dispose);
  return s;
});