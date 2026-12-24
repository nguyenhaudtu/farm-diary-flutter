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

/// Xếp các widget từ trên xuống (điện thoại): hai widget Nhỏ liền nhau ghép một
/// hàng, widget Nhỏ lẻ nằm bên trái. Trả về khung từng widget (cùng thứ tự).
List<Rect> ovPack(List<OvItem> items, double width) {
  final half = (width - kOvGap) / 2;
  final out = <Rect>[];
  var y = 0.0;
  var i = 0;
  while (i < items.length) {
    final it = items[i];
    final h = ovHeight(it.size);
    if (it.size == OvSize.s) {
      out.add(Rect.fromLTWH(0, y, half, h));
      if (i + 1 < items.length && items[i + 1].size == OvSize.s) {
        out.add(Rect.fromLTWH(half + kOvGap, y, half, h));
        i++;
      }
    } else {
      out.add(Rect.fromLTWH(0, y, width, h));
    }
    i++;
    y += h + kOvGap;
  }
  return out;
}

/// Số cột theo bề rộng vùng trang (màn lớn).
int ovColumns(double width) => width >= 940 ? 3 : (width >= 600 ? 2 : 1);

/// Chỗ của một widget trong lưới màn lớn: cột, hàng, số hàng, nửa trái / phải
/// (0 = cả cột).
typedef OvSlot = ({int col, int row, int span, int half});

/// Lưới màn lớn: mỗi widget chiếm một cột (hai Nhỏ liền nhau ghép chung), Lớn cao
/// hai hàng, vào cột đang thấp nhất. [fill]: ô cuối mỗi cột giãn xuống cho kín đáy.
({List<OvSlot> slots, int rows}) ovGrid(List<OvItem> items, int cols,
    {bool fill = false}) {
  final ys = List<int>.filled(cols, 0);
  final out = <OvSlot>[];
  var i = 0;
  while (i < items.length) {
    final it = items[i];
    final span = it.size == OvSize.l ? 2 : 1;
    var c = 0;
    for (var k = 1; k < cols; k++) {
      if (ys[k] < ys[c]) c = k;
    }
    final small = it.size == OvSize.s;
    out.add((col: c, row: ys[c], span: span, half: small ? 1 : 0));
    if (small && i + 1 < items.length && items[i + 1].size == OvSize.s) {
      out.add((col: c, row: ys[c], span: span, half: 2));
      i++;
    }
    i++;
    ys[c] += span;
  }
  final rows = ys.fold(0, (a, b) => a > b ? a : b);
  return (
    slots: [
      for (final s in out)
        fill && s.row + s.span == ys[s.col]
            ? (col: s.col, row: s.row, span: rows - s.row, half: s.half)
            : s,
    ],
    rows: rows,
  );
}

/// Chiều cao một hàng để lưới [rows] hàng cao đúng [avail] (bằng thanh điều hướng).
/// Quá nhiều hàng thì cuộn, nhưng khung nhìn luôn chứa trọn số hàng.
double ovRowHeight(int rows, double avail) {
  if (rows <= 0) return ovHeight(OvSize.m);
  final fit = (avail - kOvGap * (rows - 1)) / rows;
  if (fit >= 146) return fit > 440 ? 440 : fit;
  var n = ((avail + kOvGap) / (160 + kOvGap)).floor();
  if (n < 1) n = 1;
  final h = (avail - kOvGap * (n - 1)) / n;
  return h < 146 ? 146 : h;
}

List<Rect> ovGridRects(List<OvSlot> slots, double width, int cols, double rowH) {
  final colW = (width - kOvGap * (cols - 1)) / cols;
  final half = (colW - kOvGap) / 2;
  return [
    for (final s in slots)
      Rect.fromLTWH(
        s.col * (colW + kOvGap) + (s.half == 2 ? half + kOvGap : 0),
        s.row * (rowH + kOvGap),
        s.half == 0 ? colW : half,
        rowH * s.span + kOvGap * (s.span - 1),
      ),
  ];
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

/// Nút chỉnh sửa của Tổng quan do trang cung cấp, hiện trên thanh điều hướng.
class OvEditHandlers {
  void Function()? addWidget;
  void Function()? done;
}

final ovEditHandlersProvider = Provider<OvEditHandlers>((_) => OvEditHandlers());

/// Đang chỉnh bố cục Tổng quan?
final ovEditingProvider =
    Provider<bool>((ref) => ref.watch(layoutEditingProvider) == kOverviewKey);

// ------------------------------------------------------------------- Kỳ

/// Kỳ của từng widget, chọn bằng các nút trên widget. [all]: không nút nào bật.
enum OvPeriod {
  week,
  month,
  year,
  season,
  all;

  String get label => switch (this) {
        OvPeriod.week => 'Tuần'.tr,
        OvPeriod.month => 'Tháng'.tr,
        OvPeriod.season => 'Vụ'.tr,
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
    case OvPeriod.week || OvPeriod.month || OvPeriod.season:
      final kind = switch (p) {
        OvPeriod.week => MoneyPeriodKind.week,
        OvPeriod.month => MoneyPeriodKind.month,
        _ => MoneyPeriodKind.season,
      };
      final seasons = ref.watch(moneySeasonsProvider);
      return OvSpans(
        MoneyPeriod.resolve(kind: kind, now: now, seasons: seasons),
        MoneyPeriod.previous(kind: kind, now: now, seasons: seasons),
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

/// Kỳ đã chọn của từng widget (mặc định Tháng), nhớ trên máy.
class OvPeriods extends Notifier<Map<String, OvPeriod>> {
  static const _key = 'ui.overview.periods';

  @override
  Map<String, OvPeriod> build() {
    try {
      final j = jsonDecode(ref.read(viewMemoryProvider).text(_key) ?? '{}');
      return {
        for (final e in (j as Map).entries)
          for (final p in OvPeriod.values)
            if (p.name == e.value) e.key as String: p,
      };
    } on Object {
      return const {};
    }
  }

  void select(String id, OvPeriod p) {
    state = {...state, id: p};
    ref.read(viewMemoryProvider).setText(
        _key, jsonEncode({for (final e in state.entries) e.key: e.value.name}));
  }
}

final ovPeriodsProvider =
    NotifierProvider<OvPeriods, Map<String, OvPeriod>>(OvPeriods.new);

/// Kỳ đang chọn của widget [id].
final ovWidgetPeriodProvider = Provider.family<OvPeriod, String>((ref, id) =>
    ref.watch(ovPeriodsProvider.select((m) => m[id])) ?? OvPeriod.month);

/// Khoảng ngày của widget [id].
final ovWidgetSpanProvider = Provider.family<OvSpans, String>((ref, id) =>
    ref.watch(ovSpanProvider(ref.watch(ovWidgetPeriodProvider(id)))));
