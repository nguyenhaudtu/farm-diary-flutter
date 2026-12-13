import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../state/navigation/app_tab.dart';
import '../../../state/settings/view_memory.dart';
import '../../details/master_detail.dart';
import '../../widgets/animated_indexed_stack.dart';
import '../../widgets/auto_hide_bar.dart';
import '../../widgets/function_strip.dart' show StripAction;
import '../../widgets/pill_segmented.dart';
import '../../widgets/remembered_sub_tab.dart';
import '../diary/diary_page.dart' show WorkStatsView;
import '../money/money_stats.dart' show MoneyStatsView;
import '../money/period_bar.dart';
import 'recap_view.dart';

/// Thống kê: Việc (ca làm) · Tổng chi (tiền) · Tổng kết. Ba tab dùng chung
/// một thanh lọc kỳ (Tuần / Tháng / Vụ / Tùy chỉnh) như trang Tiền.
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> with RememberedSubTab {
  @override
  String get subTabKey => ViewMemory.statsTab;
  @override
  int get subTabCount => 3;
  @override
  AppTab get subTabOwner => AppTab.stats;

  static const _labels = ['Việc', 'Tổng chi', 'Tổng kết'];
  static const _icons = [
    Icons.event_note_outlined,
    Icons.payments_outlined,
    Icons.auto_awesome_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    return MasterDetail(
      tab: AppTab.stats,
      emptyText: 'Chọn một mục để xem chi tiết.'.tr,
      emptyIcon: Icons.bar_chart_rounded,
      master: _master(),
    );
  }

  Widget _master() {
    return FunctionBarLayout(
      filterActions: periodStripActions(context, ref),
      barActions: [
        for (final (i, l) in _labels.indexed)
          StripAction(_icons[i], l.tr, () => setSubTab(i), on: i == subTab),
      ],
      filter: const PeriodBar(),
      bar: PillSegmented(
        labels: [for (final l in _labels) l.tr],
        index: subTab,
        onChanged: setSubTab,
      ),
      child: AnimatedIndexedStack(
        index: subTab,
        children: const [WorkStatsView(), MoneyStatsView(), RecapView()],
      ),
    );
  }
}
