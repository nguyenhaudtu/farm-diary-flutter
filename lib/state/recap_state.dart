import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/services/day.dart';
import '../domain/services/money_rules.dart';
import '../domain/services/recap_rules.dart';
import 'data_providers.dart';
import 'db_providers.dart';
import 'money_period.dart';
import 'settings/view_memory.dart';

/// Kỳ liền trước của kỳ đang chọn (Tuần / Tháng / Vụ / Tùy chỉnh) để so sánh.
final moneyPrevSpanProvider = Provider<DateSpan?>((ref) => ref
    .watch(moneyPeriodProvider)
    .previous(ref.watch(moneySeasonsProvider), DateTime.now()));

/// Vụ đang xem khi kỳ là Vụ (null: kỳ khác hoặc chưa có vụ).
final moneySeasonPickedProvider = Provider<MoneySeason?>((ref) {
  final p = ref.watch(moneyPeriodProvider);
  final seasons = ref.watch(moneySeasonsProvider);
  if (p.kind != MoneyPeriodKind.season || seasons.isEmpty) return null;
  return seasons[p.season.clamp(0, seasons.length - 1)];
});

/// Các mục Tổng kết đang ẩn (chỉ lưu trên máy).
class RecapHiddenNotifier extends Notifier<Set<RecapSection>> {
  static const kKey = 'ui.recap.hidden';

  @override
  Set<RecapSection> build() {
    final raw = ref.read(viewMemoryProvider).text(kKey) ?? '';
    return {
      for (final s in RecapSection.values)
        if (raw.split(',').contains(s.name)) s,
    };
  }

  void toggle(RecapSection s, bool show) {
    final next = {...state};
    show ? next.remove(s) : next.add(s);
    state = next;
    ref.read(viewMemoryProvider).setText(kKey, next.map((e) => e.name).join(','));
  }
}

final recapHiddenProvider =
    NotifierProvider<RecapHiddenNotifier, Set<RecapSection>>(
        RecapHiddenNotifier.new);

/// Thời tiết đã ghi (không gồm dự báo) — mưa / nhiệt độ cho Tổng kết.
final recapWeatherProvider = StreamProvider<List<RecapWeatherDay>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.weatherDaily)
        ..where((w) => w.deleted.equals(false) & w.isForecast.equals(false)))
      .watch()
      .map((rows) {
    final byDay = <DateTime, RecapWeatherDay>{};
    for (final r in rows) {
      byDay[Day.of(r.date)] =
          RecapWeatherDay(r.date, tmin: r.tmin, tmax: r.tmax, rain: r.rain);
    }
    return byDay.values.toList();
  });
});

/// Tổng kết theo kỳ chung của Thống kê.
final recapProvider = Provider<Recap>((ref) => Recap.build(
      span: ref.watch(moneySpanProvider),
      prev: ref.watch(moneyPrevSpanProvider),
      shifts: ref.watch(shiftsProvider),
      costFacts: ref.watch(statsCostFactsProvider),
      usedFacts: ref.watch(costFactsProvider),
      expenses: ref.watch(expensesProvider),
      weather: ref.watch(recapWeatherProvider).value ?? const [],
      harvest: ref.watch(harvestProvider),
      photoDates: [for (final p in ref.watch(photosProvider)) p.date],
    ));
