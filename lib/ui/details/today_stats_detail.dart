import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/money_rules.dart';
import '../../state/data_providers.dart';
import '../../state/money_period.dart';
import '../../state/db_providers.dart';
import '../../state/diary_range.dart';
import '../../state/today_stats.dart';
import 'detail_parts.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/choice.dart';

/// Chọn kỳ Tuần / Tháng / Vụ (dùng ở ô Hôm nay và khung chi tiết).
class StatsPeriodChips extends ConsumerWidget {
  const StatsPeriodChips({super.key, required this.provider});

  final NotifierProvider<StatsPeriodNotifier, int> provider;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(provider);
    return ChoiceTray(
        child: Row(
      spacing: ChoiceStyle.of(context).gap,
      children: [
        for (var i = 0; i < statsPeriodKinds.length; i++)
          if (i < 3 || i == idx) ...[
          Expanded(
            child: ChoiceChip(
              visualDensity: VisualDensity.compact,
              labelPadding: EdgeInsets.zero,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: SizedBox(
                width: double.infinity,
                child: Text(statsPeriodKinds[i].label,
                    textAlign: TextAlign.center, maxLines: 1),
              ),
              selected: idx == i,
              onSelected: (_) => ref.read(provider.notifier).set(i),
            ),
          ),
        ],
      ],
    ));
  }
}

/// 4 nhóm chi phí của một kỳ: (nhãn, số tiền, màu).
List<(String, int, Color)> costParts(PeriodCost c, ColorScheme s) => [
      ('Phân thuốc'.tr, c.drug, s.primary),
      ('Vật tư'.tr, c.supply, s.secondary),
      ('Công'.tr, c.labor, s.tertiary),
      ('Chi phí khác'.tr, c.other, s.outline),
    ];

/// Biểu đồ tròn chi phí (tâm: tổng).
class CostPie extends StatelessWidget {
  const CostPie({super.key, required this.parts, required this.total});

  final List<(String, int, Color)> parts;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        PieChart(PieChartData(
          sectionsSpace: 2,
          centerSpaceRadius: double.infinity,
          sections: [
            for (final (_, v, c) in parts)
              if (v > 0)
                PieChartSectionData(
                    value: v.toDouble(), color: c, radius: 16, showTitle: false),
            if (total == 0)
              PieChartSectionData(
                  value: 1,
                  color: theme.colorScheme.surfaceContainerHigh,
                  radius: 16,
                  showTitle: false),
          ],
        )),
        Padding(
          padding: const EdgeInsets.all(14),
          child: FittedBox(
            child: Text(VnFormat.moneyCompact(total),
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }
}

/// Khung chi tiết: thống kê chi phí (bản thu gọn của Tiền › Thống kê).
class CostStatsDetail extends ConsumerWidget {
  const CostStatsDetail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(costStatsPeriodProvider);
    final span = ref.watch(statsSpanProvider(idx));
    final facts = ref.watch(statsCostFactsProvider);
    final expenses = ref.watch(expensesProvider);
    final shifts = ref.watch(shiftsProvider);
    final trees = ref.watch(totalTreesProvider).value ?? 0;
    final scheme = Theme.of(context).colorScheme;
    final cost = CostStats.of(facts: facts, expenses: expenses, span: span);
    final before =
        CostStats.of(facts: facts, expenses: expenses, span: span.lastYear());
    final change = span.unbounded ? null : cost.changeVs(before);
    final inSpan = [
      for (final s in shifts)
        if (s.status != ShiftStatus.planned && span.contains(s.date)) s,
    ];
    final avgShift = inSpan.isEmpty
        ? 0
        : inSpan.fold<int>(0, (s, e) => s + e.totalCost) ~/ inSpan.length;
    final parts = costParts(cost, scheme);
    String pct(int v) =>
        '${cost.total == 0 ? 0 : (v * 100 / cost.total).round()}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader('Thống kê chi phí'.tr, trailing: span.label),
        const SizedBox(height: 6),
        StatsPeriodChips(provider: costStatsPeriodProvider),
        const SizedBox(height: 12),
        SizedBox(height: 170, child: CostPie(parts: parts, total: cost.total)),
        const SizedBox(height: 8),
        for (final (label, value, color) in parts)
          DetailRow(
            leading: CircleAvatar(radius: 6, backgroundColor: color),
            title: label,
            subtitle: pct(value),
            trailing: VnFormat.moneyCompact(value),
          ),
        const SizedBox(height: 8),
        DetailStats([
          ('Bình quân / ca'.tr, VnFormat.moneyCompact(avgShift), null),
          (
            'Bình quân / cây'.tr,
            trees <= 0 ? '—' : VnFormat.moneyCompact(cost.perTree(trees)),
            null
          ),
          (
            'So cùng kỳ'.tr,
            change == null
                ? '—'
                : '${change >= 0 ? '+' : '−'}${change.abs().toStringAsFixed(0)}%',
            change == null
                ? null
                : (change > 0
                    ? context.appColors.moneyOut
                    : context.appColors.moneyIn),
          ),
        ]),
        if (cost.laborUnits > 0)
          DetailRow(
              title: 'Công làm'.tr,
              subtitle: '{0} công'.trf([VnFormat.number(cost.laborUnits)])),
      ],
    );
  }
}

/// Số ca đã làm trong kỳ [span], theo loại việc (giảm dần).
({List<Shift> done, WorkStats stats, List<MapEntry<String, int>> entries})
    workInSpan(List<Shift> shifts, DateSpan span) {
  final done = [
    for (final s in shifts)
      if ((s.status == ShiftStatus.done || s.status == ShiftStatus.endedEarly) &&
          span.contains(s.date))
        s,
  ];
  final stats = WorkStats.of(done);
  final entries = stats.byType.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return (done: done, stats: stats, entries: entries);
}

/// Khung chi tiết: thống kê ca làm theo loại (bản thu gọn của Nhật ký › Thống kê).
class WorkStatsDetail extends ConsumerWidget {
  const WorkStatsDetail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(workStatsPeriodProvider);
    final span = ref.watch(statsSpanProvider(idx));
    final r = workInSpan(ref.watch(shiftsProvider), span);
    final scheme = Theme.of(context).colorScheme;
    final max = r.entries.isEmpty ? 1 : r.entries.first.value;
    final planned = [
      for (final s in ref.watch(shiftsProvider))
        if (s.status == ShiftStatus.planned && span.contains(s.date)) s,
    ].length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader('Thống kê ca làm'.tr, trailing: span.label),
        const SizedBox(height: 6),
        StatsPeriodChips(provider: workStatsPeriodProvider),
        const SizedBox(height: 8),
        DetailStats([
          ('Ca đã làm'.tr, '${r.done.length}', null),
          ('Dự kiến'.tr, '$planned', null),
          (
            'Tưới'.tr,
            r.stats.waterCount == 0
                ? '—'
                : '{0} lần'.trf([r.stats.waterCount]),
            null
          ),
        ]),
        if (r.stats.waterCount > 0)
          DetailRow(
            title: 'Thời gian tưới'.tr,
            subtitle:
                'TB {0} phút/lần · tổng {1} phút'.trf([r.stats.waterAvg.round(), r.stats.waterMinutes]),
          ),
        DetailHeader('Số lần theo loại việc'.tr),
        if (r.entries.isEmpty) DetailNote('Chưa có ca đã làm trong kỳ.'.tr),
        for (final e in r.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  child: Text(WorkType.labelOf(e.key),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: e.value / max,
                      minHeight: 12,
                      backgroundColor: scheme.surfaceContainerHigh,
                    ),
                  ),
                ),
                SizedBox(
                  width: 36,
                  child: Text('${e.value}', textAlign: TextAlign.end),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

