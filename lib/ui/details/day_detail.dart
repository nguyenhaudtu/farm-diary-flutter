import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../domain/services/day.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../forms/shift_actions.dart';
import '../widgets/shift_tile.dart';
import 'detail_parts.dart';
import '../../core/i18n/i18n.dart';

/// Ô riêng ở khung phải của Nhật ký › Tháng: các ca làm trong ngày đang chọn
/// (nằm trên Chi tiết ca làm).
class DayShiftsPane extends ConsumerWidget {
  const DayShiftsPane({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(diarySelectedDayProvider) ?? DateTime.now();
    final shifts = [
      for (final s in ref.watch(shiftsProvider))
        if (Day.same(s.date, day)) s,
    ];
    return ListView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      children: [
        Row(children: [
          Expanded(
            child: DetailHeader('Ca làm trong ngày ({0})'.trf([shifts.length]),
                trailing: VnFormat.fullDate(day)),
          ),
          IconButton(
            tooltip: 'Đóng'.tr,
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                ref.read(diarySelectedDayProvider.notifier).select(null),
            icon: const Icon(Icons.close_rounded),
          ),
        ]),
        if (shifts.isEmpty) DetailNote('Không có ca nào.'.tr),
        for (final s in shifts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(height: 56, child: ShiftTile(shift: s, showDate: false, compact: true)),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => addShift(context, ref, date: day),
            icon: const Icon(Icons.add_rounded),
            label: Text('Thêm ca ngày {0}'.trf([VnFormat.dayMonth(day)])),
          ),
        ),
      ],
    );
  }
}

/// Chiều cao ô Ca làm trong ngày theo số ca (gọn khi ít ca).
double dayShiftsPaneHeight(int count) => count == 0 ? 130 : 96 + count * 64.0;

