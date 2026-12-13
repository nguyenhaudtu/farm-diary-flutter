import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/vn_text.dart';
import '../../domain/models/stock_item.dart';
import '../settings/view_memory.dart';
import '../../core/i18n/i18n.dart';

/// Kiểu xem danh sách Kho.
enum StockViewMode {
  cards('Thẻ'),
  table('Bảng');

  const StockViewMode(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Cách xếp mặt hàng (dạng thẻ: xếp trong từng nhóm; dạng bảng: cả danh sách).
enum StockSort {
  lastIn('Nhập gần nhất', defaultDesc: true),
  name('Tên'),
  qty('Tồn'),
  price('Giá BQ', defaultDesc: true),
  value('Giá trị', defaultDesc: true),
  level('Trạng thái');

  const StockSort(this._label, {this.defaultDesc = false});
  final String _label;
  String get label => _label.tr;

  /// Chiều mặc định khi chọn (ngày, tiền: lớn trước).
  final bool defaultDesc;
}

@immutable
class StockView {
  const StockView({
    this.mode = StockViewMode.cards,
    this.sort = StockSort.lastIn,
    this.desc = true,
    this.filter,
    this.showTiles = false,
    this.searchOpen = false,
    this.query = '',
  });

  final StockViewMode mode;
  final StockSort sort;
  final bool desc;

  /// null = Tất cả.
  final StockLevel? filter;

  /// Ô tổng hợp (lưới chỉnh được) phía trên danh sách — mặc định ẩn.
  final bool showTiles;

  /// Ô tìm kiếm (không lưu giữa các lần mở app).
  final bool searchOpen;
  final String query;

  StockView copyWith({
    StockViewMode? mode,
    StockSort? sort,
    bool? desc,
    StockLevel? Function()? filter,
    bool? showTiles,
    bool? searchOpen,
    String? query,
  }) {
    return StockView(
      mode: mode ?? this.mode,
      sort: sort ?? this.sort,
      desc: desc ?? this.desc,
      filter: filter == null ? this.filter : filter(),
      showTiles: showTiles ?? this.showTiles,
      searchOpen: searchOpen ?? this.searchOpen,
      query: query ?? this.query,
    );
  }

  /// Lọc theo mức tồn + từ khóa (tên, nhóm, đơn vị; không phân biệt dấu).
  List<StockItem> apply(Iterable<StockItem> items) {
    final q = query.trim();
    final out = [
      for (final i in items)
        if ((filter == null || i.level == filter) &&
            (q.isEmpty ||
                VnText.contains('${i.name} ${i.group} ${i.unit}', q)))
          i,
    ]..sort(compare);
    return out;
  }

  int compare(StockItem a, StockItem b) {
    final c = switch (sort) {
      StockSort.lastIn => _date(a.lastInDate).compareTo(_date(b.lastInDate)),
      StockSort.name => 0,
      StockSort.qty => a.quantity.compareTo(b.quantity),
      StockSort.price => a.avgPrice.compareTo(b.avgPrice),
      StockSort.value => a.stockValue.compareTo(b.stockValue),
      // Cần chú ý trước: Sắp hết → Đã hết → Còn.
      StockSort.level => _levelRank(a.level).compareTo(_levelRank(b.level)),
    };
    if (c != 0) return desc ? -c : c;
    // Cùng giá trị (hoặc xếp theo tên): theo tên A→Z (Z→A nếu xếp tên giảm).
    final n = VnText.compare(a.name, b.name);
    return sort == StockSort.name && desc ? -n : n;
  }

  static int _date(DateTime? d) => d?.millisecondsSinceEpoch ?? 0;

  static int _levelRank(StockLevel l) => switch (l) {
        StockLevel.low => 0,
        StockLevel.out => 1,
        StockLevel.ok => 2,
      };

  /// Gom nhóm (thứ tự nhóm A→Z, "Khác" cuối), giữ thứ tự mặt hàng đã xếp.
  static List<(String, List<StockItem>)> groups(List<StockItem> sorted) {
    final map = <String, List<StockItem>>{};
    for (final i in sorted) {
      (map[i.group] ??= []).add(i);
    }
    final keys = map.keys.toList()
      ..sort((a, b) {
        if (a == 'Khác') return 1;
        if (b == 'Khác') return -1;
        return VnText.compare(a, b);
      });
    return [for (final k in keys) (k, map[k]!)];
  }
}

/// Kiểu xem Kho dùng chung cho Phân thuốc và Vật tư; lưu trên máy
/// (trừ ô tìm kiếm).
class StockViewController extends Notifier<StockView> {
  static const kMode = 'ui.view.stock.mode';
  static const kSort = 'ui.view.stock.sort';
  static const kDesc = 'ui.view.stock.desc';
  static const kFilter = 'ui.view.stock.filter';
  static const kTiles = 'ui.view.stock.tiles';

  ViewMemory get _m => ref.read(viewMemoryProvider);

  @override
  StockView build() {
    final m = ref.watch(viewMemoryProvider);
    T? byName<T extends Enum>(List<T> values, String? name) =>
        values.where((v) => v.name == name).firstOrNull;
    final sort = byName(StockSort.values, m.text(kSort)) ?? StockSort.lastIn;
    return StockView(
      mode: byName(StockViewMode.values, m.text(kMode)) ?? StockViewMode.cards,
      sort: sort,
      desc: m.flag(kDesc, fallback: sort.defaultDesc),
      filter: byName(StockLevel.values, m.text(kFilter)),
      showTiles: m.flag(kTiles),
    );
  }

  void setMode(StockViewMode mode) {
    state = state.copyWith(mode: mode);
    _m.setText(kMode, mode.name);
  }

  /// Chọn cách xếp; chọn lại cách đang dùng (tiêu đề cột bảng) → đảo chiều.
  void setSort(StockSort sort, {bool toggle = false}) {
    final desc = toggle && sort == state.sort ? !state.desc : sort.defaultDesc;
    state = state.copyWith(sort: sort, desc: desc);
    _m
      ..setText(kSort, sort.name)
      ..setFlag(kDesc, desc);
  }

  void setFilter(StockLevel? level) {
    state = state.copyWith(filter: () => level);
    _m.setText(kFilter, level?.name);
  }

  void setShowTiles(bool show) {
    state = state.copyWith(showTiles: show);
    _m.setFlag(kTiles, show);
  }

  void openSearch() => state = state.copyWith(searchOpen: true);

  /// Đóng ô tìm kiếm và xóa từ khóa. Trả `false` nếu đang đóng sẵn.
  bool closeSearch() {
    if (!state.searchOpen && state.query.isEmpty) return false;
    state = state.copyWith(searchOpen: false, query: '');
    return true;
  }

  void setQuery(String q) => state = state.copyWith(query: q);
}

final stockViewProvider =
    NotifierProvider<StockViewController, StockView>(StockViewController.new);
