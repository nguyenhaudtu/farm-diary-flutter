import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/app_database.dart';
import '../domain/models/farm_enums.dart';
import '../domain/services/day.dart';
import '../core/i18n/i18n.dart';
import 'data_providers.dart';
import 'db_providers.dart';

/// Dữ liệu phụ của một ngày trong trang Kỷ niệm (ngoài ca làm, thu hoạch, chi).
class MemoryExtra {
  const MemoryExtra({
    this.reminders = const [],
    this.weather,
    this.cycleEvents = const [],
  });

  final List<ReminderRow> reminders;
  final WeatherDailyRow? weather;

  /// Mốc chu kỳ: "Bắt đầu ra hoa (Vườn A)", "Thụ phấn (Vườn A)".
  final List<String> cycleEvents;
}

/// Nhắc việc, thời tiết và mốc chu kỳ của [day] (đã chuẩn về 0h).
final memoryExtraProvider =
    FutureProvider.autoDispose.family<MemoryExtra, DateTime>((ref, day) async {
  ref.watch(shiftsStreamProvider);
  final db = ref.watch(appDatabaseProvider);
  final next = Day.add(day, 1);

  final rem = await (db.select(db.reminders)
        ..where((r) =>
            r.deleted.equals(false) &
            r.dueDate.isBiggerOrEqualValue(day) &
            r.dueDate.isSmallerThanValue(next)))
      .get();

  final wt = await (db.select(db.weatherDaily)
        ..where((w) =>
            w.deleted.equals(false) &
            w.date.isBiggerOrEqualValue(day) &
            w.date.isSmallerThanValue(next))
        ..limit(1))
      .get();

  final cq = db.select(db.cycles).join([
    leftOuterJoin(db.plots, db.plots.id.equalsExp(db.cycles.plotId)),
  ])
    ..where(db.cycles.deleted.equals(false));
  final events = <String>[];
  for (final r in await cq.get()) {
    final c = r.readTable(db.cycles);
    final plot = r.readTableOrNull(db.plots)?.name;
    String tag(String t) => plot == null || plot.isEmpty ? t : '$t ($plot)';
    final b = c.bloomStartDate;
    final p = c.pollinationDate;
    if (b != null && Day.same(b, day)) events.add(tag('Bắt đầu ra hoa'.tr));
    if (p != null && Day.same(p, day)) events.add(tag('Thụ phấn'.tr));
  }

  return MemoryExtra(
    reminders: [
      for (final r in rem)
        if (r.type != ReminderType.keHoach) r,
    ],
    weather: wt.isEmpty ? null : wt.first,
    cycleEvents: events,
  );
});
