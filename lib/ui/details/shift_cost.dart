import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/layout/breakpoints.dart';
import '../../domain/models/details.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/money_rules.dart';
import '../../state/money_period.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/sub_tab_request.dart';
import '../widgets/app_popups.dart';
import 'detail_parts.dart';

/// 3 ô Chi phí ca / Công / Tổng của một ca, chạm được:
/// - Chi phí ca: phân thuốc và vật tư đã dùng;
/// - Công: người làm và tiền công;
/// - Tổng: Thống kê › Tổng kết của ngày làm ca.
class ShiftCostStats extends ConsumerWidget {
  const ShiftCostStats({super.key, required this.shift, required this.lines});

  final Shift shift;
  final ShiftLines? lines;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DetailStats(
        [
          ('Chi phí ca'.tr, VnFormat.moneyCompact(shift.materialCost), null),
          ('Công'.tr, VnFormat.moneyCompact(shift.laborCost), null),
          ('Tổng'.tr, VnFormat.moneyCompact(shift.totalCost), null),
        ],
        onTap: [
          () => _show(
                context,
                title: 'Phân thuốc / vật tư'.tr,
                total: shift.materialCost,
                empty: 'Ca này không dùng phân thuốc hay vật tư.'.tr,
                rows: [
                  for (final m in lines?.materials ?? const <ShiftMaterialLine>[])
                    DetailRow(
                      title: m.itemName,
                      subtitle: '${VnFormat.number(m.qty)} ${m.unit}',
                      trailing: VnFormat.moneyCompact(m.amount),
                    ),
                ],
              ),
          () => _show(
                context,
                title: 'Nhân công'.tr,
                total: shift.laborCost,
                empty: 'Ca này chưa ghi công.'.tr,
                rows: [
                  for (final l in lines?.labor ?? const <ShiftLaborLine>[])
                    DetailRow(
                      title: l.worker,
                      subtitle: [
                        if (l.task != null && l.task!.isNotEmpty) l.task!,
                        l.paid ? 'Đã trả'.tr : 'Chưa trả'.tr
                      ].join(' · '),
                      trailing: VnFormat.moneyCompact(l.amount),
                    ),
                ],
              ),
          () {
            // Đóng bảng trượt / khung xem ảnh đang phủ rồi mới sang Thống kê.
            Navigator.of(context, rootNavigator: true)
                .popUntil((r) => r.isFirst);
            ref
                .read(moneyPeriodProvider.notifier)
                .pickFrom(MoneyPeriodKind.day, shift.date);
            goToSubTab(ref.read, AppTab.stats, StatsSub.recap);
          },
        ],
      );

  void _show(
    BuildContext context, {
    required String title,
    required int total,
    required String empty,
    required List<Widget> rows,
  }) {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader(title, trailing: VnFormat.money(total)),
        if (rows.isEmpty) DetailNote(empty),
        ...rows,
      ],
    );
    if (Breakpoints.isWide(MediaQuery.sizeOf(context))) {
      showAppDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: body,
            ),
          ),
        ),
      );
      return;
    }
    showAppSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: body,
        ),
      ),
    );
  }
}
