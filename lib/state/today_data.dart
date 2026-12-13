import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local/app_database.dart';
import '../domain/models/farm_enums.dart';
import '../domain/services/day.dart';
import '../domain/services/sun_times.dart';
import '../domain/services/today_rules.dart';
import 'data_providers.dart';
import 'db_providers.dart';
import '../core/i18n/i18n.dart';

/// Thời tiết ngày (bảng `weather_daily`): hôm qua → 7 ngày tới, cũ → mới.
final weatherRowsProvider = StreamProvider<List<WeatherDailyRow>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final from = Day.add(Day.of(DateTime.now()), -1);
  return (db.select(db.weatherDaily)
        ..where((w) =>
            w.deleted.equals(false) & w.date.isBiggerOrEqualValue(from))
        ..orderBy([(w) => OrderingTerm.asc(w.date)]))
      .watch();
});

/// Vị trí vườn (`garden.lat`, `garden.lng`, `garden.place`); chưa khai báo
/// thì dùng Tây Nguyên mặc định.
class GardenLocation {
  const GardenLocation({
    this.lat = SunTimes.defaultLat,
    this.lng = SunTimes.defaultLng,
    this.place = 'Tây Nguyên',
    this.declared = false,
  });

  final double lat;
  final double lng;
  final String place;
  final bool declared;
}

final gardenLocationProvider = StreamProvider<GardenLocation>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.settings)
        ..where((s) =>
            s.id.isIn(['garden.lat', 'garden.lng', 'garden.place', 'lat', 'lon']) &
            s.deleted.equals(false)))
      .watch()
      .map((rows) {
    final m = {for (final r in rows) r.id: r.value};
    double? num(String? v) =>
        v == null ? null : double.tryParse(v.replaceAll('"', ''));
    // Khóa của Code12.gs (lat, lon) dùng khi chưa khai báo garden.*.
    final lat = num(m['garden.lat']) ?? num(m['lat']);
    final lng = num(m['garden.lng']) ?? num(m['lon']);
    final place = m['garden.place']?.replaceAll('"', '');
    return GardenLocation(
      lat: lat ?? SunTimes.defaultLat,
      lng: lng ?? SunTimes.defaultLng,
      place: place == null || place.isEmpty ? 'Tây Nguyên'.tr : place,
      declared: lat != null && lng != null,
    );
  });
});

/// Thuốc còn trong thời gian cách ly (tính lại khi ca / kho đổi).
final phiAlertsProvider = FutureProvider.autoDispose<List<PhiAlert>>((ref) async {
  ref.watch(shiftsStreamProvider);
  ref.watch(stockItemsStreamProvider);
  final db = ref.watch(appDatabaseProvider);
  final rows = await db.customSelect(
    'SELECT i.name AS n, i.phi_days AS p, s.date AS d, s.title AS t '
    'FROM shift_items m '
    'JOIN items i ON i.id = m.item_id '
    'JOIN shifts s ON s.id = m.shift_id '
    "WHERE m.deleted = 0 AND i.deleted = 0 AND s.deleted = 0 "
    "AND s.status != 'planned' AND i.phi_days > 0",
    readsFrom: {db.shiftItems, db.items, db.shifts},
  ).get();
  return Phi.compute([
    for (final r in rows)
      PhiRow(
        itemName: r.read<String>('n'),
        phiDays: r.read<int>('p'),
        shiftDate: r.read<DateTime>('d'),
        shiftName: r.read<String>('t'),
      ),
  ], DateTime.now());
});

/// Chu kỳ ra hoa hiện tại + tuổi trái.
final cycleStatusProvider = StreamProvider<CycleStatus?>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final q = db.select(db.cycles).join([
    leftOuterJoin(db.plots, db.plots.id.equalsExp(db.cycles.plotId)),
  ])
    ..where(db.cycles.deleted.equals(false));
  return q.watch().map((rows) => CycleRules.current([
        for (final r in rows)
          CycleInfo(
            plotName: r.readTableOrNull(db.plots)?.name ?? 'Chu kỳ'.tr,
            bloomStart: r.readTable(db.cycles).bloomStartDate,
            pollination: r.readTable(db.cycles).pollinationDate,
          ),
      ], DateTime.now()));
});

/// Giai đoạn gợi ý cho hôm nay (theo vụ / chu kỳ).
final currentStageProvider = FutureProvider.autoDispose<GrowthStage?>((ref) {
  ref.watch(shiftsStreamProvider);
  return ref.watch(shiftRepositoryProvider).suggestStage(DateTime.now());
});

/// Chu kỳ tưới tùy chỉnh theo giai đoạn (`garden.waterDays.<mã>`), nếu có.
final waterIntervalProvider =
    FutureProvider.autoDispose.family<int?, GrowthStage?>((ref, stage) async {
  if (stage == null) return null;
  final v = await ref
      .watch(settingsRepositoryProvider)
      .get<num>('garden.waterDays.${stage.code}');
  return v?.toInt();
});
