import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/vn_format.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/models/details.dart';
import '../../domain/models/farm_enums.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/navigation/detail_state.dart';
import '../forms/form_kit.dart';
import '../forms/stock_actions.dart';
import '../widgets/common.dart';
import 'detail_parts.dart';
import 'item_images.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';

/// Chi tiết mặt hàng kho: Nhập / Xuất / Kiểm kê, menu Sửa / Gộp / Xóa,
/// thông tin, ảnh, lịch sử phiếu.
class StockItemDetail extends ConsumerWidget {
  const StockItemDetail({
    super.key,
    required this.itemId,
    required this.onClose,
    required this.onOpen,
  });

  final String itemId;
  final VoidCallback onClose;
  final ValueChanged<DetailRef> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item =
        ref.watch(stockItemsProvider).where((i) => i.id == itemId).firstOrNull;
    if (item == null) return DetailMissing('Mặt hàng này đã bị xóa.'.tr);
    final row = ref.watch(itemRowProvider(itemId)).value;
    final moves = ref.watch(itemMovesProvider(itemId)).value;
    final theme = Theme.of(context);
    final levelColor = item.level.color(context);
    String qty(double q) => '${VnFormat.number(q)} ${item.unit}';
    void run(StockAction a) => runStockAction(context, ref, item, a,
        onOpen: onOpen, onClose: onClose);

    final info = <(String, String)>[
      if (row?.composition case final v? when v.isNotEmpty) ('Thành phần', v),
      if (row?.usage case final v? when v.isNotEmpty) ('Công dụng', v),
      if (row?.doseQty != null)
        (
          'Liều lượng'.tr,
          [
            '${VnFormat.number(row!.doseQty!)} ${row.doseUnit ?? ''}'.trim(),
            if (row.waterL != null) '{0} lít nước'.trf([VnFormat.number(row.waterL!)]),
          ].join(' / ')
        )
      else if (row?.waterL != null)
        ('Nước pha'.tr, '{0} lít'.trf([VnFormat.number(row!.waterL!)])),
      if (row?.phiDays != null) ('Cách ly (PHI)'.tr, '{0} ngày'.trf([row!.phiDays])),
      if (row?.note case final v? when v.isNotEmpty) ('Ghi chú', v),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(item.name,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: StatusChip(label: item.level.label, color: levelColor),
            ),
            PopupMenuButton<StockAction>(
              tooltip: 'Thao tác khác'.tr,
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: run,
              itemBuilder: (context) => [
                for (final a in StockAction.values)
                  PopupMenuItem(
                    value: a,
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(a.icon,
                          color: a == StockAction.delete
                              ? theme.colorScheme.error
                              : null),
                      title: Text(a.label),
                    ),
                  ),
              ],
            ),
          ],
        ),
        Text('${item.kind.label} · ${item.group}',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final a in const [
              StockAction.stockIn,
              StockAction.stockOut,
              StockAction.audit,
            ]) ...[
              if (a != StockAction.stockIn) const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => run(a),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: Icon(a.icon, size: 18),
                  label: Text(a.label, maxLines: 1),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        DetailStats([
          ('Tồn'.tr, qty(item.quantity), levelColor),
          ('Giá BQ'.tr, VnFormat.moneyCompact(item.avgPrice), null),
          ('Giá trị'.tr, VnFormat.moneyCompact(item.stockValue), null),
        ]),
        const SizedBox(height: 8),
        DetailStats([
          ('Dự kiến dùng'.tr, qty(item.plannedQty), null),
          ('Sau dự kiến'.tr, qty(item.freeQty), null),
          ('Tối thiểu'.tr, qty(item.lowThreshold), null),
        ]),
        if (info.isNotEmpty) ...[
          DetailHeader('Thông tin'.tr),
          for (final (label, value) in info) _InfoLine(label, value),
        ],
        ItemImagesSection(itemId: itemId, itemName: item.name),
        DetailHeader('Lịch sử phiếu'.tr,
            trailing: moves == null ? null : '{0} phiếu'.trf([moves.length])),
        if (moves != null && moves.isEmpty)
          DetailNote('Chưa có phiếu nhập / xuất nào.'.tr),
        for (final m in moves ?? const <StockMoveView>[])
          InkWell(
            borderRadius: BorderRadius.circular(10),
            // Phiếu bấm tay: chạm để xóa (phiếu theo ca: sửa ở ca).
            onTap: m.fromShift ? null : () => _deleteMove(context, ref, m),
            child: DetailRow(
              leading: _MoveIcon(m.type),
              title: m.fromShift
                  ? (m.note ?? 'Xuất theo ca'.tr)
                  : (m.note?.isNotEmpty ?? false)
                      ? '${m.type.label} · ${m.note}'
                      : m.type.label,
              subtitle: [
                VnFormat.date(m.date),
                if (m.unitCost != null)
                  '${VnFormat.moneyCompact(m.unitCost!.round())}/${item.unit}',
              ].join(' · '),
              trailing:
                  '${_sign(m.type, m.qty)}${VnFormat.number(m.qty.abs())}',
              trailingColor: m.type == StockMoveType.xuat ||
                      (m.type == StockMoveType.dieuChinh && m.qty < 0)
                  ? context.appColors.moneyOut
                  : context.appColors.moneyIn,
            ),
          ),
      ],
    );
  }

  Future<void> _deleteMove(
      BuildContext context, WidgetRef ref, StockMoveView m) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa phiếu {0}?'.trf([m.type.label.toLowerCase()])),
        content: Text('{0} · {1}{2}. Tồn và giá BQ tính lại. Không hoàn tác được.'.trf([VnFormat.date(m.date), _sign(m.type, m.qty), VnFormat.number(m.qty.abs())])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Hủy'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Xóa phiếu'.tr),
          ),
        ],
      ),
    );
    if (!(ok ?? false)) return;
    await ref.read(stockRepositoryProvider).deleteMove(m.id);
    showToast(messenger, 'Đã xóa phiếu'.tr);
  }

  static String _sign(StockMoveType t, double q) => switch (t) {
        StockMoveType.nhap => '+',
        StockMoveType.xuat => '−',
        StockMoveType.dieuChinh => q < 0 ? '−' : '+',
      };
}

class _InfoLine extends StatelessWidget {
  const _InfoLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _MoveIcon extends StatelessWidget {
  const _MoveIcon(this.type);

  final StockMoveType type;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 16,
      backgroundColor: scheme.surfaceContainerHighest,
      foregroundColor: scheme.onSurfaceVariant,
      child: Icon(
        switch (type) {
          StockMoveType.nhap => Icons.south_west_rounded,
          StockMoveType.xuat => Icons.north_east_rounded,
          StockMoveType.dieuChinh => Icons.fact_check_outlined,
        },
        size: 18,
      ),
    );
  }
}
