import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../domain/models/money_entry.dart';
import '../../../domain/services/money_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/money_period.dart';
import '../../../state/navigation/detail_state.dart';
import '../../../state/settings/view_memory.dart';
import '../../details/detail_parts.dart';
import '../../details/master_detail.dart';
import '../../forms/money_forms.dart';
import '../../widgets/animated_indexed_stack.dart';
import '../../widgets/common.dart';
import '../../widgets/fab_side.dart';
import '../../widgets/float_button.dart';
import '../../widgets/function_strip.dart' show StripAction;
import '../../widgets/pill_segmented.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/glass.dart';

export 'money_stats.dart' show moneyStatsLayout;

/// Tiền (tab con đầu của Thống kê): Công / Chi phí. Thống kê dựng thanh tab
/// con và thanh kỳ; phần này chỉ là nội dung.
class MoneyView extends StatelessWidget {
  const MoneyView({super.key, required this.index});

  /// 0 = Công, 1 = Chi phí.
  final int index;

  @override
  Widget build(BuildContext context) => AnimatedIndexedStack(
        index: index,
        children: const [_LaborView(), _ExpenseView()],
      );
}

/// Công / Chi phí trong Tiền (ghi nhớ lựa chọn).
class MoneyTabNotifier extends Notifier<int> {
  @override
  int build() => ref.read(viewMemoryProvider).index(ViewMemory.moneyTab, 2);

  void set(int i) {
    if (i == state) return;
    state = i;
    ref.read(viewMemoryProvider).setIndex(ViewMemory.moneyTab, i);
  }
}

final moneyTabProvider =
    NotifierProvider<MoneyTabNotifier, int>(MoneyTabNotifier.new);

/// Công / Chi phí: cụm nổi ở màn lớn đặt ngang, thanh trên thanh kỳ ở màn khác.
class MoneySubBar extends ConsumerWidget {
  const MoneySubBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = ['Công'.tr, 'Chi phí'.tr];
    final index = ref.watch(moneyTabProvider);
    final onChanged = ref.read(moneyTabProvider.notifier).set;
    if (context.floatTools) {
      return FloatSegments(labels: labels, index: index, onChanged: onChanged);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: PillSegmented(
        labels: labels,
        icons: const [Icons.groups_outlined, Icons.receipt_long_outlined],
        index: index,
        onChanged: onChanged,
      ),
    );
  }
}

/// Nút cột icon (màn lớn đặt dọc) cho Công / Chi phí.
List<StripAction> moneyStripActions(WidgetRef ref) {
  final i = ref.watch(moneyTabProvider);
  final n = ref.read(moneyTabProvider.notifier);
  return [
    StripAction(Icons.groups_outlined, 'Công'.tr, () => n.set(0), on: i == 0),
    StripAction(Icons.receipt_long_outlined, 'Chi phí'.tr, () => n.set(1),
        on: i == 1),
    const StripAction.divider(),
  ];
}

/// Thẻ số liệu nhỏ: nhãn + giá trị (Công / Trả / Còn …).
class _Money extends StatelessWidget {
  const _Money(this.label, this.value, {this.color});

  final String label;
  final int value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          Text(
            VnFormat.moneyCompact(value),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 16,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Hàng 3 ô tổng (không dùng Card để không lẫn với thẻ người làm).
class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.items);

  final List<(String, String, Color?)> items;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(bottom: 4), child: DetailStats(items));
}

// ---------------------------------------------------------------- Công

class _LaborView extends ConsumerStatefulWidget {
  const _LaborView();

  @override
  ConsumerState<_LaborView> createState() => _LaborViewState();
}

class _LaborViewState extends ConsumerState<_LaborView> {
  /// 0 = Theo tên, 1 = Theo việc.
  int _mode = 0;

  @override
  Widget build(BuildContext context) {
    final labor = ref.watch(laborProvider);
    final payments = ref.watch(paymentsProvider);
    final span = ref.watch(moneySpanProvider);
    final colors = context.appColors;

    final workers =
        LaborLedger.byWorker(labor: labor, payments: payments, span: span);
    final tasks = LaborLedger.byTask(labor: labor, span: span);
    final earned = workers.fold<int>(0, (s, w) => s + w.earned);
    final paid = workers.fold<int>(0, (s, w) => s + w.paid);
    final owed = workers.fold<int>(0, (s, w) => s + (w.owed > 0 ? w.owed : 0));

    // Màn rộng: nút Trả công nổi ở góc dưới (đặt ngang: trong hàng nút nổi của
    // Thống kê), không gắn vào hàng đầu.
    final wide = context.isWide;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final fab = wide && !context.floatTools;
    final list = ListView(
      primary: false,
      padding: EdgeInsets.fromLTRB(0, 0, 0, 8 + bottomPad + (fab ? 72 : 0)),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: PillSegmented(
                  blur: false,
                  labels: ['Theo tên'.tr, 'Theo việc'.tr],
                  index: _mode,
                  onChanged: (i) => setState(() => _mode = i),
                ),
              ),
              if (!wide) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => showPayForm(context, ref),
                  icon: const Icon(Icons.price_check_rounded),
                  label: Text('Trả công'.tr),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _SummaryRow([
            ('Công trong kỳ'.tr, VnFormat.moneyCompact(earned), null),
            ('Đã trả'.tr, VnFormat.moneyCompact(paid), null),
            ('Còn nợ'.tr, VnFormat.moneyCompact(owed),
                owed > 0 ? colors.moneyOut : colors.moneyIn),
          ]),
        ),
        if (_mode == 0)
          ..._byWorker(workers)
        else
          ..._byTask(tasks),
      ],
    );
    if (!fab) return list;
    return Stack(children: [
      Positioned.fill(child: list),
      Positioned(
        left: fabOnLeft(context, ref) ? 16 : null,
        right: fabOnLeft(context, ref) ? null : 16,
        bottom: 16 + bottomPad,
        child: FloatingActionButton.extended(
          heroTag: 'pay-wage',
          onPressed: () => showPayForm(context, ref),
          icon: const Icon(Icons.price_check_rounded),
          label: Text('Trả công'.tr),
        ),
      ),
    ]);
  }

  List<Widget> _byWorker(List<WorkerTotals> workers) {
    if (workers.isEmpty) {
      return [
        SizedBox(
          height: 240,
          child: EmptyHint('Chưa có công làm nào trong kỳ này.'.tr,
              icon: Icons.groups_outlined),
        ),
      ];
    }
    return [
      for (final w in workers)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: _WorkerCard(totals: w),
        ),
    ];
  }

  List<Widget> _byTask(List<TaskTotals> tasks) {
    if (tasks.isEmpty) {
      return [
        SizedBox(
          height: 240,
          child: EmptyHint('Chưa có công làm nào trong kỳ này.'.tr,
              icon: Icons.work_outline_rounded),
        ),
      ];
    }
    return [
      for (final t in tasks)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: ClippedCard(
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(t.task,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '{0} người · {1} công'.trf([t.workers.length, VnFormat.number(t.units)]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(VnFormat.moneyCompact(t.amount),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              children: [
                for (final l in t.labor)
                  DetailRow(
                    title: '${VnFormat.date(l.date)} · ${l.worker}',
                    subtitle: l.paid ? 'Đã trả'.tr : 'Chưa trả'.tr,
                    trailing: VnFormat.moneyCompact(l.amount),
                  ),
              ],
            ),
          ),
        ),
    ];
  }
}

class _WorkerCard extends ConsumerWidget {
  const _WorkerCard({required this.totals});

  final WorkerTotals totals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = DetailRef.worker(totals.worker);
    final colors = context.appColors;
    return Card(
      margin: EdgeInsets.zero,
      shape: selectedCardShape(context, isDetailSelected(context, ref, detail)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => openDetail(context, ref, detail),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '{0} · {1} công'.trf([totals.worker, totals.count]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _Money('Công'.tr, totals.earned),
                  _Money('Trả'.tr, totals.paid),
                  _Money('Còn'.tr, totals.owed,
                      color: totals.owed > 0 ? colors.moneyOut : colors.moneyIn),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Chi phí

class _ExpenseView extends ConsumerStatefulWidget {
  const _ExpenseView();

  @override
  ConsumerState<_ExpenseView> createState() => _ExpenseViewState();
}

class _ExpenseViewState extends ConsumerState<_ExpenseView> {
  /// 0 = Theo loại, 1 = Theo ngày.
  int _mode = 0;

  @override
  Widget build(BuildContext context) {
    final span = ref.watch(moneySpanProvider);
    final sum = ExpenseSummary.of(ref.watch(expensesProvider), span);
    final groups = _mode == 0 ? sum.byCategory : sum.byDay;
    final colors = context.appColors;

    return ListView(
      primary: false,
      padding: EdgeInsets.fromLTRB(0, 0, 0, 8 + MediaQuery.paddingOf(context).bottom),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: PillSegmented(
                  blur: false,
                  labels: ['Theo loại'.tr, 'Theo ngày'.tr],
                  index: _mode,
                  onChanged: (i) => setState(() => _mode = i),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: () => showExpenseForm(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: Text('Thêm'.tr),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _SummaryRow([
            ('Tổng chi'.tr, VnFormat.moneyCompact(sum.total), colors.moneyOut),
            ('Số khoản'.tr, '${sum.count}', null),
            ('Bình quân'.tr, VnFormat.moneyCompact(sum.average), null),
          ]),
        ),
        if (groups.isEmpty)
          SizedBox(
            height: 240,
            child: EmptyHint('Chưa có chi phí nào trong kỳ này.'.tr,
                icon: Icons.receipt_long_outlined),
          )
        else
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: ClippedCard(
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(g.key,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      '{0} khoản · {1}%'.trf([g.items.length, g.pct(sum.total)]),
                      maxLines: 1),
                  trailing: Text(VnFormat.moneyCompact(g.amount),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  children: [
                    for (final e in g.items) _ExpenseRow(entry: e, byDay: _mode == 1),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _ExpenseRow extends ConsumerWidget {
  const _ExpenseRow({required this.entry, required this.byDay});

  final ExpenseEntry entry;
  final bool byDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = [
      byDay ? entry.category : VnFormat.date(entry.date),
      if (entry.name.isNotEmpty) entry.name,
      if (entry.note.isNotEmpty) entry.note,
    ].join(' · ');
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      title: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(VnFormat.money(entry.amount),
          style: const TextStyle(fontWeight: FontWeight.w600)),
      onTap: () => showExpenseForm(context, ref, entry: entry),
    );
  }
}




