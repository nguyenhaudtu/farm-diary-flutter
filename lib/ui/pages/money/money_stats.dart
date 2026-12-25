import 'package:fl_chart/fl_chart.dart';
import '../../widgets/seg_label.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/shift.dart';
import '../../../domain/services/day.dart';
import '../../../domain/services/money_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../../state/layout/dash_layout.dart';
import '../../../state/money_period.dart';
import '../../details/detail_parts.dart';
import '../../forms/money_forms.dart';
import 'cost_breakdown_sheet.dart';
import '../stats/stat_lists.dart';
import '../../widgets/dash_grid.dart';
import '../../widgets/share_pie.dart';
import '../today/today_tiny_tiles.dart' show TinyCard;
import '../../../core/i18n/i18n.dart';

const moneyStatsLayout = DashPageSpec('stats', [
  TileConf('total', 2, 2),
  TileConf('chart', 2, 3),
  TileConf('material', 1, 1),
  TileConf('labor', 1, 1),
  TileConf('other', 1, 1),
  TileConf('perTree', 1, 1),
  TileConf('compare', 1, 1),
  TileConf('avg', 1, 1),
  TileConf('laborDetail', 2, 2),
  TileConf('otherDetail', 2, 2),
]);

/// Màu 4 nhóm chi phí.
class _CostColors {
  _CostColors(ColorScheme s)
      : drug = s.primary,
        supply = s.secondary,
        labor = s.tertiary,
        other = s.outline;

  final Color drug;
  final Color supply;
  final Color labor;
  final Color other;
}

/// Thống kê › Tổng chi theo kỳ chung (Tổng kết mùa đã gộp vào Tổng kết).
class MoneyStatsView extends ConsumerWidget {
  const MoneyStatsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      primary: false,
      padding: EdgeInsets.only(bottom: 8 + MediaQuery.paddingOf(context).bottom),
      children: [
        const _CostBasisToggle(),
        const _CostSection(),
      ],
    );
  }
}

/// Phân thuốc & vật tư tính theo Đã mua (phiếu nhập) hay Đã dùng (theo ca).
class _CostBasisToggle extends ConsumerWidget {
  const _CostBasisToggle();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final purchase = ref.watch(costByPurchaseProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Tính tiền phân thuốc theo'.tr,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 8),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: [
              ButtonSegment(value: true, label: segLabel('Đã mua'.tr)),
              ButtonSegment(value: false, label: segLabel('Đã dùng'.tr)),
            ],
            selected: {purchase},
            onSelectionChanged: (s) =>
                ref.read(costByPurchaseProvider.notifier).set(s.first),
          ),
        ],
      ),
    );
  }
}

// ================================================================ Tiền chi

class _CostSection extends ConsumerWidget {
  const _CostSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facts = ref.watch(statsCostFactsProvider);
    final expenses = ref.watch(expensesProvider);
    final shifts = ref.watch(shiftsProvider);
    final span = ref.watch(moneySpanProvider);
    final trees = ref.watch(totalTreesProvider).value ?? 0;
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final colors = _CostColors(scheme);
    final pies = ref.watch(pieTilesProvider);

    final cost = CostStats.of(facts: facts, expenses: expenses, span: span);
    final before =
        CostStats.of(facts: facts, expenses: expenses, span: span.lastYear());
    final months =
        CostStats.last12(facts: facts, expenses: expenses, now: DateTime.now());
    final change = cost.changeVs(before);
    final inSpan = [
      for (final s in shifts)
        if (s.status != ShiftStatus.planned && span.contains(s.date)) s,
    ];
    final avgShift = inSpan.isEmpty
        ? 0
        : inSpan.fold<int>(0, (s, e) => s + e.totalCost) ~/ inSpan.length;

    final total = cost.total;
    String pct(int v) => '${total == 0 ? 0 : (v * 100 / total).round()}%';
    final supplyDrug = cost.drug + cost.supply;
    void all() => showCostBreakdown(context, CostBreakdownKind.all);
    final parts = [
      ('Phân thuốc'.tr, cost.drug, colors.drug),
      ('Vật tư'.tr, cost.supply, colors.supply),
      ('Công'.tr, cost.labor, colors.labor),
      ('Chi phí khác'.tr, cost.other, colors.other),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DashGrid(
          page: moneyStatsLayout,
          scrollable: false,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          tiles: [
            DashTileDef(
              id: 'total',
              label: 'Chi phí gộp'.tr,
              icon: Icons.pie_chart_outline_rounded,
              builder: (context, w, h) => w < 2
                  ? TinyCard(
                      icon: Icons.pie_chart_outline_rounded,
                      title: 'Chi phí gộp'.tr,
                      value: VnFormat.moneyCompact(total),
                      valueColor: context.appColors.moneyOut,
                      sub: span.label,
                      more: [
                        for (final (label, value, _) in parts)
                          '$label ${VnFormat.moneyCompact(value)}',
                      ],
                      h: h,
                      onTap: all,
                    )
                  : _Tap(onTap: all, child: DashCard(
                title: 'Chi phí gộp · {0}'.trf([span.label]),
                action: total <= 0 ? null : const PieToggle('cost.total'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        VnFormat.money(total),
                        style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.appColors.moneyOut),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (total > 0 && pies.contains('cost.total'))
                      Expanded(
                        child: SharePie([
                          for (final (label, value, color) in parts)
                            PieSlice(
                                label, value, VnFormat.moneyCompact(value),
                                color: color),
                        ]),
                      )
                    else ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        height: 12,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (_, value, color) in parts)
                              if (value > 0)
                                Expanded(
                                  flex: value ~/ 1000 + 1,
                                  child: ColoredBox(color: color),
                                ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: DashFitList(
                        itemExtent: 22,
                        gap: 4,
                        children: [
                          for (final (label, value, color) in parts)
                            Row(
                              children: [
                                CircleAvatar(radius: 5, backgroundColor: color),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                Text(
                                    '${VnFormat.moneyCompact(value)} · ${pct(value)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                        ],
                      ),
                    ),
                    ],
                  ],
                ),
              )),
            ),
            DashTileDef(
              id: 'chart',
              label: 'Biểu đồ 12 tháng'.tr,
              icon: Icons.bar_chart_rounded,
              builder: (context, w, h) => w < 2
                  ? TinyCard(
                      icon: Icons.bar_chart_rounded,
                      title: '12 tháng'.tr,
                      value: VnFormat.moneyCompact(total),
                      sub: span.label,
                      more: ['Mở rộng ô để xem biểu đồ'.tr],
                      h: h,
                      onTap: all,
                    )
                  : _CostChartTile(months: months, colors: colors),
            ),
            DashTileDef(
              id: 'material',
              label: 'Phân thuốc & vật tư'.tr,
              icon: Icons.circle,
              builder: (context, w, h) => DashStat(
                title: 'Phân thuốc & vật tư'.tr,
                value: VnFormat.moneyCompact(supplyDrug),
                caption: '{0} tổng chi'.trf([pct(supplyDrug)]),
                color: colors.drug,
                onTap: () => showCostBreakdown(context, CostBreakdownKind.material),
              ),
            ),
            DashTileDef(
              id: 'labor',
              label: 'Công'.tr,
              icon: Icons.circle,
              builder: (context, w, h) => DashStat(
                title: 'Công làm'.tr,
                value: VnFormat.moneyCompact(cost.labor),
                caption: '{0} công'.trf([VnFormat.number(cost.laborUnits)]),
                color: colors.labor,
                onTap: () => showCostBreakdown(context, CostBreakdownKind.labor),
              ),
            ),
            DashTileDef(
              id: 'other',
              label: 'Chi phí khác'.tr,
              icon: Icons.circle,
              builder: (context, w, h) => DashStat(
                title: 'Chi phí khác'.tr,
                value: VnFormat.moneyCompact(cost.other),
                caption: '{0} tổng chi'.trf([pct(cost.other)]),
                color: colors.other,
                onTap: () => showCostBreakdown(context, CostBreakdownKind.other),
              ),
            ),
            DashTileDef(
              id: 'perTree',
              label: 'Bình quân / cây'.tr,
              icon: Icons.park_outlined,
              builder: (context, w, h) => DashStat(
                title: 'Bình quân / cây'.tr,
                value: trees <= 0
                    ? '—'
                    : VnFormat.moneyCompact(cost.perTree(trees)),
                caption: trees <= 0
                    ? 'Chưa nhập số cây'.tr
                    : '{0} cây kinh doanh'.trf([VnFormat.number(trees)]),
                onTap: all,
              ),
            ),
            DashTileDef(
              id: 'compare',
              label: 'So cùng kỳ'.tr,
              icon: Icons.compare_arrows_rounded,
              builder: (context, w, h) => DashStat(
                title: 'So cùng kỳ năm trước'.tr,
                value: change == null
                    ? '—'
                    : '${change >= 0 ? '+' : '−'}${change.abs().toStringAsFixed(0)}%',
                caption: change == null
                    ? 'Kỳ trước chưa có số liệu'.tr
                    : 'Năm trước {0}'.trf([VnFormat.moneyCompact(before.total)]),
                color: change == null
                    ? null
                    : (change > 0
                        ? context.appColors.moneyOut
                        : context.appColors.moneyIn),
                onTap: all,
              ),
            ),
            DashTileDef(
              id: 'avg',
              label: 'Bình quân mỗi ca'.tr,
              icon: Icons.functions_rounded,
              builder: (context, w, h) => DashStat(
                title: 'Bình quân / ca'.tr,
                value: VnFormat.moneyCompact(avgShift),
                caption: '{0} ca đã làm'.trf([inSpan.length]),
                onTap: () =>
                    showShiftListSheet(context, 'Ca đã làm'.tr, inSpan),
              ),
            ),
            DashTileDef(
              id: 'laborDetail',
              label: 'Công làm theo việc'.tr,
              icon: Icons.groups_outlined,
              builder: (context, w, h) {
                final tasks = cost.laborByTask.entries.toList()
                  ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
                if (w < 2) {
                  return TinyCard(
                    icon: Icons.groups_outlined,
                    title: 'Công làm'.tr,
                    value: '{0} công'.trf([VnFormat.number(cost.laborUnits)]),
                    sub: VnFormat.moneyCompact(cost.labor),
                    more: [
                      for (final t in tasks.take(3))
                        '${t.key}: ${VnFormat.moneyCompact(t.value.$1)}',
                    ],
                    h: h,
                    onTap: () => showCostBreakdown(context, CostBreakdownKind.labor),
                  );
                }
                return _Tap(
                  onTap: () => showCostBreakdown(context, CostBreakdownKind.labor),
                  child: DashCard(
                  title: 'Công làm theo việc'.tr,
                  trailing:
                      '{0} công · {1}'.trf([VnFormat.number(cost.laborUnits), VnFormat.moneyCompact(cost.labor)]),
                  action: tasks.isEmpty ? null : const PieToggle('cost.labor'),
                  child: tasks.isEmpty
                      ? Text('Chưa có công làm trong kỳ.'.tr)
                      : pies.contains('cost.labor')
                      ? SharePie([
                          for (final t in tasks)
                            PieSlice(t.key, t.value.$1,
                                VnFormat.moneyCompact(t.value.$1)),
                        ], formatRest: (v) => VnFormat.moneyCompact(v.toInt()))
                      : DashFitList(
                          itemExtent: 22,
                          gap: 4,
                          children: [
                            for (final t in tasks)
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(t.key,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                  ),
                                  Text(
                                      '{0} công · {1}'.trf([VnFormat.number(t.value.$2), VnFormat.moneyCompact(t.value.$1)]),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
                          ],
                        ),
                ));
              },
            ),
            DashTileDef(
              id: 'otherDetail',
              label: 'Chi phí khác theo loại'.tr,
              icon: Icons.receipt_long_outlined,
              builder: (context, w, h) {
                final cats = cost.otherByCategory.entries.toList()
                  ..sort((a, b) => b.value.compareTo(a.value));
                if (w < 2) {
                  return TinyCard(
                    icon: Icons.receipt_long_outlined,
                    title: 'Chi phí khác'.tr,
                    value: VnFormat.moneyCompact(cost.other),
                    sub: span.label,
                    more: [
                      for (final c in cats.take(3))
                        '${c.key}: ${VnFormat.moneyCompact(c.value)}',
                    ],
                    h: h,
                    onTap: () => showCostBreakdown(context, CostBreakdownKind.other),
                  );
                }
                return _Tap(
                  onTap: () => showCostBreakdown(context, CostBreakdownKind.other),
                  child: DashCard(
                  title: 'Chi phí khác theo loại'.tr,
                  trailing: VnFormat.moneyCompact(cost.other),
                  action: cats.isEmpty ? null : const PieToggle('cost.other'),
                  child: cats.isEmpty
                      ? Text('Chưa có chi phí khác trong kỳ.'.tr)
                      : pies.contains('cost.other')
                      ? SharePie([
                          for (final c in cats)
                            PieSlice(c.key, c.value,
                                VnFormat.moneyCompact(c.value)),
                        ], formatRest: (v) => VnFormat.moneyCompact(v.toInt()))
                      : DashFitList(
                          itemExtent: 22,
                          gap: 4,
                          children: [
                            for (final c in cats)
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(c.key,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis),
                                  ),
                                  Text(VnFormat.moneyCompact(c.value),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
                          ],
                        ),
                ));
              },
            ),
          ],
        ),
      ],
    );
  }
}

/// Biểu đồ chi phí 12 tháng: Cột (chồng 3 nhóm) hoặc Tròn.
class _CostChartTile extends StatefulWidget {
  const _CostChartTile({required this.months, required this.colors});

  final List<MonthCost> months;
  final _CostColors colors;

  @override
  State<_CostChartTile> createState() => _CostChartTileState();
}

class _CostChartTileState extends State<_CostChartTile> {
  bool _pie = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.colors;
    final months = widget.months;
    final drug = months.fold<int>(0, (s, m) => s + m.drug);
    final supply = months.fold<int>(0, (s, m) => s + m.supply);
    final labor = months.fold<int>(0, (s, m) => s + m.labor);
    final all3 = drug + supply + labor;
    final legend = [
      ('Phân thuốc'.tr, drug, c.drug),
      ('Vật tư'.tr, supply, c.supply),
      ('Công'.tr, labor, c.labor),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Chi phí 12 tháng gần nhất'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: [
                    ButtonSegment(value: false, label: segLabel('Cột'.tr)),
                    ButtonSegment(value: true, label: segLabel('Tròn'.tr)),
                  ],
                  selected: {_pie},
                  onSelectionChanged: (s) => setState(() => _pie = s.first),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: all3 == 0
                  ? Center(child: Text('Chưa có chi phí nào.'.tr))
                  : (_pie ? _pieChart(legend, all3) : _barChart(context)),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 2,
              children: [
                for (final (label, _, color) in legend)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(radius: 5, backgroundColor: color),
                      const SizedBox(width: 4),
                      Text(label, style: theme.textTheme.bodySmall),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _barChart(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.colors;
    final months = widget.months;
    final maxV = months
        .map((m) => (m.drug + m.supply + m.labor).toDouble())
        .fold<double>(0, (a, b) => a > b ? a : b);
    return BarChart(
      BarChartData(
        maxY: maxV == 0 ? 1 : maxV * 1.1,
        alignment: BarChartAlignment.spaceAround,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= months.length) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text('${months[i].month}',
                      style: theme.textTheme.labelSmall),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, gi, rod, ri) {
              final m = months[group.x];
              return BarTooltipItem(
                'T${m.month}/${m.year}\n${VnFormat.moneyCompact(m.drug + m.supply + m.labor)}',
                TextStyle(
                    color: theme.colorScheme.onInverseSurface, fontSize: 12),
              );
            },
          ),
        ),
        barGroups: [
          for (var i = 0; i < months.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: (months[i].drug + months[i].supply + months[i].labor)
                      .toDouble(),
                  width: 14,
                  borderRadius: BorderRadius.circular(3),
                  rodStackItems: [
                    BarChartRodStackItem(0, months[i].drug.toDouble(), c.drug),
                    BarChartRodStackItem(
                        months[i].drug.toDouble(),
                        (months[i].drug + months[i].supply).toDouble(),
                        c.supply),
                    BarChartRodStackItem(
                        (months[i].drug + months[i].supply).toDouble(),
                        (months[i].drug + months[i].supply + months[i].labor)
                            .toDouble(),
                        c.labor),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _pieChart(List<(String, int, Color)> legend, int all) {
    return PieChart(
      PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: 28,
        sections: [
          for (final (_, value, color) in legend)
            if (value > 0)
              PieChartSectionData(
                value: value.toDouble(),
                color: color,
                radius: 56,
                title: '${(value * 100 / all).round()}%',
                titleStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white),
              ),
        ],
      ),
    );
  }
}

// ============================================================ Tổng kết mùa

/// Tổng kết mùa của một vụ: sản lượng, doanh thu, lợi nhuận, hạng, các đợt.
/// Hiện trong Thống kê › Tổng kết khi kỳ là Vụ ([compact]: nằm trong thẻ).
class SeasonHarvestSection extends ConsumerWidget {
  const SeasonHarvestSection({super.key, required this.seasonId, this.compact = false});

  /// Null: chưa có vụ (các đợt chưa gắn vụ).
  final String? seasonId;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final season = ref
        .watch(moneySeasonsProvider)
        .where((s) => s.id == seasonId)
        .firstOrNull;
    final pad = compact ? 0.0 : 16.0;
    final batches = [
      for (final b in ref.watch(harvestProvider))
        if (b.seasonId == season?.id) b,
    ]..sort((a, b) => a.batchNo.compareTo(b.batchNo));

    final now = DateTime.now();
    final span = season == null
        ? DateSpan(DateTime(2000), Day.add(now, 3650), 'Tất cả'.tr)
        : DateSpan(season.start, season.end ?? Day.add(now, 3650), season.name);
    final cost = CostStats.of(
      facts: ref.watch(statsCostFactsProvider),
      expenses: ref.watch(expensesProvider),
      span: span,
    );
    final sum = SeasonSummary.of(batches, cost);
    final theme = Theme.of(context);
    final colors = context.appColors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 4, pad, 8),
          child: Column(
            children: [
              DetailStats([
                ('Sản lượng'.tr, '${VnFormat.number(sum.totalKg)} kg', null),
                ('Doanh thu', VnFormat.moneyCompact(sum.revenue), colors.moneyIn),
              ]),
              const SizedBox(height: 8),
              DetailStats([
                ('Tổng chi phí'.tr, VnFormat.moneyCompact(cost.total), colors.moneyOut),
                (
                  'Lợi nhuận ròng'.tr,
                  VnFormat.moneyCompact(sum.profit),
                  sum.profit >= 0 ? colors.moneyIn : colors.moneyOut,
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                'Chi phí = phân thuốc {0} · vật tư {1} · công {2} · khác {3}'.trf([VnFormat.moneyCompact(cost.drug), VnFormat.moneyCompact(cost.supply), VnFormat.moneyCompact(cost.labor), VnFormat.moneyCompact(cost.other)]),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Row(children: [
            Expanded(
              child: DetailHeader('Theo hạng'.tr,
                  trailing: '{0} đợt'.trf([batches.length])),
            ),
            if (sum.totalKg > 0) const PieToggle('harvest.grade'),
          ]),
        ),
        if (sum.totalKg > 0 &&
            ref.watch(pieTilesProvider).contains('harvest.grade'))
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad, vertical: 8),
            child: SharePie([
              for (final g in HarvestGrade.values)
                PieSlice(g.label, sum.kgByGrade[g] ?? 0,
                    '${VnFormat.number(sum.kgByGrade[g] ?? 0)} kg'),
            ]),
          )
        else
          for (final g in HarvestGrade.values)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: DetailRow(
              title: g.label,
              subtitle: '${VnFormat.number(sum.kgByGrade[g] ?? 0)} kg',
              trailing: VnFormat.moneyCompact(sum.revenueByGrade[g] ?? 0),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 8, pad, 0),
          child: Row(
            children: [
              Expanded(
                child: Text('Các đợt thu hoạch'.tr,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              FilledButton.tonalIcon(
                onPressed: () =>
                    showHarvestForm(context, ref, seasonId: season?.id),
                icon: const Icon(Icons.add_rounded),
                label: Text('Ghi đợt'.tr),
              ),
            ],
          ),
        ),
        if (batches.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text('Chưa ghi đợt thu hoạch nào.'.tr)),
          )
        else
          for (final b in batches)
            ListTile(
              contentPadding: EdgeInsets.symmetric(horizontal: pad + 4),
              title: Text('Đợt {0} · {1}'.trf([b.batchNo, VnFormat.date(b.date)]),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                [
                  for (final g in b.grades)
                    '${g.grade.code} ${VnFormat.number(g.kg)} kg',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(VnFormat.moneyCompact(b.revenue),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () =>
                  showHarvestForm(context, ref, seasonId: season?.id, batch: b),
            ),
      ],
    );
  }
}

/// Cả thẻ bấm được (mở danh sách chi tiết).
class _Tap extends StatelessWidget {
  const _Tap({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: child,
        ),
      );
}
