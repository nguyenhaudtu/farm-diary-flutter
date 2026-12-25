import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/services/grid_pack.dart';
import '../../state/layout/dash_layout.dart';
import '../../state/navigation/nav_controller.dart';
import '../../state/settings/app_settings.dart';
import '../../core/i18n/i18n.dart';
import 'choice.dart';

/// Định nghĩa một ô thông tin: nội dung dựng theo kích thước hiển thị
/// (số ô lưới rộng × cao) để tự gọn lại khi ô nhỏ.
class DashTileDef {
  const DashTileDef({
    required this.id,
    required this.label,
    required this.icon,
    required this.builder,
    this.minW = 1,
    this.minH = 1,
    this.maxH = 4,
    this.autoH,
    this.trim = 0,
  });

  /// Bớt chiều cao (dp) ngoài chế độ chỉnh, khi ô chiếm trọn bề ngang.
  final double trim;

  final String id;
  final String label;
  final IconData icon;
  final Widget Function(BuildContext context, int w, int h) builder;
  final int minW;
  final int minH;
  final int maxH;

  /// Chiều cao tự động (số hàng) theo nội dung; chỉ áp dụng ngoài chế độ chỉnh.
  final int? autoH;
}

/// Lưới ô thông tin chỉnh được (Hôm nay, Thống kê, Kho, Nhật ký).
///
/// - Điện thoại 2 cột, tablet 4 cột, màn rộng 6 cột; hàng cao cố định.
/// - Nhấn giữ một ô → chế độ chỉnh: kéo thả đổi chỗ, chọn cỡ nhanh
///   (1×1, 2×1, 1×2, 2×2, cả hàng) hoặc kéo tay nắm ở góc, ẩn/hiện ô,
///   "Mặc định", "Xong".
/// - Ngoài chế độ chỉnh: ô tự giãn lấp chỗ trống → lưới kín, bằng đáy.
class DashGrid extends ConsumerStatefulWidget {
  const DashGrid({
    super.key,
    required this.page,
    required this.tiles,
    this.header,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 24),
    this.scrollable = true,
  });

  final DashPageSpec page;
  final List<DashTileDef> tiles;

  /// Nội dung phía trên lưới (không thuộc lưới), vd thẻ "Chưa có dữ liệu".
  final Widget? header;
  final EdgeInsets padding;

  /// false: lưới nằm trong một danh sách cuộn khác (Kho).
  final bool scrollable;

  static const double rowHeight = 112;
  static const double gap = 12;

  static int columnsFor(double width) =>
      width < 600 ? 2 : (width < 1000 ? 4 : 6);

  @override
  ConsumerState<DashGrid> createState() => _DashGridState();
}

class _DashGridState extends ConsumerState<DashGrid> {
  /// Bản nháp khi đang kéo thả / kéo góc (xem trước trực tiếp).
  List<TileConf>? _draft;
  String? _dragging;
  DateTime _lastSwap = DateTime(0);

  // Xếp tự do.
  bool _free = false;
  int _cols = 2;

  /// Ô đang kéo / đổi cỡ: được giữ chỗ trước khi xếp (ô khác trượt xuống).
  String? _prio;
  final _stackKey = GlobalKey();

  // Kéo góc đổi cỡ.
  String? _resizing;
  Offset _resizeDelta = Offset.zero;
  int _resizeStartW = 1, _resizeStartH = 1;

  // Thanh chỉnh bố cục: popup nổi ở đáy màn hình (Overlay).
  OverlayEntry? _bar;
  double _barBottom = 0;
  List<DashTileDef> _barHidden = const [];

  void _syncBar(bool editing) {
    if (!mounted) return;
    if (!editing) {
      _bar?.remove();
      _bar = null;
      return;
    }
    if (_bar == null) {
      _bar = OverlayEntry(builder: (_) => _buildBar());
      Overlay.of(context).insert(_bar!);
    } else {
      _bar!.markNeedsBuild();
    }
  }

  Widget _buildBar() => Positioned(
        left: 12,
        right: 12,
        bottom: _barBottom + 8,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: _EditBar(
              hidden: _barHidden,
              free: _free,
              onFree: _setFree,
              onShow: (id) => _update(id, (t) => t.copyWith(hidden: false)),
              onReset: () {
                _ctrl.reset();
                setState(() => _draft = null);
              },
              onDone: _stopEdit,
            ),
          ),
        ),
      );

  @override
  void dispose() {
    _bar?.remove();
    _bar = null;
    super.dispose();
  }

  DashLayoutController get _ctrl =>
      ref.read(dashLayoutProvider(widget.page).notifier);

  Map<String, DashTileDef> get _defs => {for (final d in widget.tiles) d.id: d};

  int _cw(TileConf t, DashTileDef d) => t.w.clamp(math.min(d.minW, _cols), _cols);
  int _ch(TileConf t, DashTileDef d) => t.h.clamp(d.minH, d.maxH);

  /// Xếp tự do: ghi vị trí đã giải quyết va chạm của mọi ô đang hiện vào
  /// danh sách (để lưu), ô [first] được giữ chỗ trước.
  List<TileConf> _normalize(List<TileConf> list, {String? first, bool? free}) {
    if (!(free ?? _free)) return list;
    final defs = _defs;
    final vis = [
      for (final t in list)
        if (!t.hidden && defs.containsKey(t.id)) t,
    ];
    final r = packFree([
      for (final t in vis)
        FreeSpec(t.id, _cw(t, defs[t.id]!), _ch(t, defs[t.id]!),
            x: t.pos[_cols]?.$1, y: t.pos[_cols]?.$2),
    ], _cols, first: first);
    final m = {for (final p in r.placements) p.id: p};
    return [
      for (final t in list)
        m[t.id] == null
            ? t
            : t.copyWith(pos: {...t.pos, _cols: (m[t.id]!.x, m[t.id]!.y)}),
    ];
  }

  void _setFree(bool v) {
    ref.read(appSettingsProvider.notifier).setFreeLayout(v);
    if (v) _ctrl.save(_normalize(_current(), free: true));
    setState(() => _draft = null);
  }

  /// Đang kéo ô tự do: ô theo ngón tay vào ô lưới gần nhất (xem trước).
  void _freeHover(DragTargetDetails<String> d, double cellW) {
    final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(d.offset);
    final list = _current();
    final t = list.where((t) => t.id == d.data).firstOrNull;
    final def = _defs[d.data];
    if (t == null || def == null) return;
    final w = _cw(t, def);
    final x = (local.dx / (cellW + DashGrid.gap)).round().clamp(0, _cols - w);
    final y = (local.dy / (DashGrid.rowHeight + DashGrid.gap)).round().clamp(0, 60);
    if (t.pos[_cols] == (x, y) && _prio == d.data) return;
    _prio = d.data;
    setState(() => _draft = [
          for (final q in list)
            q.id == d.data ? q.copyWith(pos: {...q.pos, _cols: (x, y)}) : q,
        ]);
  }

  void _startEdit() {
    HapticFeedback.heavyImpact();
    if (_free) _ctrl.save(_normalize(_current()));
    ref.read(layoutEditingProvider.notifier).start(widget.page.key);
  }

  void _stopEdit() {
    setState(() => _draft = null);
    ref.read(layoutEditingProvider.notifier).stop();
  }

  void _commit(List<TileConf> tiles) {
    _ctrl.save(_normalize(tiles, first: _prio));
    _prio = null;
    setState(() => _draft = null);
  }

  List<TileConf> _current() =>
      _draft ?? ref.read(dashLayoutProvider(widget.page));

  void _update(String id, TileConf Function(TileConf) f, {bool commit = true}) {
    final next = [for (final t in _current()) t.id == id ? f(t) : t];
    if (commit) {
      _commit(next);
    } else {
      setState(() => _draft = next);
    }
  }

  /// Kéo [drag] tới chỗ của [target] (xem trước, chưa lưu).
  void _moveOnto(String drag, String target) {
    if (drag == target) return;
    final now = DateTime.now();
    // Chống "nhảy qua lại" khi ô vừa đổi chỗ trượt dưới ngón tay.
    if (now.difference(_lastSwap).inMilliseconds < 280) return;
    final list = [..._current()];
    final from = list.indexWhere((t) => t.id == drag);
    final to = list.indexWhere((t) => t.id == target);
    if (from < 0 || to < 0) return;
    final item = list.removeAt(from);
    list.insert(to, item);
    _lastSwap = now;
    setState(() => _draft = list);
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(dashLayoutProvider(widget.page));
    final free = ref.watch(appSettingsProvider.select((s) => s.freeLayout));
    _free = free;
    final editing = ref.watch(layoutEditingProvider) == widget.page.key;
    final conf = editing ? (_draft ?? saved) : saved;
    final defs = _defs;

    return LayoutBuilder(builder: (context, c) {
      final width = c.maxWidth - widget.padding.horizontal;
      final cols = DashGrid.columnsFor(width);
      final cellW = (width - DashGrid.gap * (cols - 1)) / cols;
      _cols = cols;

      int clampW(TileConf t, DashTileDef d) =>
          t.w.clamp(math.min(d.minW, cols), cols);
      int clampH(TileConf t, DashTileDef d) => t.h.clamp(d.minH, d.maxH);

      final visible = [
        for (final t in conf)
          if (!t.hidden && defs.containsKey(t.id)) t,
      ];
      final packed = free
          ? packFree([
              for (final t in visible)
                FreeSpec(t.id, clampW(t, defs[t.id]!), clampH(t, defs[t.id]!),
                    x: t.pos[cols]?.$1, y: t.pos[cols]?.$2),
            ], cols, first: _prio)
          : packGrid(
              [
                for (final t in visible)
                  GridTileSpec(
                      t.id, clampW(t, defs[t.id]!), clampH(t, defs[t.id]!)),
              ],
              cols,
              fill: false,
            );
      final freeEdit = free && editing;
      // Ô có `trim` (vd. lời chào) thấp hơn lưới; các ô phía dưới kéo lên theo.
      double ownTrim(GridPlacement q) {
        final t = defs[q.id]?.trim ?? 0;
        return (!editing && t > 0 && q.w == cols) ? t : 0;
      }

      double shiftUp(GridPlacement p) => [
            for (final q in packed.placements)
              if (q.id != p.id && p.y >= q.y + q.h) ownTrim(q),
          ].fold(0.0, (a, b) => a + b);
      final shownRows = packed.rows + (freeEdit ? 1 : 0);
      final height = shownRows * DashGrid.rowHeight +
          math.max(0, shownRows - 1) * DashGrid.gap -
          packed.placements.fold<double>(0, (s, q) => s + ownTrim(q));

      double px(int cells, double unit) =>
          cells * unit + (cells - 1) * DashGrid.gap;

      // Tốc độ chuyển động theo Cài đặt › tốc độ hiệu ứng chuyển trang.
      final speed = ref.watch(appSettingsProvider.select((s) => s.pageAnimSpeed));
      final moveDur = Duration(
          milliseconds: (NavController.speeds[speed.clamp(0, 2)].inMilliseconds * 0.7).round());
      final stepMs = (moveDur.inMilliseconds * 0.12).round();
      final sorted = [...packed.placements]
        ..sort((a, b) => a.y != b.y ? a.y.compareTo(b.y) : a.x.compareTo(b.x));
      final order = {for (final (i, q) in sorted.indexed) q.id: i};

      final stackBody = SizedBox(
        key: _stackKey,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (freeEdit)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _CellsPainter(
                      cols: cols,
                      rows: shownRows,
                      cellW: cellW,
                      color: Theme.of(context)
                          .colorScheme
                          .outlineVariant
                          .withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
            for (final p in packed.placements)
              _StaggerPositioned(
                key: ValueKey(p.id),
                duration: _resizing == p.id ? Duration.zero : moveDur,
                // Sắp xếp lại theo thứ tự đọc: ô trước chạy trước, ô sau nối tiếp.
                delay: (editing || _resizing != null)
                    ? Duration.zero
                    : Duration(milliseconds: order[p.id]! * stepMs),
                rect: Rect.fromLTWH(
                  p.x * (cellW + DashGrid.gap),
                  p.y * (DashGrid.rowHeight + DashGrid.gap) - shiftUp(p),
                  px(p.w, cellW),
                  px(p.h, DashGrid.rowHeight) - ownTrim(p),
                ),
                child: editing
                    ? _EditTile(
                        def: defs[p.id]!,
                        conf: conf.firstWhere((t) => t.id == p.id),
                        w: p.w,
                        h: p.h,
                        cols: cols,
                        size: Size(px(p.w, cellW), px(p.h, DashGrid.rowHeight)),
                        dragging: _dragging == p.id,
                        free: free,
                        onDragStart: () => setState(() {
                          _dragging = p.id;
                          _prio = p.id;
                        }),
                        onDragEnd: () {
                          final draft = _draft;
                          _dragging = null;
                          if (draft != null) {
                            _commit(draft);
                          } else {
                            setState(() {});
                          }
                        },
                        onHover: (drag) => _moveOnto(drag, p.id),
                        onSize: (w, h) =>
                            _update(p.id, (t) => t.copyWith(w: w, h: h)),
                        onHide: () => _update(
                            p.id, (t) => t.copyWith(hidden: true)),
                        onResizeStart: () {
                          _prio = p.id;
                          final t = conf.firstWhere((t) => t.id == p.id);
                          _resizing = p.id;
                          _resizeDelta = Offset.zero;
                          _resizeStartW = clampW(t, defs[p.id]!);
                          _resizeStartH = clampH(t, defs[p.id]!);
                        },
                        onResizeUpdate: (delta) {
                          final d = defs[p.id]!;
                          _resizeDelta += delta;
                          final startPxW = px(_resizeStartW, cellW);
                          final startPxH =
                              px(_resizeStartH, DashGrid.rowHeight);
                          final w = ((startPxW + _resizeDelta.dx + DashGrid.gap) /
                                  (cellW + DashGrid.gap))
                              .round()
                              .clamp(math.min(d.minW, cols), cols)
                              .toInt();
                          final h = ((startPxH +
                                      _resizeDelta.dy +
                                      DashGrid.gap) /
                                  (DashGrid.rowHeight + DashGrid.gap))
                              .round()
                              .clamp(d.minH, d.maxH)
                              .toInt();
                          final cur = _current().firstWhere((t) => t.id == p.id);
                          if (cur.w != w || cur.h != h) {
                            HapticFeedback.selectionClick();
                            _update(p.id, (t) => t.copyWith(w: w, h: h),
                                commit: false);
                          }
                        },
                        onResizeEnd: () {
                          _resizing = null;
                          final draft = _draft;
                          if (draft != null) _commit(draft);
                        },
                      )
                    : GestureDetector(
                        onLongPress: _startEdit,
                        child: defs[p.id]!.builder(context, p.w, p.h),
                      ),
              ),
          ],
        ),
      );

      final stack = freeEdit
          ? DragTarget<String>(
              onWillAcceptWithDetails: (_) => true,
              onMove: (d) => _freeHover(d, cellW),
              builder: (context, a, b) => stackBody,
            )
          : stackBody;
      final hidden = [
        for (final t in conf)
          if (t.hidden && defs.containsKey(t.id)) defs[t.id]!,
      ];
      _barHidden = hidden;
      _barBottom = MediaQuery.paddingOf(context).bottom;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncBar(editing));
      final children = <Widget>[
        if (widget.header != null) widget.header!,
        if (visible.isEmpty && !editing)
          _AllHidden(onEdit: _startEdit)
        else
          stack,
      ];

      if (!widget.scrollable) {
        return Padding(
          padding: widget.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced(children),
          ),
        );
      }
      // Chừa đệm đáy cho thanh điều hướng nổi (không che ô cuối).
      return ListView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: widget.padding.copyWith(
            bottom: widget.padding.bottom + MediaQuery.paddingOf(context).bottom),
        children: _spaced(children),
      );
    });
  }

  static List<Widget> _spaced(List<Widget> items) => [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(height: DashGrid.gap),
          items[i],
        ],
      ];
}

/// Khung một ô ở chế độ chỉnh.
class _EditTile extends StatelessWidget {
  const _EditTile({
    required this.def,
    required this.conf,
    required this.w,
    required this.h,
    required this.cols,
    required this.size,
    required this.dragging,
    required this.free,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onHover,
    required this.onSize,
    required this.onHide,
    required this.onResizeStart,
    required this.onResizeUpdate,
    required this.onResizeEnd,
  });

  final DashTileDef def;
  final TileConf conf;
  final int w;
  final int h;
  final int cols;
  final Size size;
  final bool dragging;
  final bool free;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final ValueChanged<String> onHover;
  final void Function(int w, int h) onSize;
  final VoidCallback onHide;
  final VoidCallback onResizeStart;
  final ValueChanged<Offset> onResizeUpdate;
  final VoidCallback onResizeEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final presets = <(int, int, String)>[
      for (final (pw, ph) in const [(1, 1), (2, 1), (1, 2), (2, 2), (2, 3), (2, 4)])
        if (pw <= cols && pw >= math.min(def.minW, cols) &&
            ph >= def.minH && ph <= def.maxH)
          (pw, ph, '$pw×$ph'),
      if (cols > 2)
        for (final ph in const [1, 2, 3, 4])
          if (ph >= def.minH && ph <= def.maxH) (cols, ph, 'Cả hàng × {0}'.trf([ph])),
    ];

    return Stack(
      fit: StackFit.expand,
      children: [
        // Nội dung thật, mờ nhẹ, không bấm được khi đang chỉnh.
        IgnorePointer(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: dragging ? 0.25 : 0.7,
            child: def.builder(context, w, h),
          ),
        ),
        DragTarget<String>(
          // Xếp tự do: ô cha (lưới) nhận và tính ô lưới; ô con không hoán đổi.
          onWillAcceptWithDetails: (d) {
            if (free) return false;
            onHover(d.data);
            return true;
          },
          builder: (context, candidates, rejected) =>
              LongPressDraggable<String>(
            data: def.id,
            delay: const Duration(milliseconds: 150),
            hapticFeedbackOnStart: true,
            onDragStarted: onDragStart,
            onDragEnd: (_) => onDragEnd(),
            feedback: _DragFeedback(def: def, size: size),
            childWhenDragging: const SizedBox.expand(),
            child: CustomPaint(
              painter: _DashedBorder(
                color: candidates.isNotEmpty ? scheme.tertiary : scheme.primary,
                radius: 16,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Positioned(
          left: 6,
          top: 6,
          child: PopupMenuButton<(int, int)>(
            tooltip: 'Đổi cỡ ô'.tr,
            onSelected: (s) => onSize(s.$1, s.$2),
            itemBuilder: (_) => [
              for (final (pw, ph, label) in presets)
                CheckedPopupMenuItem(
                  value: (pw, ph),
                  checked: pw == w && ph == h,
                  child: Text(label),
                ),
            ],
            child: _Pill(
              icon: Icons.aspect_ratio_rounded,
              text: '$w×$h',
              label: def.label,
            ),
          ),
        ),
        Positioned(
          right: 4,
          top: 4,
          child: IconButton.filledTonal(
            tooltip: 'Ẩn ô "{0}"'.trf([def.label]),
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: onHide,
            icon: const Icon(Icons.visibility_off_outlined),
          ),
        ),
        Positioned(
          right: 2,
          bottom: 2,
          child: _ResizeHandle(
            onStart: onResizeStart,
            onUpdate: onResizeUpdate,
            onEnd: onResizeEnd,
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.text, required this.label});

  final IconData icon;
  final String text;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: scheme.onPrimary),
          const SizedBox(width: 6),
          Text(text,
              style: TextStyle(
                  color: scheme.onPrimary, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Tay nắm góc dưới-phải. Thắng ngay cuộc tranh cử chỉ (không để danh sách
/// cuộn hay trang trượt "cướp" khi kéo).
class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
  });

  final VoidCallback onStart;
  final ValueChanged<Offset> onUpdate;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Kéo để đổi cỡ'.tr,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _EagerPan: GestureRecognizerFactoryWithHandlers<_EagerPan>(
            _EagerPan.new,
            (r) => r
              ..onStart = ((_) => onStart())
              ..onUpdate = ((d) => onUpdate(d.delta))
              ..onEnd = ((_) => onEnd())
              ..onCancel = onEnd,
          ),
        },
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.open_in_full_rounded,
                  size: 16, color: scheme.onPrimary),
            ),
          ),
        ),
      ),
    );
  }
}

class _EagerPan extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _DragFeedback extends StatelessWidget {
  const _DragFeedback({required this.def, required this.size});

  final DashTileDef def;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.fromSize(
      size: size,
      child: Material(
        elevation: 8,
        color: scheme.primaryContainer.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(16),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(def.icon, color: scheme.onPrimaryContainer),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  def.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thanh trên cùng khi chỉnh bố cục: hướng dẫn, Mặc định, Xong, ô đang ẩn.
class _EditBar extends StatelessWidget {
  const _EditBar({
    required this.free,
    required this.onFree,
    required this.hidden,
    required this.onShow,
    required this.onReset,
    required this.onDone,
  });

  final bool free;
  final ValueChanged<bool> onFree;
  final List<DashTileDef> hidden;
  final ValueChanged<String> onShow;
  final VoidCallback onReset;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final on = scheme.onSecondaryContainer;
    // Thanh nhỏ gọn một hàng (không che ô nằm giữa màn hình).
    return Material(
      elevation: 8,
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.dashboard_customize_outlined, size: 18, color: on),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Chỉnh bố cục'.tr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: on)),
                ),
                ChoiceTray(
                  child: FilterChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text('Tự do'.tr),
                    selected: free,
                    onSelected: onFree,
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 32)),
                  onPressed: onReset,
                  child: Text('Mặc định'.tr),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 32)),
                  onPressed: onDone,
                  child: const Text('Xong'),
                ),
              ],
            ),
            if (hidden.isNotEmpty)
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  primary: false,
                  children: [
                    for (final d in hidden)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar:
                              const Icon(Icons.visibility_outlined, size: 16),
                          label: Text('Hiện "{0}"'.trf([d.label])),
                          onPressed: () => onShow(d.id),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
class _AllHidden extends StatelessWidget {
  const _AllHidden({required this.onEdit});

  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.visibility_off_outlined),
        title: Text('Đã ẩn hết các ô'.tr),
        trailing: TextButton(
          onPressed: onEdit,
          child: Text('Chỉnh bố cục'.tr),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1), Radius.circular(radius)));
    for (final PathMetric m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 8, m.length)), paint);
        d += 14;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}

/// Khung thẻ chung cho nội dung ô: tiêu đề 1 dòng + phần thân co giãn.
class DashCard extends StatelessWidget {
  const DashCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.onTrailingTap,
    this.color,
    this.dense = false,
    this.action,
  });

  /// Nút nhỏ ở góc trên phải (đổi biểu đồ…).
  final Widget? action;

  /// Ô thấp (1 hàng): lề và khoảng cách tiêu đề gọn hơn.
  final bool dense;

  final String title;
  final String? trailing;
  final VoidCallback? onTrailingTap;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final body = Padding(
        padding: dense
            ? const EdgeInsets.fromLTRB(12, 8, 12, 8)
            : const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (trailing != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onTrailingTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Text(
                        trailing!,
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: onTrailingTap != null
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: onTrailingTap != null
                              ? FontWeight.w700
                              : null,
                        ),
                      ),
                    ),
                  ),
                if (action != null) const SizedBox(width: 32),
              ],
            ),
            SizedBox(height: dense ? 2 : 8),
            Expanded(child: child),
          ],
        ),
      );
    return Card(
      color: color,
      child: action == null
          ? body
          : Stack(fit: StackFit.expand, children: [
              body,
              Positioned(top: 3, right: 4, child: action!),
            ]),
    );
  }
}

/// Ô số liệu nhỏ: nhãn + giá trị lớn (co chữ cho vừa ô 1×1).
class DashStat extends StatelessWidget {
  const DashStat({
    super.key,
    required this.title,
    required this.value,
    this.caption,
    this.color,
    this.onTap,
  });

  final String title;
  final String value;
  final String? caption;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              if (caption != null)
                Text(
                  caption!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hiện bao nhiêu dòng vừa ô (không cuộn lồng trong ô, không tràn).
class DashFitList extends StatelessWidget {
  const DashFitList({super.key,
    required this.itemExtent,
    required this.children,
    this.gap = 8,
  });

  final double itemExtent;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final fit = ((c.maxHeight + gap) / (itemExtent + gap)).floor();
      final n = fit.clamp(0, children.length);
      return ClipRect(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < n; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
                child: SizedBox(height: itemExtent, child: children[i]),
              ),
          ],
        ),
      );
    });
  }
}

/// Vị trí / cỡ ô chuyển động mượt tới đích sau một khoảng trễ (xếp lần lượt).
class _StaggerPositioned extends StatefulWidget {
  const _StaggerPositioned({
    super.key,
    required this.rect,
    required this.delay,
    required this.duration,
    required this.child,
  });

  final Rect rect;
  final Duration delay;
  final Duration duration;
  final Widget child;

  @override
  State<_StaggerPositioned> createState() => _StaggerPositionedState();
}

class _StaggerPositionedState extends State<_StaggerPositioned> {
  late Rect _shown = widget.rect;
  Timer? _timer;

  @override
  void didUpdateWidget(_StaggerPositioned old) {
    super.didUpdateWidget(old);
    if (old.rect == widget.rect) return;
    _timer?.cancel();
    if (widget.delay == Duration.zero) {
      _shown = widget.rect;
    } else {
      _timer = Timer(widget.delay, () {
        if (mounted) setState(() => _shown = widget.rect);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedPositioned(
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        left: _shown.left,
        top: _shown.top,
        width: _shown.width,
        height: _shown.height,
        child: widget.child,
      );
}

/// Vẽ khung các ô lưới trống khi chỉnh bố cục ở chế độ xếp tự do.
class _CellsPainter extends CustomPainter {
  _CellsPainter({
    required this.cols,
    required this.rows,
    required this.cellW,
    required this.color,
  });

  final int cols;
  final int rows;
  final double cellW;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final rect = Rect.fromLTWH(
          c * (cellW + DashGrid.gap),
          r * (DashGrid.rowHeight + DashGrid.gap),
          cellW,
          DashGrid.rowHeight,
        );
        canvas.drawRRect(
            RRect.fromRectAndRadius(rect.deflate(0.5), const Radius.circular(14)),
            paint);
      }
    }
  }

  @override
  bool shouldRepaint(_CellsPainter old) =>
      old.cols != cols ||
      old.rows != rows ||
      old.cellW != cellW ||
      old.color != color;
}