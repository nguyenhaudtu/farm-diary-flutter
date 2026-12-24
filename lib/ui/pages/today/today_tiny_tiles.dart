import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/local/app_database.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/services/day.dart';
import '../../../domain/services/lunar.dart';
import '../../../domain/services/money_rules.dart';
import '../../../domain/services/sun_times.dart';
import '../../../domain/services/today_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/money_period.dart';
import '../../../state/navigation/detail_state.dart';
import '../../../state/today_data.dart';
import '../../../state/today_stats.dart';
import '../../../state/weather_state.dart';
import '../../details/master_detail.dart';
import '../../details/today_stats_detail.dart';
import '../../widgets/glass.dart';

/// Ô Hôm nay dạng hẹp (1 cột): biểu tượng, tiêu đề, một số lớn và dòng phụ.
/// Ô 1×1 chỉ hiện số chính; từ 1×2 trở lên thêm các dòng chi tiết.
class TinyCard extends StatelessWidget {
  const TinyCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.h,
    this.sub,
    this.more = const [],
    this.valueColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final String? sub;
  final List<String> more;
  final int h;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant, fontSize: 12);
    return ClippedCard(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(icon, size: 16, color: scheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ]),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(value,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: h >= 2 ? 34 : 28,
                            fontWeight: FontWeight.w800,
                            color: valueColor)),
                  ),
                ),
              ),
              if (sub != null)
                Text(sub!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: muted),
              if (h >= 2)
                for (final m in more)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(m,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: muted),
                  ),
              if (h >= 2) const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

WeatherDailyRow? _on(List<WeatherDailyRow> rows, DateTime d) {
  for (final r in rows) {
    if (Day.same(r.date, d)) return r;
  }
  return null;
}

class TinyGreeting extends ConsumerWidget {
  const TinyGreeting({super.key, required this.h});

  final int h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final snap = ref.watch(weatherControllerProvider).snapshot;
    final place =
        ref.watch(gardenLocationProvider).value?.place ?? 'Tây Nguyên'.tr;
    final today = _on(rows, now);
    final temp = snap?.tempNow ?? today?.tmean ?? today?.tmax;
    final rain = today?.rain ?? 0;
    return TinyCard(
      icon: rain >= 1 ? Icons.grain_rounded : Icons.wb_sunny_outlined,
      title: TodayRules.greeting(now.hour),
      value: temp == null ? '--' : '${temp.round()}°C',
      sub: 'Mưa {0} mm'.trf([VnFormat.number(rain)]),
      more: [place],
      h: h,
    );
  }
}

class TinyLunar extends StatelessWidget {
  const TinyLunar({super.key, required this.h});

  final int h;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final lunar = LunarDate.fromSolar(now);
    final term = SolarTerm.on(now);
    return TinyCard(
      icon: Icons.calendar_month_outlined,
      title: VnFormat.weekdayLong(now),
      value: '${now.day}/${now.month}',
      sub: 'Âm {0}/{1}'.trf([lunar.day, lunar.month]),
      more: [
        'Tiết khí '.tr + term.name,
        'Năm {0}'.trf([lunar.canChiYear]),
      ],
      h: h,
    );
  }
}

class TinySun extends ConsumerWidget {
  const TinySun({super.key, required this.h});

  final int h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final day = TodayRules.sunDay(now);
    final loc = ref.watch(gardenLocationProvider).value ?? const GardenLocation();
    final sun = SunTimes.of(day, lat: loc.lat, lng: loc.lng);
    final w = _on(ref.watch(weatherRowsProvider).value ?? const [], day);
    return TinyCard(
      icon: Icons.wb_twilight_outlined,
      title: 'Bình minh'.tr,
      value: SunTimes.hhmm(sun.sunrise),
      sub: 'Hoàng hôn {0}'.trf([SunTimes.hhmm(sun.sunset)]),
      more: [
        'Nắng đỉnh {0}'.trf([SunTimes.hhmm(sun.noon)]),
        w == null
            ? 'Chưa có dữ liệu mưa'.tr
            : 'Mưa {0} mm'.trf([VnFormat.number(w.rain ?? 0)]),
      ],
      h: h,
    );
  }
}

class TinyWater extends ConsumerWidget {
  const TinyWater({super.key, required this.h});

  final int h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final stage = ref.watch(currentStageProvider).value;
    final override = ref.watch(waterIntervalProvider(stage)).value;
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final rain = [
      _on(rows, now)?.rain ?? 0,
      _on(rows, Day.add(now, 1))?.rain ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    final advice = Watering.advise(
      stage: stage,
      now: now,
      lastWater: Watering.lastWatering(ref.watch(shiftsProvider), now),
      rainMm: rain,
      intervalOverride: override,
    );
    final due = advice.dueIn;
    final overdue = (due ?? 1) <= 0 && !advice.rainHold;
    return TinyCard(
      icon: Icons.water_drop_outlined,
      title: 'Lịch tưới'.tr,
      value: due == null
          ? '—'
          : (due <= 0 ? 'Hôm nay'.tr : '{0} ngày'.trf([due])),
      valueColor: overdue ? context.appColors.stockOut : null,
      sub: advice.headline,
      more: [
        'Chu kỳ {0} ngày'.trf([advice.intervalDays]),
        advice.lastWater == null
            ? 'chưa tưới'.tr
            : 'tưới gần nhất {0}'.trf([VnFormat.dayMonth(advice.lastWater!)]),
      ],
      h: h,
    );
  }
}

class TinyWeather extends ConsumerWidget {
  const TinyWeather({super.key, required this.h});

  final int h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final today = Day.of(DateTime.now());
    final t = _on(rows, today);
    String range(WeatherDailyRow? r) => r?.tmin == null || r?.tmax == null
        ? '--'
        : '${r!.tmin!.round()}–${r.tmax!.round()}°';
    String line(int i) {
      final d = Day.add(today, i);
      final r = _on(rows, d);
      return '${VnFormat.weekdayShort(d)} ${range(r)} · ${(r?.rain ?? 0).round()} mm';
    }

    return TinyCard(
      icon: (t?.rain ?? 0) >= 3 ? Icons.cloud_outlined : Icons.wb_sunny_outlined,
      title: 'Thời tiết'.tr,
      value: range(t),
      sub: 'Mưa {0} mm'.trf([VnFormat.number(t?.rain ?? 0)]),
      more: [line(1), line(2), line(3)],
      h: h,
    );
  }
}

class TinyCost extends ConsumerWidget {
  const TinyCost({super.key, required this.h});

  final int h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(costStatsPeriodProvider);
    final span = ref.watch(statsSpanProvider(idx));
    final cost = CostStats.of(
      facts: ref.watch(statsCostFactsProvider),
      expenses: ref.watch(expensesProvider),
      span: span,
    );
    final parts = costParts(cost, Theme.of(context).colorScheme);
    return TinyCard(
      icon: Icons.pie_chart_outline_rounded,
      title: 'Chi phí'.tr,
      value: VnFormat.moneyCompact(cost.total),
      sub: statsPeriodLabels[idx.clamp(0, 2)].tr,
      more: [
        for (final (label, value, _) in parts.take(3))
          '$label ${VnFormat.moneyCompact(value)}',
      ],
      onTap: () => openDetail(context, ref, const DetailRef.costStats()),
      h: h,
    );
  }
}

class TinyWork extends ConsumerWidget {
  const TinyWork({super.key, required this.h});

  final int h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(workStatsPeriodProvider);
    final span = ref.watch(statsSpanProvider(idx));
    final r = workInSpan(ref.watch(shiftsProvider), span);
    return TinyCard(
      icon: Icons.bar_chart_rounded,
      title: 'Ca làm'.tr,
      value: '${r.done.length}',
      sub: statsPeriodLabels[idx.clamp(0, 2)].tr,
      more: [
        for (final e in r.entries.take(3))
          '${WorkType.labelOf(e.key)}: ${e.value}',
      ],
      onTap: () => openDetail(context, ref, const DetailRef.workStats()),
      h: h,
    );
  }
}
