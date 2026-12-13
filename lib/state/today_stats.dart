import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/services/money_rules.dart';
import 'money_period.dart';
import 'settings/view_memory.dart';

/// Kỳ của ô thống kê ở Hôm nay: 0 Tuần, 1 Tháng, 2 Vụ.
class StatsPeriodNotifier extends Notifier<int> {
  StatsPeriodNotifier(this.memoryKey);

  /// Khóa nhớ kỳ đã chọn (không đặt lại khi thoát app).
  final String memoryKey;

  @override
  int build() =>
      ref.read(viewMemoryProvider).index(memoryKey, 3, fallback: 1);

  void set(int v) {
    state = v.clamp(0, 2);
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

const statsPeriodLabels = ['Tuần', 'Tháng', 'Vụ'];

/// Khoảng ngày hiện tại của kỳ [idx] (vụ = vụ mới nhất).
final statsSpanProvider = Provider.family<DateSpan, int>((ref, idx) {
  return MoneyPeriod.resolve(
    kind: const [
      MoneyPeriodKind.week,
      MoneyPeriodKind.month,
      MoneyPeriodKind.season,
    ][idx.clamp(0, 2)],
    now: DateTime.now(),
    seasons: ref.watch(moneySeasonsProvider),
  );
});
