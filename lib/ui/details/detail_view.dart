import 'package:material_ui/material_ui.dart';

import '../../state/navigation/detail_state.dart';
import 'other_details.dart';
import 'overview_detail.dart';
import 'shift_detail.dart';
import 'stock_item_detail.dart';
import 'today_stats_detail.dart';

/// Chọn nội dung chi tiết theo loại mục.
class DetailView extends StatelessWidget {
  const DetailView({
    super.key,
    required this.detail,
    required this.onClose,
    this.onOpen,
    this.inSheet = false,
  });

  final DetailRef detail;
  final VoidCallback onClose;

  /// Mở mục khác tại cùng chỗ (khung phải / bảng trượt lên).
  final ValueChanged<DetailRef>? onOpen;
  final bool inSheet;

  @override
  Widget build(BuildContext context) => switch (detail.kind) {
        DetailKind.shift =>
          ShiftDetail(shiftId: detail.id, inSheet: inSheet, onClose: onClose),
        DetailKind.stockItem => StockItemDetail(
            itemId: detail.id,
            onClose: onClose,
            onOpen: onOpen ?? (_) {},
          ),
        DetailKind.worker => WorkerDetail(worker: detail.id),
        DetailKind.photo => PhotoDetail(photoId: detail.id),
        DetailKind.costStats => const CostStatsDetail(),
        DetailKind.workStats => const WorkStatsDetail(),
        DetailKind.openShifts => const OpenShiftsDetail(),
        DetailKind.overview =>
          OverviewDetail(id: detail.id, onOpen: onOpen ?? (_) {}),
      };
}




