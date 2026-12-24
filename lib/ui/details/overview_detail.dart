import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/models/stock_item.dart';
import '../../domain/services/money_rules.dart';
import '../../state/data_providers.dart';
import '../../state/layout/overview_layout.dart';
import '../../state/navigation/detail_state.dart';
import '../pages/overview/overview_kit.dart';
import '../pages/overview/overview_widgets.dart';
import '../widgets/common.dart';
import 'detail_parts.dart';

/// Khung chi tiết của một widget Tổng quan: nội dung cỡ Lớn, thêm danh sách đầy
/// đủ với Kho (mặt hàng) và Công & nợ (người làm).
class OverviewDetail extends ConsumerWidget {
  const OverviewDetail({super.key, required this.id, required this.onOpen});

  final String id;
  final ValueChanged<DetailRef> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: ovHeight(OvSize.l),
            child: OvPlain(child: OvContent(id, OvSize.l)),
          ),
          if (id == 'stock') ..._stock(context, ref),
          if (id == 'labor') ..._labor(context, ref),
        ],
      );

  Widget _row(DetailRef to, Widget child) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onOpen(to),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: child,
        ),
      );

  List<Widget> _stock(BuildContext context, WidgetRef ref) {
    // Đã hết và sắp hết lên trước.
    final items = [...ref.watch(stockItemsProvider)]..sort((a, b) {
        final l = b.level.index.compareTo(a.level.index);
        return l != 0 ? l : a.name.compareTo(b.name);
      });
    return [
      DetailHeader('Mặt hàng ({0})'.trf([items.length])),
      for (final StockItem i in items)
        _row(
          DetailRef.stockItem(i.id),
          DetailRow(
            leading:
                CircleAvatar(radius: 5, backgroundColor: i.level.color(context)),
            title: i.name,
            subtitle: i.level.label,
            trailing: '${VnFormat.number(i.quantity)} ${i.unit}',
          ),
        ),
    ];
  }

  List<Widget> _labor(BuildContext context, WidgetRef ref) {
    final span = ref.watch(ovWidgetSpanProvider('labor')).span;
    final rows = LaborLedger.byWorker(
        labor: ref.watch(laborProvider),
        payments: ref.watch(paymentsProvider),
        span: span);
    return [
      DetailHeader('Người làm ({0})'.trf([rows.length]), trailing: span.label),
      for (final w in rows)
        _row(
          DetailRef.worker(w.worker),
          DetailRow(
            title: w.worker,
            subtitle: '{0} · Đã trả {1}'.trf([
              VnFormat.moneyCompact(w.earned),
              VnFormat.moneyCompact(w.paid),
            ]),
            trailing: VnFormat.moneyCompact(w.owed),
            trailingColor: w.owed > 0 ? context.appColors.moneyOut : null,
          ),
        ),
    ];
  }
}
