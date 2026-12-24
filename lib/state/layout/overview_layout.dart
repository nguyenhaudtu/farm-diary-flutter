import 'dart:convert';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/i18n.dart';
import '../../domain/services/day.dart';
import '../../domain/services/money_rules.dart';
import '../money_period.dart';
import '../settings/view_memory.dart';
import 'dash_layout.dart' show layoutEditingProvider;

/// Khóa báo "đang chỉnh bố cục" của trang Tổng quan.
const kOverviewKey = 'overview';

/// Ba cỡ widget: Nhỏ (nửa ngang), Vừa (hết ngang), Lớn (hết ngang, cao hơn).
enum OvSize {
  s('Nhỏ'),
  m('Vừa'),
  l('Lớn');

  const OvSize(this._label);
  final String _label;
  String get label => _label.tr;
}

/// Mã các widget của Tổng quan (thứ tự = thứ tự thêm mới).
const ovAllIds = [
  'today',
  'weather',
  'cost',
  'upcoming',
  'shifts',
  'cycle',
  'stock',
  'labor',
  'harvest',
];

const double kOvGap = 12;

/// Chiều cao cố định theo cỡ (nội dung được vẽ vừa khít).
double ovHeight(OvSize s) => switch (s) {
      OvSize.s => 160,
      OvSize.m => 184,
      OvSize.l => 340,
    };

class OvItem {
  const OvItem(this.id, this.size);
  final String id;
  final OvSize size;

  OvItem withSize(OvSize s) => OvItem(id, s);
}

/// Số cột theo bề rộng vùng trang (màn lớn): 3 cột từ 1000 px, 2 cột từ 600 px.
int ovColumns(double width) => width >= 1000 ? 3 : (width >= 600 ? 2 : 1);

/// Chiều cao trong lưới nhiều cột: Nhỏ bằng Vừa, Lớn bằng đúng hai hàng → các
/// cột luôn thẳng hàng với nhau.
double _gridHeight(OvSize s) =>
    s == OvSize.l ? ovHeight(OvSize.m) * 2 + kOvGap : ovHeight(OvSize.m);

/// Xếp các widget: hai widget Nhỏ liền nhau ghép một hàng, widget Nhỏ lẻ nằm
/// bên trái. [cols] = 1: từ trên xuống; nhiều cột: mỗi widget chiếm một cột, vào
/// cột đang thấp nhất (ưu tiên bên trái). Trả về khung từng widget (cùng thứ tự).
List<Rect> ovPack(List<OvItem> items, double width, {int cols = 1}) {
  final colW = (width - kOvGap * (cols - 1)) / cols;
  final half = (colW - kOvGap) / 2;
  final ys = List<double>.filled(cols, 0);
  final out = <Rect>[];
  var i = 0;
  while (i < items.length) {
    final it = items[i];
    final h = cols == 1 ? ovHeight(it.size) : _gridHeight(it.size);
    var c = 0;
    for (var k = 1; k < cols; k++) {
      if (ys[k] < ys[c]) c = k;
    }
    final x = c * (colW + kOvGap);
    final y = ys[c];
    if (it.size == OvSize.s) {
      out.add(Rect.fromLTWH(x, y, half, h));
      if (i + 1 < items.length && items[i + 1].size == OvSize.s) {
        out.add(Rect.fromLTWH(x + half + kOvGap, y, half, h));
        i++;
      }
    } else {
      out.add(Rect.fromLTWH(x, y, colW, h));
    }
    i++;
    ys[c] = y + h + kOvGap;
  }
  return out;
}

/// Tổng chiều cao sau khi xếp.
double ovTotalHeight(List<Rect> rects) =>
    rects.isEmpty ? 0 : rects.map((r) => r.bottom).reduce((a, b) => a > b ? a : b);

class OvLayoutState {
  const OvLayoutState(this.pages, this.hidden);
  final List<List<OvItem>> pages;
  final List<String> hidden;

  static const defaults = OvLayoutState([
    [
      OvItem('today', OvSize.s),
      OvItem('weather', OvSize.s),
      OvItem('cost', OvSize.m),
      OvItem('upcoming', OvSize.m),
      OvItem('shifts', OvSize.s),
      OvItem('cycle', OvSize.s),
    ],
    [
      OvItem('stock', OvSize.m),
      OvItem('labor', OvSize.m),
      OvItem('harvest', OvSize.l),
    ],
  ], []);

  Map<String, Object?> toJson() => {
        'pages': [
          for (final p in pages)
            [
              for (final i in p) {'id': i.id, 's': i.size.index},
            ],
        ],
        'hidden': hidden,
      };

  /// Đọc JSON đã lưu; bỏ mã lạ, mã mới chưa có thì cho vào danh sách ẩn.
  static OvLayoutState parse(String? text) {
    if (text == null || text.isEmpty) return defaults;
    try {
      final j = jsonDecode(text) as Map;
      final seen = <String>{};
      final pages = <List<OvItem>>[];
      for (final p in (j['pages'] as List)) {
        final items = <OvItem>[];
        for (final e in (p as List)) {
          final m = e as Map;
          final id = m['id'] as String;
          if (!ovAllIds.contains(id) || !seen.add(id)) continue;
          final si = (m['s'] as num?)?.toInt() ?? 1;
          items.add(OvItem(id, OvSize.values[si.clamp(0, 2)]));
        }
        pages.add(items);
      }
      final hidden = <String>[
        for (final h in (j['hidden'] as List? ?? const []))
          if (h is String && ovAllIds.contains(h) && seen.add(h)) h,
      ];
      for (final id in ovAllIds) {
        if (seen.add(id)) hidden.add(id);
      }
      if (pages.isEmpty) pages.add([]);
      return OvLayoutState(pages, hidden);
    } on Object {
      return defaults;
    }
  }
}

/// Bố cục Tổng quan. Khi đang chỉnh, mọi thay đổi chỉ nằm trong bản nháp:
/// [commit] (nút Xong) mới lưu, [revert] trả về bố cục cũ.
class OvLayoutNotifier extends Notifier<OvLayoutState> {
  static const _key = 'ui.overview.layout';
  OvLayoutState? _snap;

  @override
  OvLayoutState build() =>
      OvLayoutState.parse(ref.read(viewMemoryProvider).text(_key));

  void begin() => _snap ??= state;

  void commit() {
    final pages = [
      for (final p in state.pages)
        if (p.isNotEmpty) p,
    ];
    state = OvLayoutState(pages.isEmpty ? [[]] : pages, state.hidden);
    ref.read(viewMemoryProvider).setText(_key, jsonEncode(state.toJson()));
    _snap = null;
  }

  void revert() {
    final s = _snap;
    if (s != null) state = s;
    _snap = null;
  }

  OvLayoutState _with(List<List<OvItem>> pages, [List<String>? hidden]) =>
      OvLayoutState(pages, hidden ?? state.hidden);

  List<List<OvItem>> _copy() => [for (final p in state.pages) [...p]];

  /// Chuyển widget [id] tới màn [page], vị trí [index] (null = cuối).
  void move(String id, int page, [int? index]) {
    final pages = _copy();
    for (final p in pages) {
      p.removeWhere((e) => e.id == id);
    }
    final item = state.pages.expand((p) => p).firstWhere((e) => e.id == id);
    final dst = pages[page.clamp(0, pages.length - 1)];
    dst.insert((index ?? dst.length).clamp(0, dst.length), item);
    state = _with(pages);
  }

  void resize(String id, OvSize size) {
    state = _with([
      for (final p in state.pages)
        [for (final i in p) i.id == id ? i.withSize(size) : i],
    ]);
  }

  void hide(String id) {
    state = _with([
      for (final p in state.pages) [for (final i in p) if (i.id != id) i],
    ], [...state.hidden, id]);
  }

  void show(String id, int page) {
    if (!state.hidden.contains(id)) return;
    final pages = _copy();
    pages[page.clamp(0, pages.length - 1)].add(OvItem(id, OvSize.m));
    state = _with(pages, [for (final h in state.hidden) if (h != id) h]);
  }

  /// Thêm màn hình trống; trả về vị trí màn mới.
  int addPage() {
    state = _with([..._copy(), <OvItem>[]]);
    return state.pages.length - 1;
  }

  /// Bỏ các màn trống (trừ màn đang xem [keep]) — dùng khi kéo xong.
  void pruneEmpty() {
    final pages = [
      for (final p in state.pages)
        if (p.isNotEmpty) p,
    ];
    if (pages.isEmpty) pages.add([]);
    if (pages.length != state.pages.length) state = _with(pages);
  }
}

final ovLayoutProvider =
    NotifierProvider<OvLayoutNotifier, OvLayoutState>(OvLayoutNotifier.new);

/// Đang chỉnh bố cục Tổng quan?
final ovEditingProvider =
    Provider<bool>((ref) => ref.watch(layoutEditingProvider) == kOverviewKey);

// ------------------------------------------------------------------- Kỳ

/// Kỳ chung của Tổng quan (Tuần / Tháng / Vụ), chuyển bằng nút Kỳ.
final ovPeriodProvider =
    NotifierProvider<MoneyPeriodNotifier, MoneyPeriodState>(
        () => MoneyPeriodNotifier('ui.view.overview.kind'));

/// Kỳ riêng của một widget: Tháng / Năm / Tất cả (null = theo kỳ chung).
enum OvPeriod {
  common,
  month,
  year,
  all;

  String get label => switch (this) {
        OvPeriod.common => 'Kỳ chung'.tr,
        OvPeriod.month => 'Tháng'.tr,
        OvPeriod.year => 'Năm'.tr,
        OvPeriod.all => 'Tất cả'.tr,
      };
}

class OvSpans {
  const OvSpans(this.span, this.prev);
  final DateSpan span;

  /// Kỳ liền trước để tính % tăng giảm (null = không so sánh được).
  final DateSpan? prev;
}

final ovSpanProvider = Provider.family<OvSpans, OvPeriod>((ref, p) {
  final now = DateTime.now();
  switch (p) {
    case OvPeriod.common:
      final seasons = ref.watch(moneySeasonsProvider);
      final st = ref.watch(ovPeriodProvider);
      return OvSpans(st.span(seasons, now), st.previous(seasons, now));
    case OvPeriod.month:
      final seasons = ref.watch(moneySeasonsProvider);
      return OvSpans(
        MoneyPeriod.resolve(kind: MoneyPeriodKind.month, now: now),
        MoneyPeriod.previous(
            kind: MoneyPeriodKind.month, now: now, seasons: seasons),
      );
    case OvPeriod.year:
      return OvSpans(
        DateSpan(DateTime(now.year), DateTime(now.year, 12, 31),
            'Năm {0}'.trf([now.year])),
        DateSpan(DateTime(now.year - 1), DateTime(now.year - 1, 12, 31),
            'Năm {0}'.trf([now.year - 1])),
      );
    case OvPeriod.all:
      return OvSpans(
          DateSpan(DateTime(2000), Day.add(now, 3650), 'Tất cả'.tr), null);
  }
});

class OvOverrides extends Notifier<Map<String, OvPeriod>> {
  @override
  Map<String, OvPeriod> build() => const {};

  /// Bấm nút đang chọn thì về kỳ chung.
  void toggle(String id, OvPeriod p) {
    final next = {...state};
    if (next[id] == p) {
      next.remove(id);
    } else {
      next[id] = p;
    }
    state = next;
  }
}

final ovOverrideProvider =
    NotifierProvider<OvOverrides, Map<String, OvPeriod>>(OvOverrides.new);

/// Kỳ đang dùng của widget [id].
final ovWidgetSpanProvider = Provider.family<OvSpans, String>((ref, id) {
  final p = ref.watch(ovOverrideProvider.select((m) => m[id])) ?? OvPeriod.common;
  return ref.watch(ovSpanProvider(p));
});
