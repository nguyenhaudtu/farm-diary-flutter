import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/details.dart';
import '../data_providers.dart';
import 'app_tab.dart';

enum DetailKind {
  shift,
  stockItem,
  worker,
  photo,
  costStats,
  workStats,
  openShifts,

  /// Nội dung mở rộng của một widget Tổng quan (id = mã widget).
  overview,
}

/// Mục đang mở ở khung chi tiết (Master–Detail).
@immutable
class DetailRef {
  const DetailRef(this.kind, this.id);

  const DetailRef.shift(String id) : this(DetailKind.shift, id);
  const DetailRef.stockItem(String id) : this(DetailKind.stockItem, id);
  const DetailRef.worker(String name) : this(DetailKind.worker, name);
  const DetailRef.photo(String id) : this(DetailKind.photo, id);
  const DetailRef.costStats() : this(DetailKind.costStats, 'cost');
  const DetailRef.workStats() : this(DetailKind.workStats, 'work');
  const DetailRef.openShifts() : this(DetailKind.openShifts, 'open');
  const DetailRef.overview(String id) : this(DetailKind.overview, id);

  final DetailKind kind;
  final String id;

  @override
  bool operator ==(Object other) =>
      other is DetailRef && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

/// Mỗi tab tự nhớ mục đang mở (chuyển tab rồi quay lại vẫn giữ).
/// Chỉ trong phiên chạy, không lưu.
class OpenDetails extends Notifier<Map<AppTab, DetailRef>> {
  @override
  Map<AppTab, DetailRef> build() => const {};

  void open(AppTab tab, DetailRef ref) => state = {...state, tab: ref};

  /// Đổi trang: đóng khung chi tiết của các trang khác (chỉ giữ trang [tab]).
  void keepOnly(AppTab tab) {
    final keep = state[tab];
    final next = keep == null ? <AppTab, DetailRef>{} : {tab: keep};
    if (next.length != state.length) state = next;
  }

  void close(AppTab tab) {
    if (!state.containsKey(tab)) return;
    state = {...state}..remove(tab);
  }
}

final openDetailsProvider =
    NotifierProvider<OpenDetails, Map<AppTab, DetailRef>>(OpenDetails.new);

final shiftLinesProvider =
    StreamProvider.autoDispose.family<ShiftLines, String>(
  (ref, id) => ref.watch(farmQueriesProvider).watchShiftLines(id),
);

final itemMovesProvider =
    StreamProvider.autoDispose.family<List<StockMoveView>, String>(
  (ref, id) => ref.watch(farmQueriesProvider).watchItemMoves(id),
);





