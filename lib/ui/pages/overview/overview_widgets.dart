import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/local/app_database.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/money_entry.dart';
import '../../../domain/models/shift.dart';
import '../../../domain/models/stock_item.dart';
import '../../../domain/services/day.dart';
import '../../../domain/services/lunar.dart';
import '../../../domain/services/money_rules.dart';
import '../../../domain/services/sun_times.dart';
import '../../../domain/services/today_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/diary_range.dart';
import '../../../state/layout/overview_layout.dart';
import '../../../state/money_period.dart';
import '../../../state/navigation/app_tab.dart';
import '../../../state/navigation/nav_controller.dart';
import '../../../state/navigation/sub_tab_request.dart';
import '../../../state/today_data.dart';
import '../../../state/today_stats.dart';
import '../../../state/navigation/detail_state.dart';
import '../../../core/layout/breakpoints.dart';
import '../../details/master_detail.dart';
import '../../../state/weather_state.dart';
import '../../widgets/common.dart';
import '../../widgets/shift_tile.dart';
import '../../widgets/water_reminder_tile.dart';
import 'overview_kit.dart';
import '../../widgets/app_date_picker.dart';

/// Tên và biểu tượng của từng widget (dùng cho danh sách "Thêm widget").
const ovMeta = <String, (String, IconData)>{
  'today': ('Lịch hôm nay', Icons.today_outlined),
  'weather': ('Thời tiết', Icons.wb_sunny_outlined),
  'cost': ('Chi phí', Icons.payments_outlined),
  'upcoming': ('Ca dự kiến', Icons.event_note_outlined),
  'shifts': ('Ca làm', Icons.agriculture_outlined),
  'cycle': ('Chu kỳ & tuổi trái', Icons.local_florist_outlined),
  'stock': ('Kho', Icons.inventory_2_outlined),
  'labor': ('Công & nợ', Icons.groups_outlined),
  'harvest': ('Thu hoạch & lãi', Icons.shopping_basket_outlined),
};

/// Nội dung widget [id] ở cỡ [size]. Mỗi chỉ số dùng chung công thức với trang
/// chi tiết (CostStats, LaborLedger, SeasonSummary...).
class OvContent extends ConsumerWidget {
  const OvContent(this.id, this.size, {super.key});
  final String id;
  final OvSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (id) {
      'today' => _TodayW(size),
      'weather' => _WeatherW(size),
      'cost' => _CostW(size),
      'upcoming' => _UpcomingW(size),
      'shifts' => _ShiftsW(size),
      'cycle' => _CycleW(size),
      'stock' => _StockW(size),
      'labor' => _LaborW(size),
      'harvest' => _HarvestW(size),
      _ => const SizedBox.shrink(),
    };
  }
}

// ------------------------------------------------------------------ Tiện ích

String _short(num v) => VnFormat.moneyCompact(v).replaceAll(' đ', '');

double? _pct(num cur, num prev) => prev == 0 ? null : (cur - prev) * 100 / prev;

String _title(String id) => ovMeta[id]!.$1.tr;

void _goSub(WidgetRef ref, AppTab tab, int sub) =>
    goToSubTab(ref.read, tab, sub);

/// Chạm widget. Màn lớn: mở khung thứ ba bên phải (tablet đặt dọc: bảng trượt
/// lên); điện thoại: sang trang chi tiết như cũ ([page]).
void _openWide(BuildContext context, WidgetRef ref, String id,
    [VoidCallback? page]) {
  if (!Breakpoints.isWide(MediaQuery.sizeOf(context))) {
    page?.call();
    return;
  }
  // Khung chi tiết mở đúng kỳ của widget.
  final kind =
      statsPeriodKinds.indexOf(ref.read(ovWidgetPeriodProvider(id)).kind);
  openDetail(
      context,
      ref,
      switch (id) {
        'cost' => () {
            ref.read(costStatsPeriodProvider.notifier).set(kind);
            return const DetailRef.costStats();
          }(),
        'shifts' => () {
            ref.read(workStatsPeriodProvider.notifier).set(kind);
            return const DetailRef.workStats();
          }(),
        'upcoming' => const DetailRef.openShifts(),
        _ => DetailRef.overview(id),
      });
}

/// Điện thoại: sang tab con của Thống kê, xem đúng kỳ của widget [id].
void _goStats(WidgetRef ref, String id, int sub) {
  ref
      .read(moneyPeriodProvider.notifier)
      .open(ref.read(ovWidgetPeriodProvider(id)).kind);
  _goSub(ref, AppTab.stats, sub);
}

OvSpans _spans(WidgetRef ref, String id) => ref.watch(ovWidgetSpanProvider(id));

Widget _pills(OvSize size, String id) =>
    size == OvSize.s ? const SizedBox.shrink() : OvPills(id);

/// Phần co giãn giữa các dòng của widget: thấp hơn [min] thì chỉ là khoảng đệm,
/// cao hơn thì hiện thêm [child] cho kín widget.
Widget _fill(double min, Widget Function() child) => Expanded(
      child: LayoutBuilder(
        builder: (context, c) => c.maxHeight < min
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: child(),
              ),
      ),
    );

/// Cột theo tháng ([count] tháng gần nhất).
Widget _monthBars(List<MonthCost> months, int Function(MonthCost m) value,
    Color color, int count) {
  final shown = months.sublist(months.length - count);
  return OvColumns(
    values: [for (final m in shown) value(m).toDouble()],
    labels: [for (final m in shown) 'T${m.month}'],
    color: color,
  );
}

/// Các dòng cao bằng nhau, giãn đều cho kín chỗ.
Widget _spread(List<Widget> rows) => Column(
      mainAxisAlignment: rows.length > 1
          ? MainAxisAlignment.spaceBetween
          : MainAxisAlignment.center,
      children: rows,
    );

// ------------------------------------------------------------------ Chi phí

class _CostW extends ConsumerWidget {
  const _CostW(this.size);
  final OvSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'cost';
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    final sp = _spans(ref, id);
    final facts = ref.watch(statsCostFactsProvider);
    final exp = ref.watch(expensesProvider);
    final cur = CostStats.of(facts: facts, expenses: exp, span: sp.span);
    final prev = sp.prev == null
        ? null
        : CostStats.of(facts: facts, expenses: exp, span: sp.prev!);
    final delta = prev == null ? null : cur.changeVs(prev);
    final cols = ovSeries(scheme);
    final parts = [cur.drug, cur.supply, cur.labor, cur.other];
    final names = ['Thuốc & phân'.tr, 'Vật tư'.tr, 'Công'.tr, 'Khác'.tr];
    final shortNames = ['Thuốc'.tr, 'Vật tư'.tr, 'Công'.tr, 'Khác'.tr];
    Widget chart(int count) => _monthBars(
        CostStats.last12(facts: facts, expenses: exp, now: DateTime.now()),
        (m) => m.total,
        scheme.primary,
        count);

    Widget body;
    switch (size) {
      case OvSize.s:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OvBig(_short(cur.total), size: 28, color: app.moneyOut),
            const SizedBox(height: 4),
            OvDelta(delta, upIsBad: true),
            _fill(64, () => chart(6)),
            OvText(sp.span.label),
            const SizedBox(height: 5),
            OvStackBar(parts, cols, height: 8),
          ],
        );
      case OvSize.m:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                    child: OvBig(VnFormat.money(cur.total),
                        size: 30, color: app.moneyOut)),
                const SizedBox(width: 8),
                OvDelta(delta, upIsBad: true),
              ],
            ),
            const SizedBox(height: 2),
            OvText(sp.span.label),
            _fill(52, () => chart(12)),
            OvStackBar(parts, cols),
            const SizedBox(height: 8),
            Row(children: [
              for (var i = 0; i < 4; i++)
                Expanded(
                    child: OvLegend(cols[i], shortNames[i], _short(parts[i]),
                        stacked: true)),
            ]),
          ],
        );
      case OvSize.l:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OvBig(VnFormat.money(cur.total), size: 34, color: app.moneyOut),
            const SizedBox(height: 4),
            Row(children: [
              OvDelta(delta, upIsBad: true),
              const SizedBox(width: 8),
              Expanded(child: OvText(sp.span.label)),
            ]),
            const SizedBox(height: 10),
            Expanded(child: chart(12)),
            const SizedBox(height: 10),
            for (var i = 0; i < 4; i++) ...[
              OvRankRow(
                label: names[i],
                value: _short(parts[i]),
                fraction: cur.total == 0 ? 0 : parts[i] / cur.total,
                color: cols[i],
                labelW: 116,
              ),
              if (i < 3) const SizedBox(height: 5),
            ],
          ],
        );
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: scheme.primary,
      trailing: _pills(size, id),
      onTap: () => _openWide(context, ref, id, () => _goStats(ref, id, StatsSub.cost)),
      child: body,
    );
  }
}

// -------------------------------------------------------------------- Ca làm

class _ShiftsW extends ConsumerWidget {
  const _ShiftsW(this.size);
  final OvSize size;

  /// Nhật ký › Ca làm: cùng kỳ và đủ mọi trạng thái như số ca trên widget.
  void _open(WidgetRef ref) {
    ref
        .read(shiftPeriodProvider.notifier)
        .open(ref.read(ovWidgetPeriodProvider('shifts')).kind);
    ref.read(shiftStatusFilterProvider.notifier).setOnly(
        {ShiftStatus.done, ShiftStatus.inProgress, ShiftStatus.planned});
    _goSub(ref, AppTab.diary, 2);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'shifts';
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    final sp = _spans(ref, id);
    final all = ref.watch(shiftsProvider);
    final now = [
      for (final s in all)
        if (sp.span.contains(s.date)) s
    ];
    final prevN = sp.prev == null
        ? null
        : all.where((s) => sp.prev!.contains(s.date)).length;
    final delta = prevN == null ? null : _pct(now.length, prevN);
    final order = [
      ShiftStatus.done,
      ShiftStatus.inProgress,
      ShiftStatus.planned,
      ShiftStatus.endedEarly,
    ];
    final colors = [app.done, app.inProgress, app.planned, app.endedEarly];
    final counts = [
      for (final st in order) now.where((s) => s.status == st).length,
    ];

    // Số ca theo từng ngày (7 ngày cuối của kỳ hoặc tới hôm nay).
    Widget perDay() {
      final end = Day.before(sp.span.to, DateTime.now())
          ? sp.span.to
          : Day.of(DateTime.now());
      final days = [for (var i = 6; i >= 0; i--) Day.add(end, -i)];
      return OvColumns(
        values: [
          for (final d in days)
            all.where((s) => Day.same(s.date, d)).length.toDouble(),
        ],
        labels: [for (final d in days) VnFormat.weekdayShort(d)],
        color: scheme.primary,
      );
    }

    Widget legend() => Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
                child: OvLegend(colors[i], order[i].label, '${counts[i]}',
                    stacked: true)),
        ]);

    Widget body;
    switch (size) {
      case OvSize.s:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              OvBig('${now.length}', size: 32),
              const SizedBox(width: 5),
              Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: OvText('ca'.tr, size: 13)),
            ]),
            const SizedBox(height: 4),
            OvDelta(delta),
            _fill(64, perDay),
            OvText(sp.span.label),
            const SizedBox(height: 5),
            OvStackBar(counts, colors, height: 8),
          ],
        );
      case OvSize.m:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              OvBig('${now.length}', size: 32),
              const SizedBox(width: 6),
              OvText('ca làm'.tr, size: 14),
              const SizedBox(width: 8),
              OvDelta(delta),
            ]),
            const SizedBox(height: 2),
            OvText(sp.span.label),
            _fill(52, perDay),
            OvStackBar(counts, colors),
            const SizedBox(height: 8),
            legend(),
          ],
        );
      case OvSize.l:
        final byType = <String, int>{};
        for (final s in now) {
          final k = s.workType.isEmpty ? 'Khác'.tr : s.workType;
          byType[k] = (byType[k] ?? 0) + 1;
        }
        final top = byType.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final maxV = top.isEmpty ? 1 : top.first.value;
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              OvBig('${now.length}', size: 36),
              const SizedBox(width: 6),
              OvText('ca làm'.tr, size: 14),
              const SizedBox(width: 8),
              OvDelta(delta),
              const Spacer(),
              OvText(sp.span.label),
            ]),
            const SizedBox(height: 10),
            OvStackBar(counts, colors),
            const SizedBox(height: 8),
            legend(),
            const SizedBox(height: 12),
            Expanded(child: perDay()),
            for (var i = 0; i < math.min(3, top.length); i++) ...[
              SizedBox(height: i == 0 ? 10 : 5),
              OvRankRow(
                label: top[i].key,
                value: '${top[i].value}',
                fraction: top[i].value / maxV,
                color: ovSeries(scheme)[i],
                labelW: 92,
              ),
            ],
          ],
        );
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: app.done,
      trailing: _pills(size, id),
      onTap: () => _openWide(context, ref, id, () => _open(ref)),
      child: body,
    );
  }
}

// --------------------------------------------------------------- Ca dự kiến

class _UpcomingW extends ConsumerWidget {
  const _UpcomingW(this.size);
  final OvSize size;

  void _open(WidgetRef ref) {
    ref
        .read(shiftStatusFilterProvider.notifier)
        .setOnly({ShiftStatus.inProgress, ShiftStatus.planned});
    ref
        .read(shiftPeriodProvider.notifier)
        .pickFrom(MoneyPeriodKind.month, DateTime.now());
    goToSubTab(ref.read, AppTab.diary, 2);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'upcoming';
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    final shifts = ref.watch(shiftsProvider);
    final up = TodayRules.upcoming(shifts, DateTime.now());
    final shown = TodayRules.distinctByName(up, max: 8);
    // Số ca chờ làm trong 7 ngày tới (ca quá hạn tính vào hôm nay).
    final today = Day.of(DateTime.now());
    final next7 = [for (var i = 0; i < 7; i++) Day.add(today, i)];
    final perDay = [
      for (final d in next7)
        up
            .where((s) =>
                s.status.isPending &&
                Day.same(Day.before(s.date, today) ? today : s.date, d))
            .length
            .toDouble(),
    ];
    Widget chart() => OvColumns(
          values: perDay,
          labels: [for (final d in next7) VnFormat.weekdayShort(d)],
          color: app.inProgress,
          highlight: 0,
        );
    final running = up.where((s) => s.status == ShiftStatus.inProgress).length;
    final water = ref.watch(waterReminderProvider);

    Widget body;
    if (size == OvSize.s) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            OvBig('${up.length}', size: 32),
            const SizedBox(width: 5),
            Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: OvText('ca'.tr, size: 13)),
          ]),
          const SizedBox(height: 4),
          OvText(running > 0 ? '{0} đang làm'.trf([running]) : 'đang chờ'.tr,
              color: running > 0 ? app.inProgress : null, strong: running > 0),
          _fill(64, chart),
          if (water != null)
            InkWell(
              onTap: () => openWaterReminder(context, ref, water),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(Icons.water_drop_outlined,
                        size: 14, color: app.inProgress),
                    const SizedBox(width: 4),
                    Expanded(
                        child: OvText(water.title, strong: true, size: 12.5)),
                  ]),
                  const SizedBox(height: 2),
                  OvText(water.dueLabel),
                ],
              ),
            )
          else if (shown.isEmpty)
            OvText('Không có ca nào đang chờ.'.tr)
          else ...[
            OvText(shown.first.displayName, strong: true, size: 12.5),
            const SizedBox(height: 2),
            OvText(VnFormat.relativeDay(shown.first.date)),
          ],
        ],
      );
    } else if (shown.isEmpty && water == null) {
      body = OvEmpty('Không có ca nào đang chờ.'.tr,
          icon: Icons.event_available_outlined);
    } else {
      // Nhiều ca: ô ca giãn đều cho kín. Ít ca: phần còn lại là số ca 7 ngày tới.
      body = LayoutBuilder(builder: (context, c) {
        const tileH = 56.0, gap = 8.0;
        final lead = water == null ? 0 : 1;
        final n = math.min(shown.length + lead,
            math.max(1, (c.maxHeight + gap) ~/ (tileH + gap)));
        final free = c.maxHeight - n * (tileH + gap);
        final bars = free >= 52 && perDay.any((v) => v > 0);
        // Chỉ có dòng nhắc tưới: để ô đúng cỡ, không kéo cao hết khung.
        final withChart = bars || shown.isEmpty;
        Widget tile(int i) => i < lead
            ? WaterReminderTile(advice: water!, compact: true)
            : ShiftTile(shift: shown[i - lead], compact: true);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < n; i++) ...[
              if (i > 0) const SizedBox(height: gap),
              if (withChart)
                SizedBox(height: tileH, child: tile(i))
              else
                Expanded(child: tile(i)),
            ],
            if (withChart) ...[
              const SizedBox(height: gap),
              if (free >= 90 && bars) ...[
                OvText('7 ngày tới'.tr, strong: true),
                const SizedBox(height: 4),
              ],
              Expanded(
                  child: bars
                      ? chart()
                      : OvEmpty('Không có ca nào đang chờ.'.tr,
                          icon: Icons.event_available_outlined)),
            ],
          ],
        );
      });
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: app.inProgress,
      trailing: size == OvSize.s || up.isEmpty
          ? null
          : OvText('{0} ca · Xem tất cả'.trf([up.length]),
              color: scheme.primary, strong: true),
      onTap: () => _openWide(context, ref, id, () => _open(ref)),
      child: body,
    );
  }
}

// ------------------------------------------------------------------------ Kho

class _StockW extends ConsumerWidget {
  const _StockW(this.size);
  final OvSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'stock';
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    final items = ref.watch(stockItemsProvider);
    final value = items.fold<int>(0, (s, e) => s + e.stockValue);
    final low = items.where((e) => e.level == StockLevel.low).toList();
    final out = items.where((e) => e.level == StockLevel.out).toList();
    final okN = items.length - low.length - out.length;
    final bad = low.length + out.length;
    final lvlColors = [app.stockOk, app.stockLow, app.stockOut];
    final lvlCounts = [okN, low.length, out.length];
    final byKind = [
      for (final k in StockKind.values)
        items
            .where((e) => e.kind == k)
            .fold<int>(0, (s, e) => s + e.stockValue),
    ];
    final kindColors = [scheme.primary, scheme.tertiary];

    Widget chip() => Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color:
                (bad > 0 ? app.stockLow : app.stockOk).withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            bad > 0 ? '{0} sắp hết'.trf([bad]) : 'Đủ hàng'.tr,
            maxLines: 1,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: bad > 0 ? app.stockLow : app.stockOk),
          ),
        );

    Widget donut(double d) => OvDonut(
          values: byKind,
          colors: kindColors,
          size: d,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${items.length}',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            OvText('món'.tr, size: 10),
          ]),
        );

    Widget head({required double bigSize}) => LayoutBuilder(
        builder: (context, c) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OvBig(_short(value), size: bigSize),
                  const SizedBox(height: 2),
                  OvText('{0} mặt hàng'.trf([items.length])),
                  const Spacer(),
                  Align(alignment: Alignment.centerLeft, child: chip()),
                ],
              ),
            ),
            Center(
                child: donut(
                    math.min(c.maxHeight, c.maxWidth * 0.45).clamp(60, 190))),
          ],
        ));

    Widget body;
    switch (size) {
      case OvSize.s:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OvBig(_short(value), size: 28),
            const SizedBox(height: 2),
            OvText('{0} mặt hàng'.trf([items.length])),
            const SizedBox(height: 6),
            Align(alignment: Alignment.centerLeft, child: chip()),
            _fill(
                90,
                () => LayoutBuilder(
                    builder: (context, c) => Center(
                        child: donut(math.min(
                            120, math.min(c.maxHeight, c.maxWidth)))))),
            OvStackBar(lvlCounts, lvlColors, height: 8),
          ],
        );
      case OvSize.m:
        body = Column(children: [
          Expanded(child: head(bigSize: 28)),
          const SizedBox(height: 6),
          OvStackBar(lvlCounts, lvlColors, height: 8),
        ]);
      case OvSize.l:
        // Hết và sắp hết lên trước, còn chỗ thì tới các mặt hàng giá trị lớn.
        final rows = [
          ...out,
          ...low,
          ...items.where((e) => e.level == StockLevel.ok).toList()
            ..sort((a, b) => b.stockValue.compareTo(a.stockValue)),
        ];
        // Ít mặt hàng thì vòng tròn to ra cho kín.
        body = LayoutBuilder(
            builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
                height: (box.maxHeight - 50 - math.max(2, rows.length) * 22)
                    .clamp(100.0, 190.0),
                child: head(bigSize: 30)),
            const SizedBox(height: 6),
            Row(children: [
              for (var i = 0; i < 2; i++)
                Expanded(
                  child: OvLegend(kindColors[i], StockKind.values[i].label,
                      _short(byKind[i])),
                ),
            ]),
            const SizedBox(height: 8),
            OvStackBar(lvlCounts, lvlColors),
            const SizedBox(height: 8),
            Expanded(
              child: rows.isEmpty
                  ? OvEmpty('Chưa có mặt hàng nào.'.tr,
                      icon: Icons.inventory_2_outlined)
                  : LayoutBuilder(
                      builder: (context, c) => _spread([
                        for (final e
                            in rows.take(math.max(1, c.maxHeight ~/ 20)))
                          Row(children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: e.level.color(context)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                                child:
                                    OvText(e.name, strong: true, size: 12.5)),
                            OvText('${VnFormat.number(e.quantity)} ${e.unit}',
                                size: 12),
                          ]),
                      ]),
                    ),
            ),
          ],
        ));
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: scheme.tertiary,
      onTap: () => _openWide(context, ref, id, () => ref.read(navControllerProvider).goTo(AppTab.inventory)),
      child: body,
    );
  }
}

// --------------------------------------------------------------- Công & nợ

class _LaborW extends ConsumerWidget {
  const _LaborW(this.size);
  final OvSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'labor';
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    final sp = _spans(ref, id);
    final labor = ref.watch(laborProvider);
    final pays = ref.watch(paymentsProvider);
    final rows =
        LaborLedger.byWorker(labor: labor, payments: pays, span: sp.span);
    final owed = rows.fold<int>(0, (s, w) => s + (w.owed > 0 ? w.owed : 0));
    final debtors = rows.where((w) => w.owed > 0).toList();
    final earned = rows.fold<int>(0, (s, w) => s + w.earned);
    final paid = rows.fold<int>(0, (s, w) => s + w.paid);
    int? prevEarned;
    if (sp.prev != null) {
      prevEarned =
          LaborLedger.byWorker(labor: labor, payments: pays, span: sp.prev!)
              .fold<int>(0, (s, w) => s + w.earned);
    }
    final delta = prevEarned == null ? null : _pct(earned, prevEarned);
    final maxOwed = debtors.isEmpty ? 1 : debtors.first.owed;
    final cols = ovSeries(scheme);

    Widget chart(int count) => _monthBars(
        CostStats.last12(
            facts: ref.watch(costFactsProvider),
            expenses: const [],
            now: DateTime.now()),
        (m) => m.labor,
        scheme.primary,
        count);

    // Người còn nợ; ít người thì phần còn lại là tiền công theo tháng.
    Widget ranks(double labelW) => LayoutBuilder(builder: (context, c) {
          const rowH = 22.0;
          final n = math.min(debtors.length, math.max(1, c.maxHeight ~/ rowH));
          final rows = [
            for (var i = 0; i < n; i++)
              OvRankRow(
                label: debtors[i].worker,
                value: _short(debtors[i].owed),
                fraction: debtors[i].owed / maxOwed,
                color: cols[i % cols.length],
                labelW: labelW,
              ),
          ];
          final free = c.maxHeight - n * rowH;
          if (free < 60) return _spread(rows);
          return Column(children: [
            SizedBox(height: n * rowH, child: _spread(rows)),
            const SizedBox(height: 8),
            Expanded(child: chart(c.maxWidth < 220 ? 6 : 12)),
          ]);
        });

    Widget body;
    switch (size) {
      case OvSize.s:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OvBig(_short(owed),
                size: 26, color: owed > 0 ? app.moneyOut : null),
            const SizedBox(height: 2),
            OvText('còn nợ công'.tr),
            const SizedBox(height: 1),
            OvText('{0} người'.trf([debtors.length]), strong: true),
            _fill(64, () => chart(6)),
            OvText('Công kỳ này {0}'.trf([_short(earned)])),
            const SizedBox(height: 5),
            OvStackBar([
              paid,
              math.max(0, earned - paid)
            ], [
              app.moneyIn,
              scheme.surfaceContainerHighest
            ], height: 8),
          ],
        );
      case OvSize.m:
        body = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OvBig(_short(owed),
                      size: 28, color: owed > 0 ? app.moneyOut : null),
                  const SizedBox(height: 2),
                  OvText('còn nợ công'.tr),
                  const Spacer(),
                  OvDelta(delta),
                  const SizedBox(height: 3),
                  OvText('Công {0}'.trf([_short(earned)])),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 6,
              child: debtors.isEmpty
                  ? OvEmpty('Không còn nợ công.'.tr,
                      icon: Icons.check_circle_outline)
                  : ranks(52),
            ),
          ],
        );
      case OvSize.l:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OvBig(VnFormat.money(owed),
                size: 34, color: owed > 0 ? app.moneyOut : null),
            const SizedBox(height: 2),
            OvText('còn nợ công (tất cả thời gian)'.tr),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                  child: _MiniFigure('Công kỳ này'.tr, _short(earned), delta)),
              const SizedBox(width: 10),
              Expanded(child: _MiniFigure('Đã trả'.tr, _short(paid), null)),
            ]),
            const SizedBox(height: 8),
            OvStackBar([paid, math.max(0, earned - paid)],
                [app.moneyIn, scheme.surfaceContainerHighest]),
            const SizedBox(height: 12),
            Expanded(
              child: debtors.isNotEmpty
                  ? ranks(80)
                  : labor.isEmpty
                      ? OvEmpty('Không còn nợ công.'.tr,
                          icon: Icons.check_circle_outline)
                      : chart(12),
            ),
          ],
        );
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: app.moneyOut,
      trailing: _pills(size, id),
      onTap: () => _openWide(context, ref, id, () => _goStats(ref, id, StatsSub.money)),
      child: body,
    );
  }
}

class _MiniFigure extends StatelessWidget {
  const _MiniFigure(this.label, this.value, this.delta);
  final String label;
  final String value;
  final double? delta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          OvText(label, size: 11),
          const SizedBox(height: 2),
          Row(children: [
            Flexible(child: OvBig(value, size: 18)),
            if (delta != null) ...[
              const SizedBox(width: 6),
              OvDelta(delta),
            ],
          ]),
        ],
      ),
    );
  }
}

// -------------------------------------------------------- Thu hoạch & lãi

class _HarvestW extends ConsumerWidget {
  const _HarvestW(this.size);
  final OvSize size;

  SeasonSummary _sum(List<HarvestBatchView> all, DateSpan span,
      List<CostFact> facts, List<ExpenseEntry> exp) {
    final batches = [
      for (final b in all)
        if (span.contains(b.date)) b
    ];
    return SeasonSummary.of(
        batches, CostStats.of(facts: facts, expenses: exp, span: span));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'harvest';
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    final sp = _spans(ref, id);
    final all = ref.watch(harvestProvider);
    final facts = ref.watch(statsCostFactsProvider);
    final exp = ref.watch(expensesProvider);
    final cur = _sum(all, sp.span, facts, exp);
    final prev = sp.prev == null ? null : _sum(all, sp.prev!, facts, exp);
    final delta = prev == null ? null : _pct(cur.revenue, prev.revenue);
    final grades = [
      for (final g in HarvestGrade.values)
        if ((cur.kgByGrade[g] ?? 0) > 0) g,
    ];
    final cols = ovSeries(scheme);
    final profitColor = cur.profit >= 0 ? app.moneyIn : app.moneyOut;
    String kg(double v) => '${VnFormat.number(v)} kg';

    Widget body;
    // Tỉ trọng các loại hàng (chỗ trống của ô cao).
    Widget gradePie() => LayoutBuilder(
        builder: (context, c) => Center(
              child: OvDonut(
                values: [for (final g in grades) cur.kgByGrade[g]!],
                colors: [for (var i = 0; i < grades.length; i++) cols[i]],
                size: math.min(220, math.min(c.maxHeight, c.maxWidth)),
                stroke: math.min(c.maxHeight, c.maxWidth) > 140 ? 18 : 11,
              ),
            ));

    if (cur.batches.isEmpty) {
      body = OvEmpty('Chưa có đợt thu hoạch trong {0}'.trf([sp.span.label]),
          icon: Icons.shopping_basket_outlined);
    } else {
      switch (size) {
        case OvSize.s:
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OvBig(_short(cur.revenue), size: 28, color: app.moneyIn),
              const SizedBox(height: 2),
              OvText(kg(cur.totalKg)),
              const SizedBox(height: 4),
              OvDelta(delta),
              _fill(80, gradePie),
              OvText(
                  '{0} {1}'.trf([
                    cur.profit >= 0 ? 'Lãi'.tr : 'Lỗ'.tr,
                    _short(cur.profit.abs()),
                  ]),
                  strong: true,
                  color: profitColor),
            ],
          );
        case OvSize.m:
          final maxKg = grades.isEmpty
              ? 1.0
              : grades.map((g) => cur.kgByGrade[g]!).reduce(math.max);
          body = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OvBig(_short(cur.revenue), size: 28, color: app.moneyIn),
                    const SizedBox(height: 2),
                    OvText('{0} · {1} đợt'
                        .trf([kg(cur.totalKg), cur.batches.length])),
                    const SizedBox(height: 4),
                    OvDelta(delta),
                    _fill(80, gradePie),
                    OvText(
                        '{0} {1}'.trf([
                          cur.profit >= 0 ? 'Lãi'.tr : 'Lỗ'.tr,
                          _short(cur.profit.abs()),
                        ]),
                        strong: true,
                        color: profitColor),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 6,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < math.min(3, grades.length); i++) ...[
                      OvRankRow(
                        label: grades[i].label.replaceFirst('Hàng ', ''),
                        value: VnFormat.number(cur.kgByGrade[grades[i]]!),
                        fraction: cur.kgByGrade[grades[i]]! / maxKg,
                        color: cols[i],
                        labelW: 28,
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
            ],
          );
        case OvSize.l:
          final maxMoney = math.max(1, math.max(cur.revenue, cur.cost.total));
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OvBig(VnFormat.money(cur.revenue), size: 34, color: app.moneyIn),
              const SizedBox(height: 4),
              Row(children: [
                OvDelta(delta),
                const SizedBox(width: 8),
                Expanded(
                    child: OvText('{0} · {1} đợt · {2}'.trf([
                  kg(cur.totalKg),
                  cur.batches.length,
                  sp.span.label,
                ]))),
              ]),
              const SizedBox(height: 12),
              OvRankRow(
                  label: 'Thu'.tr,
                  value: _short(cur.revenue),
                  fraction: cur.revenue / maxMoney,
                  color: app.moneyIn,
                  labelW: 46),
              const SizedBox(height: 6),
              OvRankRow(
                  label: 'Chi'.tr,
                  value: _short(cur.cost.total),
                  fraction: cur.cost.total / maxMoney,
                  color: app.moneyOut,
                  labelW: 46),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: profitColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(children: [
                  Icon(
                      cur.profit >= 0 ? Icons.trending_up : Icons.trending_down,
                      color: profitColor,
                      size: 20),
                  const SizedBox(width: 8),
                  OvText(cur.profit >= 0 ? 'Lãi'.tr : 'Lỗ'.tr, strong: true),
                  const Spacer(),
                  Text(VnFormat.money(cur.profit.abs()),
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: profitColor)),
                ]),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: grades.isEmpty
                    ? OvEmpty('Chưa có đợt thu hoạch'.tr,
                        icon: Icons.shopping_basket_outlined)
                    : LayoutBuilder(builder: (context, c) {
                        final legend = Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            for (var i = 0; i < grades.length; i++)
                              OvLegend(
                                  cols[i],
                                  grades[i].label.replaceFirst('Hàng ', ''),
                                  kg(cur.kgByGrade[grades[i]]!)),
                          ],
                        );
                        // Chỗ cao: vòng tròn to ở trên, chú giải ở dưới.
                        if (c.maxHeight > c.maxWidth * 0.55) {
                          return Column(children: [
                            Expanded(child: gradePie()),
                            const SizedBox(height: 10),
                            legend,
                          ]);
                        }
                        return Row(children: [
                          SizedBox(
                              width: math.min(c.maxHeight, c.maxWidth * 0.45),
                              child: gradePie()),
                          const SizedBox(width: 14),
                          Expanded(child: legend),
                        ]);
                      }),
              ),
            ],
          );
      }
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: app.moneyIn,
      trailing: _pills(size, id),
      onTap: () => _openWide(context, ref, id, () => _goStats(ref, id, StatsSub.recap)),
      child: body,
    );
  }
}

// --------------------------------------------------------------- Chu kỳ

class _CycleW extends ConsumerWidget {
  const _CycleW(this.size);
  final OvSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'cycle';
    final scheme = Theme.of(context).colorScheme;
    final app = context.appColors;
    final c = ref.watch(cycleStatusProvider).value;
    final phi = ref.watch(phiAlertsProvider).value ?? const [];
    Widget body;
    if (c == null) {
      body = OvEmpty('Chưa có chu kỳ'.tr, icon: Icons.local_florist_outlined);
    } else {
      final age = c.fruitAge;
      final inWin = c.inHarvestWindow;
      final color = inWin ? app.done : scheme.primary;
      Widget ring(double sz) => OvDonut(
            values: [c.progress, 1 - c.progress],
            colors: [color, scheme.surfaceContainerHighest],
            size: sz,
            stroke: sz > 80 ? sz * 0.11 : 9,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                age != null ? '$age' : '${c.daysSinceBloom ?? '—'}',
                style: TextStyle(
                    fontSize: sz > 80 ? sz * 0.22 : 19, fontWeight: FontWeight.w800),
              ),
              // Vòng nhỏ: chữ tự thu lại, không đè lên vòng.
              SizedBox(
                width: sz * 0.66,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: OvText(
                      age != null ? 'ngày tuổi trái'.tr : 'ngày sau hoa'.tr,
                      size: 9.5),
                ),
              ),
            ]),
          );
      String window() => c.harvestFrom == null
          ? '—'
          : '${VnFormat.dayMonth(c.harvestFrom!)} – ${VnFormat.dayMonth(c.harvestTo ?? c.harvestFrom!)}';
      switch (size) {
        case OvSize.s:
          body = Column(children: [
            Expanded(
              child: LayoutBuilder(
                  builder: (context, c) => Center(
                      child: ring(math.min(c.maxHeight - 4, c.maxWidth)
                          .clamp(60, 160)))),
            ),
            const SizedBox(height: 2),
            OvText(c.plotName, strong: true),
          ]);
        case OvSize.m:
          body = LayoutBuilder(
              builder: (context, box) => Row(children: [
            ring(math.min(box.maxHeight, box.maxWidth * 0.42).clamp(80, 160)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OvText(c.plotName, strong: true, size: 14),
                  const SizedBox(height: 4),
                  if (c.daysSinceBloom != null)
                    OvText('Ra hoa ngày {0}'.trf([c.daysSinceBloom])),
                  const SizedBox(height: 2),
                  OvText('Thu hoạch {0}'.trf([window()])),
                  const SizedBox(height: 6),
                  if (inWin)
                    OvText('Đang trong thời gian thu hoạch'.tr,
                        strong: true, color: app.done),
                ],
              ),
            ),
          ]));
        case OvSize.l:
          // Ít thuốc cách ly thì vòng to ra, còn lại giãn đều các dòng thuốc.
          body = LayoutBuilder(builder: (context, box) {
            const other = 84.0, rowH = 22.0;
            final n = math.min(phi.length,
                math.max(1, (box.maxHeight - other - 110) ~/ rowH));
            final phiH = phi.isEmpty ? 56.0 : n * rowH;
            return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                ring(math
                    .min(box.maxHeight - other - phiH, box.maxWidth * 0.45)
                    .clamp(80, 170)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OvText(c.plotName, strong: true, size: 15),
                      const SizedBox(height: 6),
                      if (c.daysSinceBloom != null)
                        OvText('Ra hoa ngày {0}'.trf([c.daysSinceBloom])),
                      const SizedBox(height: 2),
                      OvText('Thu hoạch {0}'.trf([window()])),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                    value: c.progress, minHeight: 8, color: color),
              ),
              const SizedBox(height: 4),
              Row(children: [
                OvText('Xổ nhụy'.tr, size: 10.5),
                const Spacer(),
                OvText('{0}%'.trf([(c.progress * 100).round()]),
                    strong: true, size: 11),
                const Spacer(),
                const OvText('Ngày 120', size: 10.5),
              ]),
              const SizedBox(height: 12),
              OvText('Thuốc đang cách ly'.tr, strong: true),
              const SizedBox(height: 6),
              Expanded(
                child: phi.isEmpty
                    ? OvEmpty('Không có thuốc đang cách ly.'.tr,
                        icon: Icons.shield_outlined)
                    : _spread([
                        for (final p in phi.take(n))
                          Row(children: [
                            Icon(Icons.shield_outlined,
                                size: 14, color: app.stockLow),
                            const SizedBox(width: 6),
                            Expanded(child: OvText(p.itemName, strong: true)),
                            OvText('còn {0} ngày'.trf([p.daysLeft])),
                          ]),
                      ]),
              ),
            ],
          );
          });
      }
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: app.done,
      onTap: Breakpoints.isWide(MediaQuery.sizeOf(context))
          ? () => _openWide(context, ref, id)
          : null,
      child: body,
    );
  }
}

// ------------------------------------------------------------- Thời tiết

class _WeatherW extends ConsumerWidget {
  const _WeatherW(this.size);
  final OvSize size;

  static IconData _icon(WeatherDailyRow? r) {
    if ((r?.rain ?? 0) >= 10) return Icons.thunderstorm_outlined;
    if ((r?.rain ?? 0) >= 1) return Icons.water_drop_outlined;
    return Icons.wb_sunny_outlined;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'weather';
    final scheme = Theme.of(context).colorScheme;
    final rows = ref.watch(weatherRowsProvider).value ?? const [];
    final today = DateTime.now();
    WeatherDailyRow? at(DateTime d) {
      for (final r in rows) {
        if (Day.same(r.date, d)) return r;
      }
      return null;
    }

    final t = at(today);
    const warm = Color(0xFFF59E0B);
    String deg(double? v) => v == null ? '—' : '${v.round()}°';
    final days = [
      for (var i = 0; i < (size == OvSize.l ? 7 : 5); i++) Day.add(today, i),
    ];
    final rain = [for (final d in days) (at(d)?.rain ?? 0).toDouble()];
    final labels = [for (final d in days) VnFormat.weekdayShort(d)];

    // Bình minh – nắng đỉnh – hoàng hôn (tính offline theo vị trí vườn) và UV.
    final loc = ref.watch(gardenLocationProvider).value ?? const GardenLocation();
    final sun = SunTimes.of(today, lat: loc.lat, lng: loc.lng);
    final uv = ref.watch(weatherControllerProvider).snapshot?.on(today)?.uv;
    final arcLabels = ['Bình minh'.tr, 'Nắng đỉnh'.tr, 'Hoàng hôn'.tr];
    Widget arc(double h) => OvSunArc(
          sunrise: sun.sunrise,
          noon: sun.noon,
          sunset: sun.sunset,
          nowMin: today.hour * 60 + today.minute,
          color: warm,
          arcHeight: h,
          labels: arcLabels,
        );

    Widget body;
    if (rows.isEmpty && size != OvSize.l && size != OvSize.m) {
      body = OvEmpty('Chưa có dữ liệu thời tiết.'.tr,
          icon: Icons.cloud_off_outlined);
    } else {
      switch (size) {
        case OvSize.s:
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Icon(_icon(t), color: warm, size: 28),
                const SizedBox(width: 8),
                Flexible(child: OvBig(deg(t?.tmax), size: 30)),
              ]),
              const SizedBox(height: 2),
              OvText('Thấp nhất {0}'.trf([deg(t?.tmin)])),
              _fill(
                  64,
                  () => OvColumns(
                      values: rain,
                      labels: labels,
                      color: scheme.primary,
                      highlight: 0)),
              Row(children: [
                Icon(Icons.water_drop_outlined,
                    size: 14, color: scheme.primary),
                const SizedBox(width: 3),
                Flexible(
                  child: OvText('{0} mm'.trf([VnFormat.number(t?.rain ?? 0)]),
                      strong: true),
                ),
                const SizedBox(width: 6),
                Flexible(child: OvUvChip(uv, showLevel: false)),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.wb_twilight, size: 14, color: warm),
                const SizedBox(width: 3),
                OvText(
                    '${SunTimes.hhmm(sun.sunrise)} · ${SunTimes.hhmm(sun.sunset)}',
                    size: 11),
              ]),
            ],
          );
        case OvSize.m:
          body = Row(children: [
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(_icon(t), color: warm, size: 24),
                    const SizedBox(width: 6),
                    Flexible(child: OvBig(deg(t?.tmax), size: 30)),
                  ]),
                  const SizedBox(height: 2),
                  OvText('{0} – {1}'.trf([deg(t?.tmin), deg(t?.tmax)])),
                  const Spacer(),
                  OvText('Mưa {0} mm'.trf([VnFormat.number(t?.rain ?? 0)]),
                      strong: true),
                  const SizedBox(height: 3),
                  Align(
                      alignment: Alignment.centerLeft, child: OvUvChip(uv)),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              flex: 6,
              child: LayoutBuilder(
                  builder: (context, c) => Center(
                      child: arc((c.maxHeight - 36)
                          .clamp(48, math.max(48, c.maxWidth * 0.55))))),
            ),
          ]);
        case OvSize.l:
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Icon(_icon(t), color: warm, size: 34),
                const SizedBox(width: 10),
                OvBig(deg(t?.tmax), size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OvText('Thấp nhất {0}'.trf([deg(t?.tmin)])),
                      OvText('Mưa {0} mm'.trf([VnFormat.number(t?.rain ?? 0)]),
                          strong: true),
                    ],
                  ),
                ),
                OvUvChip(uv),
              ]),
              const SizedBox(height: 8),
              arc(52),
              const SizedBox(height: 8),
              SizedBox(
                height: 70,
                child: CustomPaint(
                  painter: _TempRangePainter(
                    mins: [for (final d in days) at(d)?.tmin],
                    maxs: [for (final d in days) at(d)?.tmax],
                    labels: labels,
                    color: warm,
                    textColor: scheme.onSurfaceVariant,
                    track: scheme.surfaceContainerHighest,
                  ),
                  size: Size.infinite,
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: OvColumns(
                    values: rain,
                    labels: [
                      for (var i = 0; i < days.length; i++)
                        rain[i] > 0 ? VnFormat.number(rain[i]) : '·',
                    ],
                    color: scheme.primary,
                    highlight: 0),
              ),
            ],
          );
      }
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: warm,
      onTap: Breakpoints.isWide(MediaQuery.sizeOf(context))
          ? () => _openWide(context, ref, id)
          : null,
      child: body,
    );
  }
}

class _TempRangePainter extends CustomPainter {
  _TempRangePainter({
    required this.mins,
    required this.maxs,
    required this.labels,
    required this.color,
    required this.textColor,
    required this.track,
  });
  final List<double?> mins;
  final List<double?> maxs;
  final List<String> labels;
  final Color color;
  final Color textColor;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final vals = [...mins, ...maxs].whereType<double>().toList();
    if (vals.isEmpty) return;
    final lo = vals.reduce(math.min) - 1;
    final hi = vals.reduce(math.max) + 1;
    final n = labels.length;
    final colW = size.width / n;
    const top = 14.0;
    final bottom = size.height - 16;
    double y(double v) => bottom - (v - lo) / (hi - lo) * (bottom - top);
    for (var i = 0; i < n; i++) {
      final cx = colW * i + colW / 2;
      final a = mins[i];
      final b = maxs[i];
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(cx - 3, top, cx + 3, bottom),
              const Radius.circular(3)),
          Paint()..color = track);
      if (a != null && b != null) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTRB(cx - 3, y(b), cx + 3, math.max(y(a), y(b) + 6)),
                const Radius.circular(3)),
            Paint()..color = color);
        _text(canvas, '${b.round()}°', Offset(cx, y(b) - 8), textColor,
            bold: true);
      }
      _text(canvas, labels[i], Offset(cx, size.height - 6), textColor);
    }
  }

  void _text(Canvas c, String s, Offset center, Color col,
      {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
          text: s,
          style: TextStyle(
              fontSize: 9.5,
              color: col,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_TempRangePainter o) =>
      o.mins != mins || o.maxs != maxs || o.color != color || o.track != track;
}

// --------------------------------------------------------------- Hôm nay

class _TodayW extends ConsumerWidget {
  const _TodayW(this.size);
  final OvSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const id = 'today';
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final lunar = LunarDate.fromSolar(now);
    final shifts = ref.watch(shiftsProvider);
    final week = TodayRules.inWeek(shifts, now);
    final lunarText = 'Âm lịch {0}/{1}'.trf([lunar.day, lunar.month]);
    final term = SolarTerm.on(now);
    final (nextTerm, nextDays) = SolarTerm.next(now);

    Widget body;
    switch (size) {
      case OvSize.s:
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OvBig('${now.day}', size: 34),
            const SizedBox(height: 2),
            OvText(VnFormat.weekdayLong(now), strong: true, size: 13),
            _fill(
                70,
                () => Center(
                    child: _MiniFigure('{0} sau'.trf([nextTerm.name]),
                        '{0} ngày'.trf([nextDays]), null))),
            OvText('Tiết {0}'.trf([term.name]),
                strong: true, color: scheme.primary),
            OvText(lunarText),
          ],
        );
      case OvSize.m:
        body = Row(children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OvBig('${now.day}', size: 34),
                const SizedBox(height: 2),
                OvText(VnFormat.weekdayLong(now), strong: true, size: 13),
                const Spacer(),
                OvText(lunarText),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MiniFigure('Tiết khí'.tr, term.name, null),
                const SizedBox(height: 8),
                _MiniFigure('{0} sau'.trf([nextTerm.name]),
                    '{0} ngày'.trf([nextDays]), null),
              ],
            ),
          ),
        ]);
      case OvSize.l:
        final first = DateTime(now.year, now.month, 1);
        final lead = first.weekday - 1;
        final dim = DateTime(now.year, now.month + 1, 0).day;
        final withShift = <int>{
          for (final s in shifts)
            if (s.date.year == now.year && s.date.month == now.month)
              s.date.day,
        };
        final rows = ((lead + dim) / 7).ceil();
        const wd = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              OvBig('${now.day}', size: 38),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OvText(VnFormat.weekdayLong(now), strong: true, size: 14),
                    OvText('$lunarText · ${'Tiết {0}'.trf([term.name])}'),
                  ],
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              for (final w in wd)
                Expanded(
                    child: Center(child: OvText(w, size: 10.5, strong: true))),
            ]),
            const SizedBox(height: 4),
            Expanded(
              child: Column(children: [
                for (var r = 0; r < rows; r++)
                  Expanded(
                    child: Row(children: [
                      for (var c = 0; c < 7; c++)
                        Expanded(
                          child: Builder(builder: (_) {
                            final d = r * 7 + c - lead + 1;
                            if (d < 1 || d > dim) return const SizedBox();
                            final isToday = d == now.day;
                            return Center(
                              child: Container(
                                width: 26,
                                height: 26,
                                alignment: Alignment.center,
                                decoration:
                                    isToday ? selectedDayDecoration(scheme) : null,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  alignment: Alignment.center,
                                  children: [
                                    Text('$d',
                                        style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: isToday
                                                ? FontWeight.w800
                                                : FontWeight.w500,
                                            color: isToday
                                                ? scheme.onPrimary
                                                : scheme.onSurface)),
                                    if (withShift.contains(d))
                                      Positioned(
                                        bottom: -4,
                                        child: Container(
                                          width: 4,
                                          height: 4,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: isToday
                                                ? scheme.onPrimary
                                                : scheme.tertiary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                  child: OvLegend(scheme.tertiary, 'Tuần này'.tr,
                      '${week.length} ${'ca'.tr}')),
              Expanded(
                  child: OvLegend(context.appColors.moneyOut, 'Tiết kế'.tr,
                      '${nextTerm.name} · ${'{0} ngày'.trf([nextDays])}')),
            ]),
          ],
        );
    }
    return OvCard(
      icon: ovMeta[id]!.$2,
      title: _title(id),
      accent: scheme.secondary,
      onTap: Breakpoints.isWide(MediaQuery.sizeOf(context))
          ? () => _openWide(context, ref, id)
          : null,
      child: body,
    );
  }
}
