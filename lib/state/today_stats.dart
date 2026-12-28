import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/services/money_rules.dart';
import 'money_period.dart';
import 'settings/view_memory.dart';

/// Kỳ của ô thống kê ở Hôm nay: 0 Tuần, 1 Tháng, 2 Vụ; 3 Năm, 4 Tất cả (chỉ khi
/// mở từ widget Tổng quan đang xem kỳ đó).
class StatsPeriodNotifier extends Notifier<int> {
  StatsPeriodNotifier(this.memoryKey);

  /// Khóa nhớ kỳ đã chọn (không đặt lại khi thoát app).
  final String memoryKey;

  @override
  int build() =>
      ref.read(viewMemoryProvider).index(memoryKey, statsPeriodKinds.length, fallback: 1);

  void set(int v) {
    state = v.clamp(0, statsPeriodKinds.length - 1);
    ref.read(viewMemoryProvider).setIndex(memoryKey, state);
  }
}

/// Ô thống kê chi phí.
final costStatsPeriodProvider =
    NotifierProvider<StatsPeriodNotifier, int>(
        () => StatsPeriodNotifier('ui.view.today.cost'));

/// Ô thống kê số ca làm theo loại.
final workStatsPeriodProvider =
    NotifierProvider<StatsPeriodNotifier, int>(
        () => StatsPeriodNotifier('ui.view.today.work'));

const statsPeriodKinds = [
  MoneyPeriodKind.week,
  MoneyPeriodKind.month,
  MoneyPeriodKind.season,
  MoneyPeriodKind.year,
  MoneyPeriodKind.all,
];

/// Khoảng ngày hiện tại của kỳ [idx] (vụ = vụ mới nhất).
final statsSpanProvider = Provider.family<DateSpan, int>((ref, idx) {
  return MoneyPeriod.resolve(
    kind: statsPeriodKinds[idx],
    now: DateTime.now(),
    seasons: ref.watch(moneySeasonsProvider),
  );
});
