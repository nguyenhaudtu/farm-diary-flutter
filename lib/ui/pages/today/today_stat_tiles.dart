import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/services/money_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/money_period.dart';
import '../../../state/navigation/detail_state.dart';
import '../../../state/today_stats.dart';
import '../../details/master_detail.dart';
import '../../details/today_stats_detail.dart';
import '../../widgets/dash_grid.dart';
import '../../../core/i18n/i18n.dart';

/// Ô Hôm nay: biểu đồ chi phí theo kỳ (Tuần / Tháng / Vụ); bấm mở khung thống kê.
class CostStatTile extends ConsumerWidget {
  const CostStatTile({super.key, required this.h});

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
    final scheme = Theme.of(context).colorScheme;
    final parts = costParts(cost, scheme);
    String pct(int v) =>
        '${cost.total == 0 ? 0 : (v * 100 / cost.total).round()}%';

    Widget legend() => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, value, color) in parts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    CircleAvatar(radius: 5, backgroundColor: color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(label,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    SizedBox(
                      width: 84,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                            '${VnFormat.moneyCompact(value)} · ${pct(value)}',
                            maxLines: 1,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
    return DashCard(
      title: 'Chi phí'.tr,
      trailing: 'Chi tiết'.tr,
      onTrailingTap: () =>
          openDetail(context, ref, const DetailRef.costStats()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatsPeriodChips(provider: costStatsPeriodProvider),
          const SizedBox(height: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () =>
                  openDetail(context, ref, const DetailRef.costStats()),
              child: h < 2
                  ? Center(
                      child: Text(VnFormat.money(cost.total),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 20)))
                  : LayoutBuilder(builder: (context, c) {
                      // Ô cao (vd 2×4): biểu đồ ở giữa, chú thích nằm dưới.
                      final tall = h >= 4 || c.maxHeight > c.maxWidth * 0.9;
                      if (tall) {
                        final pieSize =
                            (c.maxHeight * 0.55 < c.maxWidth * 0.8
                                    ? c.maxHeight * 0.55
                                    : c.maxWidth * 0.8)
                                .clamp(60.0, 300.0);
                        return Column(
                          children: [
                            Expanded(
                              child: Center(
                                child: SizedBox(
                                  width: pieSize,
                                  height: pieSize,
                                  child: CostPie(
                                      parts: parts, total: cost.total),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            legend(),
                          ],
                        );
                      }
                      final pieSize = (c.maxHeight < c.maxWidth * 0.4
                              ? c.maxHeight
                              : c.maxWidth * 0.4)
                          .clamp(40.0, 300.0);
                      return Row(
                        children: [
                          SizedBox(
                            width: pieSize,
                            height: pieSize,
                            child: CostPie(parts: parts, total: cost.total),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: SizedBox(
                                  width: (c.maxWidth - pieSize - 12)
                                      .clamp(160.0, 600.0),
                                  child: legend()),
                            ),
                          ),
                        ],
                      );                    }),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ô Hôm nay: số ca làm theo loại việc; bấm mở khung thống kê ca làm.
class WorkStatTile extends ConsumerWidget {
  const WorkStatTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(workStatsPeriodProvider);
    final span = ref.watch(statsSpanProvider(idx));
    final r = workInSpan(ref.watch(shiftsProvider), span);
    final scheme = Theme.of(context).colorScheme;
    final max = r.entries.isEmpty ? 1 : r.entries.first.value;

    return DashCard(
      title: 'Ca làm'.tr,
      trailing: '{0} ca · Chi tiết'.trf([r.done.length]),
      onTrailingTap: () =>
          openDetail(context, ref, const DetailRef.workStats()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StatsPeriodChips(provider: workStatsPeriodProvider),
          const SizedBox(height: 8),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () =>
                  openDetail(context, ref, const DetailRef.workStats()),
              child: r.entries.isEmpty
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Chưa có ca đã làm trong kỳ.'.tr))
                  : DashFitList(
                      itemExtent: 24,
                      gap: 4,
                      children: [
                        for (final e in r.entries)
                          Row(
                            children: [
                              SizedBox(
                                width: 100,
                                child: Text(WorkType.labelOf(e.key),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                              ),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: e.value / max,
                                    minHeight: 10,
                                    backgroundColor:
                                        scheme.surfaceContainerHigh,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 32,
                                child: Text('${e.value}',
                                    textAlign: TextAlign.end),
                              ),
                            ],
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}






