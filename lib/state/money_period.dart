import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models/money_entry.dart';
import '../domain/services/day.dart';
import '../domain/services/money_rules.dart';
import 'data_providers.dart';
import 'db_providers.dart';
import 'settings/view_memory.dart';

/// Kỳ đang chọn (Tuần / Tháng / Vụ). Mỗi loại nhớ riêng ngày đầu / vụ đã
/// chọn, nên đổi qua lại giữa các nút không mất lựa chọn.
class MoneyPeriodState {
  const MoneyPeriodState({
    this.kind = MoneyPeriodKind.month,
    this.weekFrom,
    this.monthFrom,
    this.dayFrom,
    this.season = 0,
  });

  final MoneyPeriodKind kind;

  /// Ngày đầu đã chọn (null = tuần này / tháng này).
  final DateTime? weekFrom;
  final DateTime? monthFrom;

  /// Kỳ một ngày (null = hôm nay).
  final DateTime? dayFrom;

  /// Vụ đã chọn: vị trí trong danh sách vụ (0 = mới nhất).
  final int season;

  DateTime? get from => switch (kind) {
        MoneyPeriodKind.week => weekFrom,
        MoneyPeriodKind.month => monthFrom,
        MoneyPeriodKind.day => dayFrom,
        MoneyPeriodKind.season ||
        MoneyPeriodKind.year ||
        MoneyPeriodKind.all =>
          null,
      };

  DateSpan span(List<MoneySeason> seasons, DateTime now) => MoneyPeriod.resolve(
      kind: kind, now: now, seasons: seasons, from: from, season: season);

  DateSpan? previous(List<MoneySeason> seasons, DateTime now) =>
      MoneyPeriod.previous(
          kind: kind, now: now, seasons: seasons, from: from, season: season);
}

/// Kỳ của một nhóm trang; [memoryKey] nhớ loại kỳ (Tuần / Tháng / Vụ).
class MoneyPeriodNotifier extends Notifier<MoneyPeriodState> {
  MoneyPeriodNotifier([this.memoryKey = kKind]);

  static const kKind = 'ui.view.money.kind';
  final String memoryKey;

  @override
  MoneyPeriodState build() {
    final name = ref.read(viewMemoryProvider).text(memoryKey);
    final kind =
        MoneyPeriodKind.values.where((k) => k.name == name).firstOrNull ??
            MoneyPeriodKind.month;
    return MoneyPeriodState(kind: kind);
  }

  /// Bấm một nút lần đầu: chuyển sang loại kỳ đó (giữ ngày / vụ đã chọn).
  void setKind(MoneyPeriodKind k) {
    state = MoneyPeriodState(
        kind: k,
        weekFrom: state.weekFrom,
        monthFrom: state.monthFrom,
        dayFrom: state.dayFrom,
        season: state.season);
    ref.read(viewMemoryProvider).setText(memoryKey, k.name);
  }

  /// Chọn ngày đầu của Tuần (7 ngày) / Tháng (28–31 ngày).
  void pickFrom(MoneyPeriodKind k, DateTime from) => state = MoneyPeriodState(
        kind: k,
        weekFrom: k == MoneyPeriodKind.week ? Day.of(from) : state.weekFrom,
        monthFrom: k == MoneyPeriodKind.month ? Day.of(from) : state.monthFrom,
        dayFrom: k == MoneyPeriodKind.day ? Day.of(from) : state.dayFrom,
        season: state.season,
      );

  /// Chọn vụ (vị trí trong danh sách vụ, 0 = mới nhất).
  void pickSeason(int index) => state = MoneyPeriodState(
        kind: MoneyPeriodKind.season,
        weekFrom: state.weekFrom,
        monthFrom: state.monthFrom,
        dayFrom: state.dayFrom,
        season: index < 0 ? 0 : index,
      );

  /// Mở thẳng kỳ hiện tại (vd. từ ô "Tuần này" ở Hôm nay).
  void open(MoneyPeriodKind k) => state = MoneyPeriodState(kind: k);
}

/// Kỳ dùng chung trang Tiền và Thống kê.
final moneyPeriodProvider =
    NotifierProvider<MoneyPeriodNotifier, MoneyPeriodState>(
        MoneyPeriodNotifier.new);

/// Kỳ của Nhật ký › Ca làm (riêng, không kéo theo Tiền / Thống kê).
final shiftPeriodProvider =
    NotifierProvider<MoneyPeriodNotifier, MoneyPeriodState>(
        () => MoneyPeriodNotifier('ui.view.shifts.kind'));

/// Các vụ cho bộ chọn kỳ (mới nhất trước).
final moneySeasonsProvider = Provider<List<MoneySeason>>((ref) {
  final rows = ref.watch(seasonsStreamProvider).value ?? const [];
  return [
    for (final s in rows)
      MoneySeason(id: s.id, name: s.name, start: s.startDate ?? s.createdAt, end: s.endDate),
  ];
});

/// Khoảng ngày của kỳ đang chọn.
final moneySpanProvider = Provider<DateSpan>((ref) => ref
    .watch(moneyPeriodProvider)
    .span(ref.watch(moneySeasonsProvider), DateTime.now()));

/// Khoảng ngày của Nhật ký › Ca làm.
final shiftSpanProvider = Provider<DateSpan>((ref) => ref
    .watch(shiftPeriodProvider)
    .span(ref.watch(moneySeasonsProvider), DateTime.now()));

/// Cách tính chi phí phân thuốc & vật tư ở Thống kê:
/// true = Đã mua (phiếu nhập kho trong kỳ, kể cả chưa dùng — mặc định),
/// false = Đã dùng (theo ca Đã làm / Đang làm có trừ kho).
class CostByPurchaseNotifier extends Notifier<bool> {
  static const kKey = 'ui.view.stats.basis';

  @override
  bool build() => ref.read(viewMemoryProvider).index(kKey, 2) == 0;

  void set(bool purchase) {
    state = purchase;
    ref.read(viewMemoryProvider).setIndex(kKey, purchase ? 0 : 1);
  }
}

final costByPurchaseProvider =
    NotifierProvider<CostByPurchaseNotifier, bool>(CostByPurchaseNotifier.new);

/// Khoản chi dùng cho Thống kê theo [costByPurchaseProvider]: công luôn theo
/// ca; phân thuốc & vật tư theo phiếu nhập (Đã mua) hoặc theo ca (Đã dùng) —
/// không bao giờ cộng cả hai.
final statsCostFactsProvider = Provider<List<CostFact>>((ref) {
  final facts = ref.watch(costFactsProvider);
  if (!ref.watch(costByPurchaseProvider)) return facts;
  return [
    for (final f in facts)
      if (f.bucket == CostBucket.labor) f,
    ...ref.watch(purchaseFactsProvider),
  ];
});