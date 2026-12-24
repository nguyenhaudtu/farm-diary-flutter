import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../domain/models/shift.dart';
import '../../widgets/common.dart';
import '../../widgets/shift_tile.dart';
import '../../widgets/app_popups.dart';

/// Bảng trượt lên: danh sách ca (bấm ô thống kê → xem các ca tương ứng).
/// Mới nhất ở trên; bấm một ca mở chi tiết ca.
Future<void> showShiftListSheet(
    BuildContext context, String title, List<Shift> shifts) {
  final list = [...shifts]..sort((a, b) => b.date.compareTo(a.date));
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text('{0} · {1} ca'.trf([title, list.length]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
          Flexible(
            child: list.isEmpty
                ? SizedBox(
                    height: 160,
                    child: EmptyHint('Không có ca nào trong kỳ.'.tr,
                        icon: Icons.event_note_outlined),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (c, i) => const SizedBox(height: 8),
                    itemBuilder: (c, i) =>
                        SizedBox(height: 72, child: ShiftTile(shift: list[i])),
                  ),
          ),
        ],
      ),
    ),
  );
}
