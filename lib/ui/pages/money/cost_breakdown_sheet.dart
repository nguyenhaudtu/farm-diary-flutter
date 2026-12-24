import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/i18n/i18n.dart';
import '../../../domain/models/money_entry.dart';
import '../../../domain/models/shift.dart';
import '../../../domain/models/stock_item.dart';
import '../../../domain/services/money_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/money_period.dart';
import '../../../state/navigation/detail_state.dart';
import '../../details/master_detail.dart';
import '../../forms/money_forms.dart';
import '../../widgets/seg_label.dart';
import '../../widgets/app_popups.dart';
import '../../widgets/glass.dart';

/// Loại ô bấm ở Thống kê › Tổng chi / Tổng kết. [all]: cả 4 nhóm chi.
enum CostBreakdownKind { material, labor, other, all }

/// Bảng trượt lên: danh sách chi tiết của một nhóm chi phí, gom theo cụm.
Future<void> showCostBreakdown(BuildContext context, CostBreakdownKind kind) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
      child: CostBreakdownView(kind: kind),
    ),
  );
}

class CostBreakdownView extends ConsumerStatefulWidget {
  const CostBreakdownView({super.key, required this.kind});

  final CostBreakdownKind kind;

  @override
  ConsumerState<CostBreakdownView> createState() => _CostBreakdownViewState();
}

class _CostBreakdownViewState extends ConsumerState<CostBreakdownView> {
  late CostGroupBy _by = switch (widget.kind) {
    CostBreakdownKind.labor => CostGroupBy.task,
    _ => CostGroupBy.item,
  };

  /// Cụm đang mở (mặc định mở cụm lớn nhất).
  final Set<String> _open = {};
  bool _seeded = false;

  @override
  Widget build(BuildContext context) {
    final span = ref.watch(moneySpanProvider);
    final theme = Theme.of(context);
    final kind = widget.kind;
    final title = switch (kind) {
      CostBreakdownKind.material => 'Phân thuốc & vật tư'.tr,
      CostBreakdownKind.labor => 'Công làm'.tr,
      CostBreakdownKind.other => 'Chi phí khác'.tr,
      CostBreakdownKind.all => 'Tổng chi'.tr,
    };
    final purchase = ref.watch(costByPurchaseProvider);
    // Đã mua + theo mặt hàng: thẻ thu gọn, mở ra thấy Đã nhập / Còn lại.
    final stockView = kind == CostBreakdownKind.material &&
        purchase &&
        _by == CostGroupBy.item;

    final List<_Cluster> clusters;
    final int total;
    if (kind == CostBreakdownKind.all) {
      final shifts = {for (final s in ref.watch(shiftsProvider)) s.id: s};
      final facts = [
        for (final f in ref.watch(statsCostFactsProvider))
          if (span.contains(f.date)) f,
      ];
      final expenses = [
        for (final e in ref.watch(expensesProvider))
          if (span.contains(e.date)) e,
      ];
      _Cluster bucket(String name, CostBucket b) {
        final rows = [
          for (final f in facts)
            if (f.bucket == b)
              _Row(
                date: f.date,
                title: f.shiftId.isNotEmpty
                    ? '${f.name} · ${shifts[f.shiftId]?.name ?? ''}'
                    : f.name,
                amount: f.amount,
                shiftId: f.shiftId,
                itemId: f.itemId,
              ),
        ]..sort((a, b) => b.date!.compareTo(a.date!));
        return _Cluster(
          key: name,
          amount: rows.fold(0, (s, r) => s + r.amount),
          caption: '{0} khoản'.trf([rows.length]),
          rows: rows,
        );
      }

      final otherRows = [
        for (final e in expenses)
          _Row(
            date: e.date,
            title: e.name.isNotEmpty ? e.name : e.category,
            amount: e.amount,
            expense: e,
          ),
      ]..sort((a, b) => b.date!.compareTo(a.date!));
      clusters = [
        bucket('Phân thuốc'.tr, CostBucket.drug),
        bucket('Vật tư'.tr, CostBucket.supply),
        bucket('Công'.tr, CostBucket.labor),
        _Cluster(
          key: 'Chi phí khác'.tr,
          amount: otherRows.fold(0, (s, r) => s + r.amount),
          caption: '{0} khoản'.trf([otherRows.length]),
          rows: otherRows,
        ),
      ]..removeWhere((c) => c.rows.isEmpty);
      total = clusters.fold(0, (s, c) => s + c.amount);
    } else if (kind == CostBreakdownKind.other) {
      final sum = ExpenseSummary.of(ref.watch(expensesProvider), span);
      total = sum.total;
      clusters = [
        for (final g in sum.byCategory)
          _Cluster(
            key: g.key,
            amount: g.amount,
            caption: '{0} khoản'.trf([g.items.length]),
            rows: [
              for (final e in g.items)
                _Row(
                  date: e.date,
                  title: e.name.isNotEmpty
                      ? e.name
                      : (e.note.isNotEmpty ? e.note : e.category),
                  amount: e.amount,
                  expense: e,
                ),
            ]..sort((a, b) => b.date!.compareTo(a.date!)),
          ),
      ];
    } else {
      final shifts = {for (final s in ref.watch(shiftsProvider)) s.id: s};
      final items = {for (final it in ref.watch(stockItemsProvider)) it.id: it};
      final list = CostBreakdown.of(
        ref.watch(statsCostFactsProvider),
        span,
        buckets: kind == CostBreakdownKind.labor
            ? {CostBucket.labor}
            : {CostBucket.drug, CostBucket.supply},
        by: _by,
        items: [
          for (final it in items.values)
            CostSeed(
              id: it.id,
              name: it.name,
              group: it.group,
              unit: it.unit,
              bucket: it.kind == StockKind.pesticide
                  ? CostBucket.drug
                  : CostBucket.supply,
            ),
        ],
      );
      total = list.fold(0, (s, c) => s + c.amount);
      clusters = [
        for (final c in list)
          stockView
              ? _stockCluster(c, items)
              : _fromCluster(c, shifts, kind == CostBreakdownKind.material && purchase),
      ];
    }

    // Xem Đã nhập / Còn lại: mặc định thu gọn hết.
    if (!_seeded && clusters.isNotEmpty && !stockView) {
      _seeded = true;
      _open.add(clusters.first.key);
    }

    final modes = switch (kind) {
      CostBreakdownKind.material => [CostGroupBy.item, CostGroupBy.itemGroup],
      CostBreakdownKind.labor => [CostGroupBy.task, CostGroupBy.worker],
      CostBreakdownKind.other || CostBreakdownKind.all => const <CostGroupBy>[],
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              Text(VnFormat.money(total),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            [
              span.label,
              if (kind == CostBreakdownKind.material)
                purchase ? 'Đã mua'.tr : 'Đã dùng'.tr,
              '{0} cụm'.trf([clusters.length]),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        if (modes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SegmentedButton<CostGroupBy>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final m in modes)
                  ButtonSegment(value: m, label: segLabel('Theo {0}'.trf([m.label.toLowerCase()]))),
              ],
              selected: {_by},
              onSelectionChanged: (s) => setState(() {
                _by = s.first;
                _open.clear();
                _seeded = false;
              }),
            ),
          ),
        Flexible(
          child: clusters.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(child: Text('Không có khoản chi nào trong kỳ.'.tr)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: clusters.length,
                  separatorBuilder: (c, i) => const SizedBox(height: 8),
                  itemBuilder: (c, i) => _ClusterCard(
                    cluster: clusters[i],
                    total: total,
                    open: _open.contains(clusters[i].key),
                    onToggle: () => setState(() {
                      final k = clusters[i].key;
                      if (!_open.remove(k)) _open.add(k);
                    }),
                    onRow: (r) => _openRow(context, r),
                  ),
                ),
        ),
      ],
    );
  }

  /// Mặt hàng (Đã mua): tiền đã nhập trong kỳ; mở ra có 2 dòng Đã nhập /
  /// Còn lại (tồn hiện tại × giá bình quân). Bấm dòng mở lịch sử nhập xuất.
  _Cluster _stockCluster(CostCluster c, Map<String, StockItem> items) {
    final id = c.itemIds.isEmpty ? '' : c.itemIds.first;
    final it = items[id];
    String q(double v) =>
        c.unit.isEmpty ? VnFormat.number(v) : '${VnFormat.number(v)} ${c.unit}';
    final left = it?.quantity ?? 0;
    final leftValue = it == null ? 0 : (it.quantity * it.avgPrice).round();
    return _Cluster(
      key: c.key,
      amount: c.amount,
      caption: c.facts.isEmpty
          ? 'Chưa nhập trong kỳ · còn {0}'.trf([q(left)])
          : 'Đã nhập {0} · {1} lần'.trf([q(c.qty), c.facts.length]),
      rows: [
        _Row(
          title: 'Đã nhập'.tr,
          qty: q(c.qty),
          amount: c.amount,
          itemId: id,
        ),
        _Row(
          title: 'Còn lại'.tr,
          qty: q(left),
          amount: leftValue,
          itemId: id,
        ),
      ],
    );
  }

  _Cluster _fromCluster(CostCluster c, Map<String, Shift> shifts, bool purchase) {
    String shiftName(String id) => shifts[id]?.name ?? '';
    // Đã mua: đếm lần nhập; Đã dùng / công: đếm ca.
    final times = purchase
        ? '{0} lần nhập'.trf([c.facts.length])
        : '{0} ca'.trf([c.shiftIds.length]);
    final caption = c.facts.isEmpty && _by == CostGroupBy.item
        ? (purchase ? 'Chưa mua trong kỳ'.tr : 'Chưa dùng trong kỳ'.tr)
        : switch (_by) {
      CostGroupBy.item => [
          if (c.unit.isNotEmpty) '${VnFormat.number(c.qty)} ${c.unit}',
          times,
        ].join(' · '),
      CostGroupBy.itemGroup => [
          '{0} mặt hàng'.trf([c.itemIds.length]),
          times,
        ].join(' · '),
      CostGroupBy.task || CostGroupBy.worker => [
          '{0} công'.trf([VnFormat.number(c.units)]),
          '{0} ca'.trf([c.shiftIds.length]),
        ].join(' · '),
    };
    return _Cluster(
      key: c.key,
      amount: c.amount,
      caption: caption,
      rows: [
        for (final f in c.facts)
          _Row(
            date: f.date,
            title: switch (_by) {
              // Theo mặt hàng: dòng là ca dùng mặt hàng đó.
              CostGroupBy.item =>
                purchase ? 'Nhập kho'.tr : shiftName(f.shiftId),
              // Theo nhóm: dòng là mặt hàng.
              CostGroupBy.itemGroup => f.name,
              // Theo việc: dòng là người làm; theo người: dòng là việc.
              CostGroupBy.task => f.name,
              CostGroupBy.worker => f.task.isEmpty ? shiftName(f.shiftId) : f.task,
            },
            qty: switch (_by) {
              CostGroupBy.item || CostGroupBy.itemGroup =>
                f.unit.isEmpty ? VnFormat.number(f.qty) : '${VnFormat.number(f.qty)} ${f.unit}',
              _ => '{0} công'.trf([VnFormat.number(f.units)]),
            },
            amount: f.amount,
            shiftId: f.shiftId,
            itemId: f.itemId,
          ),
      ],
    );
  }

  void _openRow(BuildContext context, _Row r) {
    final e = r.expense;
    if (e != null) {
      showExpenseForm(context, ref, entry: e);
    } else if (r.shiftId.isNotEmpty) {
      openDetail(context, ref, DetailRef.shift(r.shiftId));
    } else if (r.itemId.isNotEmpty) {
      openDetail(context, ref, DetailRef.stockItem(r.itemId));
    }
  }
}

class _Cluster {
  const _Cluster({
    required this.key,
    required this.amount,
    required this.caption,
    required this.rows,
  });

  final String key;
  final int amount;
  final String caption;
  final List<_Row> rows;
}

class _Row {
  const _Row({
    this.date,
    required this.title,
    required this.amount,
    this.qty = '',
    this.shiftId = '',
    this.itemId = '',
    this.expense,
  });

  /// Null: dòng tổng (Đã nhập / Còn lại), không có ngày.
  final DateTime? date;
  final String title;
  final String qty;
  final String itemId;
  final int amount;
  final String shiftId;
  final ExpenseEntry? expense;
}

class _ClusterCard extends StatelessWidget {
  const _ClusterCard({
    required this.cluster,
    required this.total,
    required this.open,
    required this.onToggle,
    required this.onRow,
  });

  final _Cluster cluster;
  final int total;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<_Row> onRow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = cluster;
    final pct = total == 0 ? 0 : (c.amount * 100 / total).round();
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return ClippedCard(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.key,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        Text(c.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(VnFormat.moneyCompact(c.amount),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('$pct%', style: muted),
                    ],
                  ),
                  Icon(open
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded),
                ],
              ),
            ),
          ),
          ClipRRect(
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : c.amount / total,
              minHeight: 3,
              backgroundColor: scheme.surfaceContainerHigh,
            ),
          ),
          if (open && c.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Text('Không có khoản nào trong kỳ'.tr, style: muted),
            ),
          if (open)
            for (final r in c.rows)
              InkWell(
                onTap: r.expense != null ||
                        r.shiftId.isNotEmpty ||
                        r.itemId.isNotEmpty
                    ? () => onRow(r)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Row(
                    children: [
                      if (r.date != null)
                        SizedBox(
                          width: 48,
                          child: Text(VnFormat.dayMonth(r.date!), style: muted),
                        ),
                      Expanded(
                        child: Text(
                          [
                            r.title.isEmpty ? '—' : r.title,
                            if (r.qty.isNotEmpty) r.qty,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(VnFormat.moneyCompact(r.amount),
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
