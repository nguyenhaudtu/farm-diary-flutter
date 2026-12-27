import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/system/background_tasks.dart';
import 'package:farm_diary/data/system/notification_port.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/day_reminder.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePort implements NotificationPort {
  DateTime? at;
  String? body;
  String? reminderLink;
  bool cancelled = false;
  final shown = <String>[];

  @override
  Future<bool> init() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> scheduleReminder(DateTime at, String title, String body,
      {String? link}) async {
    this.at = at;
    this.body = body;
    reminderLink = link;
    cancelled = false;
  }

  @override
  Future<void> cancelReminder() async {
    at = null;
    cancelled = true;
  }

  final once = <int, DateTime>{};
  final links = <int, String>{};
  @override
  Future<void> scheduleOnce(int id, DateTime at, String title, String body,
      {String? link}) async {
    once[id] = at;
    if (link != null) links[id] = link;
  }
  @override
  Future<void> cancelOnce(int id) async {
    once.remove(id);
  }
  @override
  Future<void> showNow(String title, String body, {String? link}) async =>
      shown.add(body);

  final tapped = StreamController<String>.broadcast();
  String? launchedBy;
  @override
  Stream<String> get taps => tapped.stream;
  @override
  Future<String?> launchLink() async => launchedBy;
}

void main() {
  group('DayReminder', () {
    test('giờ nhắc tùy chỉnh', () {
      final d = DateTime(2026, 11, 30, 21, 30);
      expect(DayReminder.hhmm(22 * 60), '22:00');
      expect(DayReminder.hhmm(6 * 60 + 5), '06:05');
      expect(DayReminder.due(now: d, shownDay: null, pendingToday: 2, minutes: 21 * 60), isTrue);
      expect(DayReminder.due(now: d, shownDay: null, pendingToday: 2), isFalse);
      expect(DayReminder.nextAt(d, minutes: 21 * 60 + 45), DateTime(2026, 11, 30, 21, 45));
      expect(DayReminder.nextAt(d, minutes: 21 * 60), DateTime(2026, 12, 1, 21));
    });

    test('hẹn thông báo: hôm nay hết ca thì dời sang mai', () {
      final d = DateTime(2026, 11, 30, 9);
      expect(DayReminder.scheduleTarget(now: d, pendingToday: 3), DateTime(2026, 11, 30, 22));
      expect(DayReminder.scheduleTarget(now: d, pendingToday: 0), DateTime(2026, 12, 1, 22));
      final late = DateTime(2026, 11, 30, 22, 30);
      expect(DayReminder.scheduleTarget(now: late, pendingToday: 0), DateTime(2026, 12, 1, 22));
      expect(DayReminder.notificationBody(2), contains('2 ca'));
      expect(DayReminder.notificationBody(0), contains('Đến giờ'));
    });
  });

  group('Chốt sổ 23h khi app tắt', () {
    late AppDatabase db;
    setUp(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      db = AppDatabase(NativeDatabase.memory());
    });
    tearDown(() => db.close());

    Future<void> shift(String id, DateTime date, ShiftStatus st) =>
        db.into(db.shifts).insert(ShiftsCompanion.insert(
            id: id, date: date, title: id, status: st));

    test('đếm ca chờ theo ngày', () async {
      await shift('a', DateTime(2026, 11, 30), ShiftStatus.planned);
      await shift('b', DateTime(2026, 11, 30), ShiftStatus.done);
      await shift('c', DateTime(2026, 12, 1), ShiftStatus.inProgress);
      expect(await pendingShiftsOn(db, DateTime(2026, 11, 30, 15)), 1);
      expect(await pendingShiftsOn(db, DateTime(2026, 12, 1)), 1);
    });

    test('chốt rồi hẹn thông báo 22:00 hôm sau kèm số ca chờ', () async {
      await shift('a', DateTime(2030, 12, 1), ShiftStatus.planned);
      final port = FakePort();
      await runDailyCloseJob(db, port,
          remindOn: true,
          remindMinutes: DayReminder.defaultMinutes,
          now: DateTime(2030, 11, 30, 23, 5));
      expect(port.at, DateTime(2030, 12, 1, 22));
      expect(port.body, contains('1 ca'));
    });

    test('tắt nhắc → hủy thông báo', () async {
      final port = FakePort();
      await runDailyCloseJob(db, port,
          remindOn: false,
          remindMinutes: DayReminder.defaultMinutes,
          now: DateTime(2026, 11, 30, 23, 5));
      expect(port.cancelled, isTrue);
    });

    test('lần chạy đầu của tác vụ nền: 23:05', () {
      expect(BackgroundTasks.firstDelay(DateTime(2026, 11, 30, 9)),
          const Duration(hours: 14, minutes: 5));
      expect(BackgroundTasks.firstDelay(DateTime(2026, 11, 30, 23, 30)),
          const Duration(hours: 23, minutes: 35));
    });
  });
}