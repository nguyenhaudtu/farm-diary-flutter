import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Cổng thông báo hệ thống (Android). Tách khỏi plugin để kiểm thử.
abstract class NotificationPort {
  /// Chuẩn bị kênh thông báo. Trả `false` nếu nền tảng không hỗ trợ.
  Future<bool> init();

  /// Xin quyền hiện thông báo (Android 13+). Trả `true` nếu được phép.
  Future<bool> requestPermission();

  /// Hẹn một thông báo duy nhất vào [at] (thay thế lần hẹn trước).
  /// [link] (`AppLink`): trang mở ra khi bấm vào thông báo.
  Future<void> scheduleReminder(DateTime at, String title, String body,
      {String? link});

  Future<void> cancelReminder();

  /// Hẹn một thông báo riêng (mã [id]) vào [at]: dùng cho "Nhắc lại ca".
  Future<void> scheduleOnce(int id, DateTime at, String title, String body,
      {String? link});

  /// Hủy thông báo riêng mã [id] (đã hẹn bằng [scheduleOnce]).
  Future<void> cancelOnce(int id);

  /// Hiện ngay (nút "Gửi thử thông báo").
  Future<void> showNow(String title, String body, {String? link});

  /// Đường dẫn của thông báo được bấm khi app đang chạy.
  Stream<String> get taps;

  /// Đường dẫn của thông báo đã mở app (app đang tắt); `null` nếu mở cách khác.
  Future<String?> launchLink();
}

/// Mã thông báo ổn định theo id ca (không phụ thuộc lần chạy).
int shiftNotificationId(String shiftId) {
  var h = 0;
  for (final c in shiftId.codeUnits) {
    h = (h * 31 + c) & 0xFFFFF;
  }
  return 3000 + h;
}

/// Cài đặt thật bằng `flutter_local_notifications` (múi giờ +7).
class LocalNotificationPort implements NotificationPort {
  LocalNotificationPort({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;
  final _taps = StreamController<String>.broadcast();

  static const reminderId = 2200;
  static const channelId = 'day_reminder';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      'Nhắc ca làm hằng ngày',
      channelDescription: 'Nhắc cập nhật các ca làm chưa xong trong ngày',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> init() async {
    if (!_supported) return false;
    if (_ready) return true;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (r) {
        final link = r.payload;
        if (link != null && link.isNotEmpty) _taps.add(link);
      },
    );
    return _ready = true;
  }

  @override
  Future<bool> requestPermission() async {
    if (!await init()) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? false;
  }

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<String?> launchLink() async {
    if (!await init()) return null;
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d != null && d.didNotificationLaunchApp
        ? d.notificationResponse?.payload
        : null;
  }

  @override
  Future<void> scheduleReminder(DateTime at, String title, String body,
      {String? link}) async {
    if (!await init()) return;
    await _plugin.zonedSchedule(
      id: reminderId,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: _details,
      // Báo gần đúng giờ (có thể lệch vài phút), không cần quyền báo thức chính xác.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: link,
    );
  }

  @override
  Future<void> scheduleOnce(
      int id, DateTime at, String title, String body,
      {String? link}) async {
    if (!await init()) return;
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: link,
    );
  }

  @override
  Future<void> cancelReminder() async {
    if (!await init()) return;
    await _plugin.cancel(id: reminderId);
  }

  @override
  Future<void> cancelOnce(int id) async {
    if (!await init()) return;
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> showNow(String title, String body, {String? link}) async {
    if (!await init()) return;
    await _plugin.show(
      id: reminderId + 1,
      title: title,
      body: body,
      notificationDetails: _details,
      payload: link,
    );
  }
}
