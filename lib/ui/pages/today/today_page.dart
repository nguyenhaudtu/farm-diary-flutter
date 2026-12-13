import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/local/app_database.dart';
import '../../../domain/models/shift.dart';
import '../../../domain/services/day.dart';
import '../../../domain/services/lunar.dart';
import '../../../domain/services/money_rules.dart';
import '../../../domain/services/sun_times.dart';
import '../../../domain/services/today_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../../state/diary_range.dart';
import '../../../state/layout/dash_layout.dart';
import '../../../state/money_period.dart';
import '../../../state/navigation/app_tab.dart';
import '../../../state/navigation/nav_controller.dart';
import '../../../state/navigation/sub_tab_request.dart';
import '../../../state/settings/view_memory.dart';
import '../../../state/today_data.dart';
import '../../../state/sync_state.dart';
import '../../../state/today_stats.dart';
import '../../forms/form_kit.dart';
import '../../../state/navigation/detail_state.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../state/weather_state.dart';
import '../../details/master_detail.dart';
import '../../widgets/common.dart';
import '../../widgets/dash_grid.dart';
import '../../widgets/shift_tile.dart';
import 'today_stat_tiles.dart';
import 'today_tiny_tiles.dart';
import '../../../core/i18n/i18n.dart';

/// Bố cục ô mặc định của Hôm nay (rộng × cao theo ô lưới).
const todayLayout = DashPageSpec('today', [
  TileConf('greeting', 2, 1),
  TileConf('lunar', 2, 2),
  TileConf('week', 2, 1),
  TileConf('sun', 2, 1),
  TileConf('upcoming', 2, 3),
  TileConf('costStat', 2, 3),
  TileConf('workStat', 2, 3),
  TileConf('water', 2, 1),
  TileConf('cycle', 2, 1),
  TileConf('weather', 2, 1),
]);

class TodayPage extends ConsumerWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shifts = ref.watch(shiftsProvider);
    final stock = ref.watch(stockItemsProvider);
    final nav = ref.watch(navControllerProvider);
    final now = DateTime.now();

    final upcoming = TodayRules.upcoming(shifts, now);
    final shown = TodayRules.distinctByName(upcoming);

    final weekShifts = TodayRules.inWeek(shifts, now);
    final weekCost = weekShifts
        .where((s) => s.status != ShiftStatus.planned)
        .fold<int>(0, (sum, s) => sum + s.totalCost);
    final cycle = ref.watch(cycleStatusProvider).value;

    final loaded = ref.watch(shiftsStreamProvider).hasValue &&
        ref.watch(stockItemsStreamProvider).hasValue;

    // Màn rộng: mở khung thống kê bên phải (kỳ Tuần) thay vì sang trang khác.
    final split = Breakpoints.isSplit(MediaQuery.sizeOf(context));
    void openDiaryWeek() {
      if (split) {
        ref.read(workStatsPeriodProvider.notifier).set(0);
        ref.read(openDetailsProvider.notifier).open(AppTab.today, const DetailRef.workStats());
        return;
      }
      ref.read(moneyPeriodProvider.notifier).open(MoneyPeriodKind.week);
      // Ghi nhớ để trang chưa dựng cũng mở đúng; trang đã dựng nhận yêu cầu.
      ref.read(viewMemoryProvider).setIndex(ViewMemory.statsTab, 0);
      ref.read(subTabRequestProvider.notifier).request(AppTab.stats, 0);
      nav.goTo(AppTab.stats);
    }

    // Màn nhỏ: sang Nhật ký › Ca làm, hiện các ca Đang làm + Chưa làm.
    void openUpcomingInDiary() {
      ref.read(shiftStatusFilterProvider.notifier).setOnly(
          {ShiftStatus.inProgress, ShiftStatus.planned});
      // Từ hôm nay tới hết 1 tháng (ca sắp tới).
      ref
          .read(shiftPeriodProvider.notifier)
          .pickFrom(MoneyPeriodKind.month, DateTime.now());
      ref.read(viewMemoryProvider).setIndex(ViewMemory.diaryMode, 2);
      ref.read(subTabRequestProvider.notifier).request(AppTab.diary, 2);
      nav.goTo(AppTab.diary);
    }

    void openMoneyWeek() {
      if (split) {
        ref.read(costStatsPeriodProvider.notifier).set(0);
        ref.read(openDetailsProvider.notifier).open(AppTab.today, const DetailRef.costStats());
        return;
      }
      ref.read(moneyPeriodProvider.notifier).open(MoneyPeriodKind.week);
      ref.read(viewMemoryProvider).setIndex(ViewMemory.statsTab, 1);
      ref.read(subTabRequestProvider.notifier).request(AppTab.stats, 1);
      nav.goTo(AppTab.stats);
    }

    final tiles = [
      DashTileDef(
        id: 'greeting',
        label: 'Lời chào & thời tiết'.tr,
        icon: Icons.wb_sunny_outlined,
        maxH: 2,
        builder: (context, w, h) =>
            w < 2 ? TinyGreeting(h: h) : const _GreetingCard(),
      ),
      DashTileDef(
        id: 'lunar',
        label: 'Dương lịch & Âm lịch'.tr,
        icon: Icons.calendar_month_outlined,
        maxH: 4,
        builder: (context, w, h) =>
            w < 2 ? TinyLunar(h: h) : const _LunarCard(),
      ),
      DashTileDef(
        id: 'week',
        label: 'Tuần này'.tr,
        icon: Icons.date_range_outlined,
        maxH: 4,
        builder: (context, w, h) => w < 2
            ? TinyCard(
                icon: Icons.date_range_outlined,
                title: 'Tuần này'.tr,
                value: '${weekShifts.length}',
                sub: 'ca làm'.tr,
                more: [
                  'Chi {0}'.trf([VnFormat.moneyCompact(weekCost)]),
                  cycle?.fruitAge != null
                      ? 'Tuổi trái {0} ngày'.trf([cycle!.fruitAge])
                      : cycle?.daysSinceBloom != null
                          ? 'Ra hoa ngày {0}'.trf([cycle!.daysSinceBloom])
                          : 'Chưa có chu kỳ'.tr,
                ],
                onTap: openDiaryWeek,
                h: h,
              )
            : DashCard(
          title: 'Tuần này'.tr,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _MiniStat(
                  label: 'Ca làm'.tr,
                  value: '${weekShifts.length}',
                  onTap: openDiaryWeek,
                ),
              ),
              Expanded(
                child: _MiniStat(
                  label: 'Tiền chi'.tr,
                  value: VnFormat.moneyCompact(weekCost),
                  color: context.appColors.moneyOut,
                  onTap: openMoneyWeek,
                ),
              ),
              Expanded(
                child: _MiniStat(
                  label: cycle?.fruitAge != null ? 'Tuổi trái'.tr : 'Chu kỳ'.tr,
                  value: cycle?.fruitAge != null
                      ? '{0} ngày'.trf([cycle!.fruitAge])
                      : cycle?.daysSinceBloom != null
                          ? 'Ngày {0}'.trf([cycle!.daysSinceBloom])
                          : '—',
                ),
              ),
            ],
          ),
        ),
      ),
      DashTileDef(
        id: 'sun',
        label: 'Mặt trời & mưa'.tr,
        icon: Icons.wb_twilight_outlined,
        maxH: 4,
        builder: (context, w, h) =>
            w < 2 ? TinySun(h: h) : const _SunRainCard(),
      ),
      DashTileDef(
        id: 'upcoming',
        label: 'Ca làm dự kiến'.tr,
        icon: Icons.event_note_outlined,
        minH: 1,
        // 0-1 ca (hoặc nhiều ca trùng tên): 2×1; 2-3 ca khác tên: 2×2.
        autoH: shown.length <= 1 ? 1 : 2,
        builder: (context, w, h) {
          if (w < 2) {
            return TinyCard(
              icon: Icons.event_note_outlined,
              title: 'Ca dự kiến'.tr,
              value: '${upcoming.length}',
              sub: shown.isEmpty ? 'Không có ca nào đang chờ.'.tr : shown.first.displayName,
              more: [for (final s in shown.skip(1).take(3)) s.displayName],
              onTap: () => Breakpoints.isSplit(MediaQuery.sizeOf(context))
                  ? openDetail(context, ref, const DetailRef.openShifts())
                  : openUpcomingInDiary(),
              h: h,
            );
          }
          final compact = h <= 2;
          final more = compact ? 0 : upcoming.length - shown.length;
          return DashCard(
            dense: h <= 2,
            title: 'Ca làm dự kiến'.tr,
            trailing: upcoming.isEmpty ? null : '{0} ca · Xem tất cả'.trf([upcoming.length]),
            // Màn hình chia khung: mở ở khung bên phải (ca đang làm / chưa làm);
            // màn hẹp: sang Nhật ký.
            onTrailingTap: () => Breakpoints.isSplit(MediaQuery.sizeOf(context))
                ? openDetail(context, ref, const DetailRef.openShifts())
                : openUpcomingInDiary(),
            child: upcoming.isEmpty
                ? Text('Không có ca nào đang chờ.'.tr)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: DashFitList(
                          itemExtent: compact ? 56 : 70,
                          gap: compact ? 4 : 8,
                          children: [
                            for (final s in shown)
                              ShiftTile(shift: s, compact: compact),
                          ],
                        ),
                      ),
                      if (more > 0)
                        TextButton(
                          onPressed: () => _showAllUpcoming(context, upcoming),
                          child: Text('Xem thêm ({0})'.trf([more])),
                        ),
                    ],
                  ),
          );
        },
      ),
      DashTileDef(
        id: 'water',
        label: 'Lịch tưới'.tr,
        icon: Icons.water_drop_outlined,
        maxH: 4,
        builder: (context, w, h) =>
            w < 2 ? TinyWater(h: h) : const _WaterCard(),
      ),
      DashTileDef(
        id: 'cycle',
        label: 'Chu kỳ ra hoa & tuổi trái'.tr,
        icon: Icons.local_florist_outlined,
        maxH: 4,
        builder: (context, w, h) => w < 2
            ? TinyCard(
                icon: Icons.local_florist_outlined,
                title: 'Chu kỳ'.tr,
                value: cycle?.fruitAge != null
                    ? '${cycle!.fruitAge}'
                    : cycle?.daysSinceBloom != null
                        ? '${cycle!.daysSinceBloom}'
                        : '—',
                sub: cycle?.fruitAge != null
                    ? 'ngày tuổi trái'.tr
                    : cycle?.daysSinceBloom != null
                        ? 'ngày sau ra hoa'.tr
                        : 'Chưa khai báo chu kỳ ra hoa.'.tr,
                more: [
                  if (cycle != null) cycle.plotName,
                  if (cycle?.harvestFrom != null && cycle?.harvestTo != null)
                    '${VnFormat.dayMonth(cycle!.harvestFrom!)} – ${VnFormat.dayMonth(cycle.harvestTo!)}',
                ],
                h: h,
              )
            : _CycleCard(status: cycle),
      ),
      DashTileDef(
        id: 'weather',
        label: 'Thời tiết tuần'.tr,
        icon: Icons.cloud_outlined,
        maxH: 4,
        builder: (context, w, h) =>
            w < 2 ? TinyWeather(h: h) : _WeekWeatherCard(h: h),
      ),
      DashTileDef(
        id: 'costStat',
        label: 'Biểu đồ chi phí'.tr,
        icon: Icons.pie_chart_outline_rounded,
        builder: (context, w, h) =>
            w < 2 ? TinyCost(h: h) : CostStatTile(h: h),
      ),
      DashTileDef(
        id: 'workStat',
        label: 'Thống kê ca làm'.tr,
        icon: Icons.bar_chart_rounded,
        builder: (context, w, h) =>
            w < 2 ? TinyWork(h: h) : const WorkStatTile(),
      ),
    ];

    final master = DashGrid(
      page: todayLayout,
      // Màn rộng: chừa lề trên bằng các lề còn lại.
      padding: EdgeInsets.fromLTRB(
          16, Breakpoints.isWide(MediaQuery.sizeOf(context)) ? 12 : 0, 16, 8),
      tiles: tiles,
      header: loaded && shifts.isEmpty && stock.isEmpty
          ? const _EmptyDataCard()
          : null,
    );
    // Hôm nay là bảng tổng quan: khung chi tiết chỉ mở khi bấm một ca.
    // Kéo trang xuống (khoảng 1/4 màn hình) rồi thả: đồng bộ lại dữ liệu; vòng
    // tròn tiến trình đầy dần theo độ kéo, quay khi đang đồng bộ.
    Future<void> pullRefresh() async {
      final messenger = ScaffoldMessenger.of(context);
      final svc = ref.read(syncServiceProvider.notifier);
      if (!(await svc.config()).ready) {
        showToast(messenger, 'Chưa kết nối Google Sheets (Cài đặt › Kết nối).'.tr);
        return;
      }
      final r = await svc.syncNow();
      if (!r.ok) showToast(messenger, r.summary);
    }

    return MasterDetail(
      tab: AppTab.today,
      reservePane: false,
      snapMaster: true,
      master: RefreshIndicator(
        onRefresh: pullRefresh,
        displacement: 48,
        child: master,
      ),
    );
  }

  /// "Xem thêm": toàn bộ ca dự kiến (kể cả trùng tên).
  void _showAllUpcoming(BuildContext context, List<Shift> all) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
        child: ListView.separated(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 8 + MediaQuery.paddingOf(context).bottom),
          itemCount: all.length,
          separatorBuilder: (c, i) => const SizedBox(height: 8),
          itemBuilder: (c, i) => SizedBox(
              height: 70, child: ShiftTile(shift: all[i])),
        ),
      ),
    );
    }
}

WeatherDailyRow? _weatherOn(List<WeatherDailyRow> rows, DateTime d) {
  for (final r in rows) {
    if (Day.same(r.date, d)) return r;
  }
  return null;
}

// ================================================================== Lời chào

class _GreetingCard extends ConsumerWidget {
  const _GreetingCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final snap = ref.watch(weatherControllerProvider).snapshot;
    final place = ref.watch(gardenLocationProvider).value?.place ?? 'Tây Nguyên'.tr;
    final today = _weatherOn(rows, now);
    final temp = snap?.tempNow ?? today?.tmean ?? today?.tmax;
    final rain = today?.rain;
    final raining = (rain ?? 0) >= 1;

    // Thẻ nền theo màu giao diện; chữ nở theo cỡ ô để phủ kín.
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: LayoutBuilder(builder: (context, c) {
          final s = math.min(c.maxWidth / 340, c.maxHeight / 90)
              .clamp(0.8, 2.0)
              .toDouble();
          final on = scheme.onPrimaryContainer;
          Widget info(IconData icon, String text, {bool grow = false}) {
            final row = Row(
              mainAxisSize: grow ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Icon(icon, size: 24 * s, color: on),
                SizedBox(width: 4 * s),
                Flexible(
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 20 * s,
                          fontWeight: FontWeight.w800,
                          color: on)),
                ),
              ],
            );
            return grow ? Expanded(child: row) : row;
          }

          return Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  TodayRules.greeting(now.hour),
                  maxLines: 1,
                  style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 28 * s,
                      color: on),
                ),
              ),
              Row(
                children: [
                  if (temp != null) ...[
                    info(Icons.thermostat_rounded, '${temp.round()}°C'),
                    SizedBox(width: 14 * s),
                  ],
                  info(raining ? Icons.grain_rounded : Icons.water_drop_outlined,
                      '${VnFormat.number(rain ?? 0)} mm'),
                  SizedBox(width: 14 * s),
                  info(Icons.place_outlined, place, grow: true),
                ],
              ),
            ],
          );
        }),
      ),
    );
  }
}
// ============================================================= Âm lịch

class _LunarCard extends StatelessWidget {
  const _LunarCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final lunar = LunarDate.fromSolar(now);
    final term = SolarTerm.on(now);
    final from = SolarTerm.startOf(now);
    final (next, days) = SolarTerm.next(now);
    final nextDay = Day.add(Day.of(now), days);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: LayoutBuilder(builder: (context, c) {
          // Chữ và khoảng cách nở theo cỡ ô để lấp đầy, không bị trống.
          final s = math.min(c.maxWidth / 300, c.maxHeight / 138)
              .clamp(0.75, 1.6)
              .toDouble();
          final muted = theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant, fontSize: 14 * s);
          return Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 66 * s,
                    height: 66 * s,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16 * s),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${now.day}',
                            style: TextStyle(
                                fontSize: 30 * s,
                                fontWeight: FontWeight.w800,
                                height: 1,
                                color: scheme.onPrimaryContainer)),
                        Text('Th${now.month}',
                            style: TextStyle(
                                fontSize: 12 * s,
                                fontWeight: FontWeight.w700,
                                color: scheme.onPrimaryContainer)),
                      ],
                    ),
                  ),
                  SizedBox(width: 14 * s),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          VnFormat.fullDate(now),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800, fontSize: 20 * s),
                        ),
                        SizedBox(height: 2 * s),
                        Text(
                          'Âm lịch: ngày {0} tháng {1}{2}'.trf([lunar.day, lunar.month, lunar.leap ? ' nhuận'.tr : '']),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge
                              ?.copyWith(fontSize: 16 * s),
                        ),
                        SizedBox(height: 2 * s),
                        Text(
                          'Năm {0} · tháng {1} · ngày {2}'.trf([lunar.canChiYear, lunar.canChiMonth, lunar.canChiDay]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
              Row(
                children: [
                  Icon(Icons.wb_sunny_outlined,
                      size: 20 * s, color: scheme.primary),
                  SizedBox(width: 8 * s),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: theme.textTheme.bodyLarge
                            ?.copyWith(fontSize: 16 * s),
                        children: [
                          TextSpan(text: 'Tiết khí '.tr),
                          TextSpan(
                              text: term.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800)),
                          TextSpan(text: ' · từ {0}'.trf([VnFormat.dayMonth(from)])),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '{0} {1} (còn {2} ngày)'.trf([next.name, VnFormat.dayMonth(nextDay), days]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
// ======================================================== Mặt trời & mưa

class _SunRainCard extends ConsumerWidget {
  const _SunRainCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final day = TodayRules.sunDay(now);
    final loc = ref.watch(gardenLocationProvider).value ?? const GardenLocation();
    final sun = SunTimes.of(day, lat: loc.lat, lng: loc.lng);
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final w = _weatherOn(rows, day);
    final tomorrow = day.difference(Day.of(now)).inDays >= 1;
    // Chi tiết từ Open-Meteo (khung giờ mưa, xác suất, UV) nếu đã tải.
    final snap = ref.watch(weatherControllerProvider).snapshot;
    final sd = snap?.on(day);
    final windows = snap?.rainOn(day) ?? const [];
    final extra = [
      if (windows.isNotEmpty) windows.take(2).map((x) => x.label).join(', '),
      if (windows.isNotEmpty && sd?.rainProb != null) '${sd!.rainProb}%',
      if (sd?.uv != null) 'UV ${sd!.uv!.round()}',
    ].join(' · ');

    Widget cell(String label, String value, bool roomy) => Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  maxLines: 1,
                  style: (roomy
                          ? theme.textTheme.bodyMedium
                          : theme.textTheme.bodySmall)
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              SizedBox(height: roomy ? 2 : 0),
              Text(value,
                  maxLines: 1,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: roomy ? 22 : 16)),
            ],
          ),
        );

    return DashCard(
      title: tomorrow ? 'Mặt trời & mưa · Ngày mai'.tr : 'Mặt trời & mưa · Hôm nay'.tr,
      trailing: loc.place,
      // Ô cao: chữ lớn, dàn đều giữa các ô; ô thấp: chữ nhỏ vừa 1 hàng.
      child: LayoutBuilder(builder: (context, c) {
        final roomy = c.maxHeight >= 110;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            Row(
              children: [
                cell('Bình minh'.tr, SunTimes.hhmm(sun.sunrise), roomy),
                cell('Nắng đỉnh'.tr, SunTimes.hhmm(sun.noon), roomy),
                cell('Hoàng hôn'.tr, SunTimes.hhmm(sun.sunset), roomy),
              ],
            ),
            Text(
              w == null
                  ? 'Chưa có dữ liệu mưa'.tr
                  : 'Mưa {0} mm{1}{2}{3}'.trf([VnFormat.number(w.rain ?? 0), w.isForecast ? ' (dự báo)'.tr : '', extra.isEmpty ? '' : ' · $extra', w.tmax == null ? '' : ' · ${w.tmax!.round()}°C']),
              maxLines: roomy ? 2 : 1,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: (roomy ? theme.textTheme.bodyMedium : theme.textTheme.bodySmall)
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        );
      }),
    );
  }
}
// ================================================================== Lịch tưới

class _WaterCard extends ConsumerWidget {
  const _WaterCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final stage = ref.watch(currentStageProvider).value;
    final override = ref.watch(waterIntervalProvider(stage)).value;
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final rain = [
      _weatherOn(rows, now)?.rain ?? 0,
      _weatherOn(rows, Day.add(now, 1))?.rain ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    final advice = Watering.advise(
      stage: stage,
      now: now,
      lastWater: Watering.lastWatering(ref.watch(shiftsProvider), now),
      rainMm: rain,
      intervalOverride: override,
    );
    final overdue = (advice.dueIn ?? 1) <= 0 && !advice.rainHold;
    return DashCard(
      title: 'Lịch tưới'.tr,
      trailing: stage?.label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            advice.headline,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              color: overdue ? context.appColors.stockOut : null,
            ),
          ),
          const Spacer(),
          Text(
            [
              'Chu kỳ {0} ngày'.trf([advice.intervalDays]),
              advice.lastWater == null
                  ? 'chưa tưới'.tr
                  : 'tưới gần nhất {0}'.trf([VnFormat.dayMonth(advice.lastWater!)]),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

// ============================================================ Chu kỳ ra hoa

class _CycleCard extends StatelessWidget {
  const _CycleCard({required this.status});

  final CycleStatus? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = status;
    if (s == null) {
      return DashCard(
        title: 'Chu kỳ ra hoa & tuổi trái'.tr,
        child: Text('Chưa khai báo chu kỳ ra hoa.'.tr),
      );
    }
    return DashCard(
      title: 'Chu kỳ ra hoa & tuổi trái'.tr,
      trailing: s.plotName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [
              if (s.daysSinceBloom != null) 'Ra hoa ngày {0}'.trf([s.daysSinceBloom]),
              if (s.fruitAge != null) 'tuổi trái {0} ngày'.trf([s.fruitAge]),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (s.fruitAge != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: s.progress,
                minHeight: 6,
                color: s.inHarvestWindow ? context.appColors.done : null,
              ),
            ),
            const Spacer(),
            Text(
              'Thu hoạch dự kiến {0} – {1}'.trf([VnFormat.dayMonth(s.harvestFrom!), VnFormat.dayMonth(s.harvestTo!)]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

// ================================================================ Thời tiết tuần

class _WeekWeatherCard extends ConsumerWidget {
  const _WeekWeatherCard({this.h = 1});

  /// Số hàng lưới của ô: từ 2 trở lên hiện dạng chi tiết (mỗi ngày một dòng).
  final int h;

  static String _dow(DateTime d) =>
      I18n.lang != AppLang.vi
          ? VnFormat.weekdayShort(d)
          : (d.weekday == DateTime.sunday ? 'Chủ nhật'.tr : 'Thứ {0}'.trf([d.weekday + 1]));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final today = Day.of(DateTime.now());
    final days = [for (var i = 0; i < 7; i++) Day.add(today, i)];
    final have = days.any((d) => _weatherOn(rows, d) != null);
    if (!have) {
      return DashCard(
          title: 'Thời tiết tuần này'.tr, child: Text('Chưa có dữ liệu thời tiết.'.tr));
    }
    if (h < 2) {
      return DashCard(
        title: 'Thời tiết tuần'.tr,
        child: Row(
          children: [
            for (final d in days)
              Expanded(child: _DayWeather(day: d, row: _weatherOn(rows, d))),
          ],
        ),
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final roomy = h >= 4;
    final list = [for (final d in days) (d, _weatherOn(rows, d))];
    final got = [for (final (_, r) in list) if (r != null) r];
    double mean(WeatherDailyRow r) =>
        r.tmean ?? (((r.tmin ?? r.tmax ?? 0) + (r.tmax ?? r.tmin ?? 0)) / 2);
    final avg = got.isEmpty
        ? null
        : got.map(mean).reduce((a, b) => a + b) / got.length;
    final lo = got.map((r) => r.tmin ?? r.tmax).whereType<double>();
    final hi = got.map((r) => r.tmax ?? r.tmin).whereType<double>();
    final rainSum = got.fold<double>(0, (s, r) => s + (r.rain ?? 0));

    Widget row(DateTime d, WeatherDailyRow? r) {
      final isToday = Day.same(d, today);
      final rain = r?.rain ?? 0;
      final wet = rain >= 3;
      final muted = TextStyle(color: scheme.onSurfaceVariant);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: isToday ? scheme.primaryContainer.withValues(alpha: 0.55) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            SizedBox(
              width: roomy ? 84 : 112,
              child: roomy
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_dow(d),
                            maxLines: 1,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 15)),
                        Text(VnFormat.dayMonth(d),
                            style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant)),
                      ],
                    )
                  : Text('${_dow(d)} · ${VnFormat.dayMonth(d)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13)),
            ),
            Icon(wet ? Icons.cloud_outlined : Icons.wb_sunny_outlined,
                size: roomy ? 24 : 18,
                color: wet ? scheme.onSurfaceVariant : scheme.primary),
            Expanded(
              child: Text(
                r?.tmin == null || r?.tmax == null
                    ? '--'
                    : '${r!.tmin!.round()}–${r.tmax!.round()}°C',
                textAlign: TextAlign.center,
                maxLines: 1,
                style: TextStyle(
                    fontWeight: FontWeight.w700, fontSize: roomy ? 16 : 13),
              ),
            ),
            SizedBox(
              width: 52,
              child: Text('${rain.round()} mm',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  style: TextStyle(fontSize: roomy ? 15 : 12)),
            ),
            SizedBox(
              width: 58,
              child: Text(r == null ? '' : (r.isForecast ? 'dự báo'.tr : 'thực tế'.tr),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  style: muted.copyWith(fontSize: 12)),
            ),
          ],
        ),
      );
    }

    return DashCard(
      title: 'Thời tiết tuần này'.tr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DashFitList(
              itemExtent: roomy ? 50 : 24,
              gap: 0,
              children: [for (final (d, r) in list) row(d, r)],
            ),
          ),
          if (h >= 3 && avg != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'TB {0}°C ({1}–{2}) · mưa {3} mm · {4} ngày'.trf([avg.toStringAsFixed(1).replaceAll('.', ','), lo.reduce((a, b) => a < b ? a : b).round(), hi.reduce((a, b) => a > b ? a : b).round(), rainSum.round(), got.length]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}
class _DayWeather extends StatelessWidget {
  const _DayWeather({required this.day, required this.row});

  final DateTime day;
  final WeatherDailyRow? row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rain = row?.rain ?? 0;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(VnFormat.weekdayShort(day),
              style: theme.textTheme.labelSmall),
          Text(row?.tmax == null ? '--' : '${row!.tmax!.round()}°',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(rain >= 0.5 ? '${rain.round()}mm' : '·',
              style: theme.textTheme.labelSmall?.copyWith(
                  color: rain >= 0.5 ? theme.colorScheme.primary : null)),
        ],
      ),
    );
  }
}

// ==================================================================== Khác

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.label,
    required this.value,
    this.color,
    this.onTap,
  });

  final String label;
  final String value;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              maxLines: 1,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gợi ý khi CSDL trống: nạp dữ liệu mẫu để thử (có thể Hoàn tác).
class _EmptyDataCard extends ConsumerStatefulWidget {
  const _EmptyDataCard();

  @override
  ConsumerState<_EmptyDataCard> createState() => _EmptyDataCardState();
}

class _EmptyDataCardState extends ConsumerState<_EmptyDataCard> {
  bool _busy = false;

  Future<void> _seed() async {
    setState(() => _busy = true);
    try {
      await ref.read(demoSeederProvider).run();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: 'Chưa có dữ liệu'.tr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Dữ liệu được lưu ngay trên máy. Bạn có thể nạp dữ liệu mẫu để thử các trang, rồi Hoàn tác để xóa đi.'.tr),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _seed,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.dataset_outlined),
            label: Text(_busy ? 'Đang nạp…'.tr : 'Nạp dữ liệu mẫu'.tr),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GroupHeader(title),
            child,
          ],
        ),
      ),
    );
  }
}






