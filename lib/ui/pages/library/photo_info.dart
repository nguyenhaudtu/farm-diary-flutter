import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/theme/app_colors.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/details.dart';
import '../../../domain/models/photo.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../../state/navigation/detail_state.dart';
import '../../details/detail_parts.dart';
import '../../widgets/common.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';

/// Bảng thông tin của ảnh (vuốt lên trên ảnh): mặt hàng hoặc ca chứa ảnh, kèm
/// phân thuốc / vật tư và công của ca.
Future<void> showPhotoInfo(BuildContext context, Photo photo) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: PhotoInfoSheet(photo: photo),
      ),
    ),
  );
}

class PhotoInfoSheet extends ConsumerWidget {
  const PhotoInfoSheet({super.key, required this.photo});

  final Photo photo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(photo.label,
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(
          [
            photo.source.label,
            VnFormat.fullDate(photo.date),
            if (photo.tag.isNotEmpty) photo.tag,
          ].join(' · '),
          style:
              theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 2),
        Text('Ngày tạo ảnh: {0}'.trf([VnFormat.fullDate(photo.date)]),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
        if (photo.fileName.isNotEmpty)
          Text(photo.fileName,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        if (photo.itemId != null) _ItemInfo(itemId: photo.itemId!),
        if (photo.shiftId != null) _ShiftInfo(shiftId: photo.shiftId!),
      ],
    );
  }
}

class _ItemInfo extends ConsumerWidget {
  const _ItemInfo({required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item =
        ref.watch(stockItemsProvider).where((i) => i.id == itemId).firstOrNull;
    final row = ref.watch(itemRowProvider(itemId)).value;
    if (item == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: DetailNote('Mặt hàng này đã bị xóa.'.tr),
      );
    }
    final extra = <(String, String)>[
      if ((row?.composition ?? '').isNotEmpty) ('Thành phần'.tr, row!.composition!),
      if ((row?.usage ?? '').isNotEmpty) ('Công dụng'.tr, row!.usage!),
      if ((row?.phiDays ?? 0) > 0) ('Cách ly'.tr, '{0} ngày'.trf([row!.phiDays])),
      if ((row?.note ?? '').isNotEmpty) ('Ghi chú'.tr, row!.note!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader('Mặt hàng'.tr),
        DetailStats([
          ('Tồn'.tr, '${VnFormat.number(item.quantity)} ${item.unit}', null),
          ('Giá BQ'.tr, VnFormat.moneyCompact(item.avgPrice), null),
          ('Giá trị'.tr, VnFormat.moneyCompact(item.stockValue), null),
        ]),
        DetailRow(
          title: item.name,
          subtitle: [
            item.kind.label,
            if (item.group.isNotEmpty) item.group,
            item.level.label,
            if (item.lastInDate != null)
              'nhập {0}'.trf([VnFormat.date(item.lastInDate!)]),
          ].join(' · '),
        ),
        for (final (k, v) in extra) DetailRow(title: k, subtitle: v),
        _MoveHistory(itemId: itemId, unit: item.unit),
      ],
    );
  }
}

/// Lịch sử nhập / xuất gần nhất của mặt hàng (xem đầy đủ ở Kho).
class _MoveHistory extends ConsumerWidget {
  const _MoveHistory({required this.itemId, required this.unit});

  final String itemId;
  final String unit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moves = ref.watch(itemMovesProvider(itemId)).value;
    if (moves == null) return const SizedBox.shrink();
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader('Lịch sử nhập / xuất'.tr, trailing: '{0} phiếu'.trf([moves.length])),
        if (moves.isEmpty) DetailNote('Chưa có phiếu nào.'.tr),
        for (final m in moves.take(8))
          DetailRow(
            title: m.fromShift
                ? (m.note ?? 'Xuất theo ca'.tr)
                : (m.note?.isNotEmpty ?? false)
                    ? '${m.type.label} · ${m.note}'
                    : m.type.label,
            subtitle: VnFormat.date(m.date),
            trailing:
                '${m.type == StockMoveType.xuat ? '-' : (m.qty > 0 ? '+' : '')}${VnFormat.number(m.qty.abs())} $unit',
            trailingColor: m.type == StockMoveType.xuat || m.qty < 0
                ? colors.moneyOut
                : colors.moneyIn,
          ),
        if (moves.length > 8)
          DetailNote('Còn {0} phiếu cũ hơn, xem trong Kho.'.trf([moves.length - 8])),
      ],
    );
  }
}

class _ShiftInfo extends ConsumerWidget {
  const _ShiftInfo({required this.shiftId});

  final String shiftId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shift =
        ref.watch(shiftsProvider).where((s) => s.id == shiftId).firstOrNull;
    final lines = ref.watch(shiftLinesProvider(shiftId)).value;
    if (shift == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: DetailNote('Ca này đã bị xóa.'.tr),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader('Ca làm'.tr),
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(shift.displayName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 16)),
                  ShiftRainTag(shift),
                ],
              ),
            ),
            StatusChip(
                label: shift.status.label, color: shift.status.color(context)),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          [
            VnFormat.fullDate(shift.date),
            if (shift.plot.isNotEmpty) shift.plot,
            shift.workType,
          ].join(' · '),
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        DetailStats([
          ('Phân thuốc'.tr, VnFormat.moneyCompact(shift.materialCost), null),
          ('Công'.tr, VnFormat.moneyCompact(shift.laborCost), null),
          ('Tổng'.tr, VnFormat.moneyCompact(shift.totalCost), null),
        ]),
        if (lines != null && lines.materials.isNotEmpty) ...[
          DetailHeader('Phân thuốc / vật tư'.tr),
          for (final ShiftMaterialLine m in lines.materials)
            DetailRow(
              title: m.itemName,
              subtitle: '${VnFormat.number(m.qty)} ${m.unit}',
              trailing: VnFormat.moneyCompact(m.amount),
            ),
        ],
        if (lines != null && lines.labor.isNotEmpty) ...[
          DetailHeader('Nhân công'.tr),
          for (final ShiftLaborLine l in lines.labor)
            DetailRow(
              title: l.worker,
              subtitle: [
                if (l.task != null && l.task!.isNotEmpty) l.task!,
                l.paid ? 'Đã trả'.tr : 'Chưa trả'.tr
              ].join(' · '),
              trailing: VnFormat.moneyCompact(l.amount),
            ),
        ],
      ],
    );
  }
}
