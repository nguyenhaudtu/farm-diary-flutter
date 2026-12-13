import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format/vn_format.dart';
import '../domain/services/money_rules.dart' show MoneyPeriod;
import 'settings/view_memory.dart';

/// Tuần đang xem ở Nhật ký › Tuần (thứ Hai đầu tuần) và chiều T2→CN / CN→T2.
class DiaryWeek {
  const DiaryWeek(this.start, this.reversed, [this.hideEmpty = false]);
  final DateTime start;
  final bool reversed;

  /// Ẩn các ngày không có ca (đỡ dài).
  final bool hideEmpty;
}

class DiaryWeekNotifier extends Notifier<DiaryWeek> {
  static const kReversed = 'ui.view.diary.reversed';
  static const kHideEmpty = 'ui.view.diary.hideEmpty';

  ViewMemory get _m => ref.read(viewMemoryProvider);

  @override
  DiaryWeek build() {
    final m = ref.read(viewMemoryProvider);
    return DiaryWeek(VnFormat.startOfWeek(DateTime.now()), m.flag(kReversed),
        m.flag(kHideEmpty));
  }

  void move(int weeks) => state = DiaryWeek(
      DateTime(state.start.year, state.start.month, state.start.day + 7 * weeks),
      state.reversed, state.hideEmpty);

  void today() => state = DiaryWeek(
      VnFormat.startOfWeek(DateTime.now()), state.reversed, state.hideEmpty);

  /// Chọn ngày đầu: xem 7 ngày từ [from].
  void pick(DateTime from) => state = DiaryWeek(
      DateTime(from.year, from.month, from.day), state.reversed,
      state.hideEmpty);

  void toggleReversed() {
    state = DiaryWeek(state.start, !state.reversed, state.hideEmpty);
    _m.setFlag(kReversed, state.reversed);
  }

  void toggleHideEmpty() {
    state = DiaryWeek(state.start, state.reversed, !state.hideEmpty);
    _m.setFlag(kHideEmpty, state.hideEmpty);
  }
}

final diaryWeekProvider =
    NotifierProvider<DiaryWeekNotifier, DiaryWeek>(DiaryWeekNotifier.new);

/// Ngày đầu của "tháng" đang xem ở Nhật ký › Tháng (mặc định mùng 1 tháng
/// này; chọn ngày khác thì xem đủ số ngày của tháng đó, vd. 7/2 → 6/3).
class DiaryMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() => DateTime(DateTime.now().year, DateTime.now().month);

  void move(int months) => state = MoneyPeriod.addMonths(state, months);

  void pick(DateTime from) => state = DateTime(from.year, from.month, from.day);

  void today() => state = DateTime(DateTime.now().year, DateTime.now().month);
}

final diaryMonthProvider =
    NotifierProvider<DiaryMonthNotifier, DateTime>(DiaryMonthNotifier.new);