import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../state/data_providers.dart';
import '../../../state/layout/dash_layout.dart' show layoutEditingProvider;
import '../../../state/layout/overview_layout.dart';
import '../../../state/navigation/app_tab.dart';
import '../../../state/navigation/nav_controller.dart';
import '../../../state/settings/app_settings.dart';
import '../../../state/sync_state.dart';
import '../../details/master_detail.dart';
import '../../forms/form_kit.dart' show showToast;
import 'overview_empty.dart';
import 'overview_kit.dart';
import 'overview_widgets.dart';
import '../../widgets/app_popups.dart';
import '../../../core/layout/breakpoints.dart';

/// Tổng quan: các widget xếp như màn hình chính iPhone, nhiều màn hình vuốt
/// ngang, giữ lâu để chỉnh + kéo thả trong một lần chạm.
class OverviewPage extends ConsumerStatefulWidget {
  const OverviewPage({super.key});

  @override
  ConsumerState<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<OverviewPage> {
  final _pc = PageController();
  final _areaKey = GlobalKey();
  final _scrolls = <ScrollController>[];
  final _stackKeys = <GlobalKey>[];
  final _content = <String, Widget>{};
  final _finger = ValueNotifier<Offset>(Offset.zero);

  int _page = 0;
  double _w = 360;
  int _cols = 1;

  /// Chiều cao vùng lưới (màn lớn), tính lại mỗi lần dựng.
  double _areaH = 600;

  /// Vùng an toàn dưới cùng (thanh vuốt của máy), thanh điều hướng cũng chừa.
  double _safe = 0;

  /// Lề dưới bằng lề dưới của thanh điều hướng → đáy lưới ngang đáy thanh.
  static const _gridTop = 10.0;
  static const _gridBottom = 18.0;

  /// Khung các widget của một màn; màn lớn: lưới cao đúng bằng thanh điều hướng.
  List<Rect> _rects(List<OvItem> items, {required bool fill}) {
    if (!_merged) return ovPack(items, _w);
    final g = ovGrid(items, _cols, fill: fill);
    final h = ovRowHeight(g.rows, _areaH - _gridTop - _gridBottom - _safe);
    return ovGridRects(g.slots, _w, _cols, h);
  }

  /// Lưới dài hơn thanh điều hướng (phải cuộn): vùng cuộn cắt đúng đáy thanh;
  /// vừa khít thì chừa thêm 8 px cho bóng đổ của hàng cuối.
  double _tail(OvLayoutState st, bool editing) {
    if (!_merged) return 0;
    final items = _view(st).first;
    final avail = _areaH - _gridTop - _gridBottom - _safe;
    final total = ovTotalHeight(_rects(items, fill: !editing));
    return total > avail + 1 ? 0 : 10;
  }

  /// Màn lớn: mọi màn hình gộp thành một trang nhiều cột, cuộn dọc.
  bool _merged = false;

  List<List<OvItem>> _view(OvLayoutState st) =>
      _merged ? [st.pages.expand((p) => p).toList()] : st.pages;
  bool _saved = false;

  String? _dragId;
  Offset _grab = Offset.zero;
  Size _dragSize = Size.zero;
  Widget? _dragChild;
  Timer? _tick;
  DateTime? _edgeSince;
  DateTime _lastMove = DateTime(2000);

  ScrollController _sc(int i) {
    while (_scrolls.length <= i) {
      _scrolls.add(ScrollController());
      _stackKeys.add(GlobalKey());
    }
    return _scrolls[i];
  }

  Widget _contentOf(String id, OvSize size) =>
      _content.putIfAbsent('$id/${size.name}', () => OvContent(id, size));

  @override
  void initState() {
    super.initState();
    ref.read(ovEditHandlersProvider)
      ..addWidget = _addWidgetSheet
      ..done = _done;
    _showDots();
  }

  /// Cụm chấm vị trí: hiện khi lướt, dừng 1 giây thì mờ đi.
  final _dots = ValueNotifier<bool>(true);
  Timer? _dotsTimer;

  void _showDots({bool hold = false}) {
    _dotsTimer?.cancel();
    _dots.value = true;
    if (!hold) {
      _dotsTimer = Timer(const Duration(seconds: 1), () => _dots.value = false);
    }
  }

  /// Trang đã dừng: tính giờ ẩn một lần cho mỗi lượt lướt.
  bool _resting = false;
  void _rest() {
    if (_resting) return;
    _resting = true;
    _showDots();
  }

  /// Kéo tiếp ở trang cuối: chuyển phần kéo thừa cho khung trang chính để sang
  /// Nhật ký, trang đi theo ngón tay như vuốt giữa các trang khác.
  Drag? _outer;

  bool _onPages(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.horizontal) return false;
    // Tín hiệu đổi hướng còn tới sau khi đã dừng: bỏ qua, không thì chấm hiện lại.
    if (n is UserScrollNotification) return false;
    if (n is ScrollEndNotification) {
      _rest();
      _outer?.end(n.dragDetails ?? DragEndDetails(primaryVelocity: 0));
      _outer = null;
      return false;
    }
    // Trang trôi về chỗ gần như đứng yên thì tính giờ luôn, không đợi lò xo tắt hẳn.
    final still = n is ScrollUpdateNotification &&
        n.dragDetails == null &&
        (n.scrollDelta ?? 0).abs() < 0.5;
    if (still) {
      _rest();
    } else {
      _resting = false;
      _showDots(hold: true);
    }
    if (n is OverscrollNotification &&
        n.dragDetails != null &&
        n.overscroll > 0 &&
        !ref.read(ovEditingProvider) &&
        ref.read(appSettingsProvider).swipeBetweenPages) {
      final d = n.dragDetails!;
      final pc = ref.read(navControllerProvider).pageController;
      if (!pc.hasClients) return false;
      _outer ??= pc.position.drag(
          DragStartDetails(globalPosition: d.globalPosition),
          () => _outer = null);
      _outer?.update(d);
    } else if (n is ScrollUpdateNotification &&
        n.dragDetails != null &&
        _outer != null) {
      // Đổi ý kéo ngược lại: trả khung chính về trước, trang cuối đứng yên.
      _outer?.update(n.dragDetails!);
      n.metrics is ScrollPosition
          ? (n.metrics as ScrollPosition)
              .correctPixels(n.metrics.maxScrollExtent)
          : _pc.position.correctPixels(_pc.position.maxScrollExtent);
    }
    return false;
  }

  @override
  void dispose() {
    _dotsTimer?.cancel();
    _dots.dispose();
    _tick?.cancel();
    _pc.dispose();
    for (final s in _scrolls) {
      s.dispose();
    }
    _finger.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- Chế độ chỉnh

  void _enterEdit() {
    if (ref.read(ovEditingProvider)) return;
    ref.read(ovLayoutProvider.notifier).begin();
    ref.read(layoutEditingProvider.notifier).start(kOverviewKey);
  }

  void _done() {
    _saved = true;
    ref.read(ovLayoutProvider.notifier).commit();
    ref.read(layoutEditingProvider.notifier).stop();
    final n = _view(ref.read(ovLayoutProvider)).length;
    if (_page >= n) _page = n - 1;
  }

  void _onEditingChanged(String? a, String? b) {
    if (a == kOverviewKey && b != kOverviewKey) {
      _endDrag();
      if (_saved) {
        _saved = false;
      } else {
        ref.read(ovLayoutProvider.notifier).revert();
      }
      final n = _view(ref.read(ovLayoutProvider)).length;
      if (_page >= n) {
        _page = n - 1;
        if (_pc.hasClients) _pc.jumpToPage(_page);
      }
      setState(() {});
    }
  }

  // ------------------------------------------------------------------ Kéo thả

  void _startDrag(String id, OvSize size, RenderBox rb, Offset finger) {
    _enterEdit();
    HapticFeedback.mediumImpact();
    final topLeft = rb.localToGlobal(Offset.zero);
    _dragId = id;
    _grab = finger - topLeft;
    _dragSize = rb.size;
    _dragChild = _DragShell(child: _dragContent(id, size));
    _finger.value = finger;
    _edgeSince = null;
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
    setState(() {});
  }

  void _moveDrag(Offset finger) {
    if (_dragId == null) return;
    _finger.value = finger;
  }

  void _endDrag() {
    _tick?.cancel();
    _tick = null;
    if (_dragId == null) return;
    final id = _dragId!;
    _dragId = null;
    _dragChild = null;
    final n = ref.read(ovLayoutProvider.notifier);
    n.pruneEmpty();
    final pages = _view(ref.read(ovLayoutProvider));
    var at = pages.indexWhere((p) => p.any((e) => e.id == id));
    if (at < 0) at = math.min(_page, pages.length - 1);
    if (at != _page) {
      _page = at;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pc.hasClients) _pc.jumpToPage(at);
      });
    }
    setState(() {});
  }

  void _onTick() {
    final id = _dragId;
    final area = _areaKey.currentContext?.findRenderObject() as RenderBox?;
    if (id == null || area == null || !area.hasSize) return;
    final g = _finger.value;
    final local = area.globalToLocal(g);
    final h = area.size.height;
    final w = area.size.width;
    // Kéo sát mép trên/dưới: tự cuộn trang.
    final sc = _sc(_page);
    if (sc.hasClients) {
      final pos = sc.position;
      if (local.dy < 70 && pos.pixels > 0) {
        sc.jumpTo(math.max(0, pos.pixels - 10));
      } else if (local.dy > h - 110 && pos.pixels < pos.maxScrollExtent) {
        sc.jumpTo(math.min(pos.maxScrollExtent, pos.pixels + 10));
      }
    }
    // Giữ sát mép trái/phải: sang màn hình bên cạnh.
    final dir = local.dx < 26 ? -1 : (local.dx > w - 26 ? 1 : 0);
    final now = DateTime.now();
    if (dir == 0 || _merged) {
      _edgeSince = null;
    } else {
      _edgeSince ??= now;
      if (now.difference(_edgeSince!) > const Duration(milliseconds: 600)) {
        _edgeSince = now;
        _switchPage(dir, id);
        return;
      }
    }
    _reorderAt(g, id);
  }

  void _switchPage(int dir, String id) {
    if (_merged) return;
    final n = ref.read(ovLayoutProvider.notifier);
    var to = _page + dir;
    if (to < 0) return;
    final count = ref.read(ovLayoutProvider).pages.length;
    if (to >= count) to = n.addPage();
    n.move(id, to);
    _page = to;
    if (_pc.hasClients) {
      _pc.animateToPage(to,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic);
    }
    setState(() {});
  }

  void _reorderAt(Offset g, String id) {
    final now = DateTime.now();
    if (now.difference(_lastMove) < const Duration(milliseconds: 170)) return;
    _sc(_page);
    final rb =
        _stackKeys[_page].currentContext?.findRenderObject() as RenderBox?;
    if (rb == null || !rb.hasSize) return;
    final local = rb.globalToLocal(g);
    final st = ref.read(ovLayoutProvider);
    final pages = _view(st);
    if (_page >= pages.length) return;
    final items = pages[_page];
    final rects = _rects(items, fill: false);
    final cur = items.indexWhere((e) => e.id == id);
    int? target;
    for (var i = 0; i < rects.length; i++) {
      if (i != cur && rects[i].contains(local)) target = i;
    }
    final n = ref.read(ovLayoutProvider.notifier);
    if (target != null) {
      // Trang gộp: đổi về màn và vị trí thật của widget đang nằm ở ô đó.
      final to = items[target].id;
      final page = st.pages.indexWhere((p) => p.any((e) => e.id == to));
      n.move(id, page, st.pages[page].indexWhere((e) => e.id == to));
      _lastMove = now;
    } else if (cur < 0 && (items.isEmpty || local.dy > ovTotalHeight(rects))) {
      n.move(id, _page);
      _lastMove = now;
    }
  }

  // ----------------------------------------------------------------- Giao diện

  Future<void> _pullRefresh() async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(syncServiceProvider.notifier);
    if (!(await svc.config()).ready) {
      showToast(
          messenger, 'Chưa kết nối Google Sheets (Cài đặt › Kết nối).'.tr);
      return;
    }
    final r = await svc.syncNow();
    if (!r.ok) showToast(messenger, r.summary);
  }

  void _addWidgetSheet() {
    showAppSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => Consumer(builder: (ctx, ref, _) {
        final hidden = ref.watch(ovLayoutProvider).hidden;
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text('Thêm widget'.tr,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (hidden.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('Đã hiện đủ widget.'.tr)),
              ),
            for (final id in hidden)
              ListTile(
                leading: Icon(ovMeta[id]!.$2),
                title: Text(ovMeta[id]!.$1.tr),
                trailing: const Icon(Icons.add_circle_outline),
                onTap: () {
                  ref.read(ovLayoutProvider.notifier).show(
                      id,
                      _merged
                          ? ref.read(ovLayoutProvider).pages.length - 1
                          : _page);
                  if (hidden.length == 1) Navigator.of(ctx).pop();
                },
              ),
          ],
        );
      }),
    );
  }

  void _addScreen() {
    final i = ref.read(ovLayoutProvider.notifier).addPage();
    _page = i;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pc.hasClients) {
        _pc.animateToPage(i,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic);
      }
    });
  }

  /// Hàng nút chỉ hiện khi đang chỉnh (vào chế độ chỉnh bằng cách bấm giữ).
  Widget _editBar(bool editing) {
    Widget chip(IconData i, String t, VoidCallback f, {bool filled = false}) =>
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: (filled ? FilledButton.icon : OutlinedButton.icon)(
            style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 12))),
            onPressed: f,
            icon: Icon(i, size: 16),
            label: Text(t),
          ),
        );
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      alignment: Alignment.topCenter,
      child: editing
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(children: [
                        chip(Icons.add, 'Thêm widget'.tr, _addWidgetSheet),
                        if (!_merged)
                          chip(Icons.splitscreen_outlined, 'Thêm màn hình'.tr,
                            _addScreen),
                      ]),
                    ),
                  ),
                  chip(Icons.check, 'Xong'.tr, _done, filled: true),
                ],
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  /// Màn lớn: ô Vừa giãn thành hai hàng thì hiện nội dung cỡ Lớn; ô thấp hơn cỡ
  /// gốc thì thu nhỏ đều nội dung (không tràn), cao hơn thì phóng to vừa bề ngang.
  Widget _wideContent(OvItem it, Rect r, {bool cached = true}) {
    final size = it.size == OvSize.m && r.height >= 300 ? OvSize.l : it.size;
    final minW = switch (size) {
      OvSize.s => 150.0,
      OvSize.m => 300.0,
      OvSize.l => 330.0,
    };
    final tall = r.height / ovHeight(size);
    final scale = tall <= 1
        ? tall
        : math.max(1.0, math.min(1.4, math.min(tall, r.width / minW)));
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox(
        width: r.width / scale,
        height: r.height / scale,
        child: cached ? _contentOf(it.id, size) : OvContent(it.id, size),
      ),
    );
  }

  /// Bản nổi theo ngón tay: cùng tỉ lệ với ô đang kéo.
  Widget _dragContent(String id, OvSize size) => _merged
      ? _wideContent(OvItem(id, size), Offset.zero & _dragSize, cached: false)
      : OvContent(id, size);

  Widget _tile(OvItem it, Rect r, bool editing) {
    final dragged = _dragId == it.id;
    // Chỉ trượt vị trí; đổi cỡ thì đổi ngay (nội dung luôn đúng khung).
    return Positioned(
      key: ValueKey(it.id),
      left: 0,
      top: 0,
      width: r.width,
      height: r.height,
      child: TweenAnimationBuilder<Offset>(
        tween: Tween<Offset>(end: Offset(r.left, r.top)),
        duration: dragged ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (context, o, child) =>
            Transform.translate(offset: o, child: child),
        child: _Tile(
          item: it,
          editing: editing,
          dragged: dragged,
          content: _merged ? _wideContent(it, r) : _contentOf(it.id, it.size),
          onStart: _startDrag,
          onMove: _moveDrag,
          onEnd: _endDrag,
        ),
      ),
    );
  }

  Widget _screen(int p, OvLayoutState st, bool editing) {
    final items = _view(st)[p];
    final rects = _rects(items, fill: !editing);
    final bottom = _merged
        ? _tail(st, editing)
        : MediaQuery.paddingOf(context).bottom + (_view(st).length > 1 || editing ? 44 : 16);
    final sc = _sc(p);
    return RefreshIndicator(
      onRefresh: _pullRefresh,
      displacement: 48,
      notificationPredicate: (n) => n.depth == 0 && !editing,
      // Không dùng SingleChildScrollView: loại đó tự ép vị trí về cuối trang mới
      // khi thanh ẩn làm trang co lại (giật dưới ngón tay ở trang ngắn).
      child: CustomScrollView(
        controller: sc,
        physics: _dragId != null
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
        padding: EdgeInsets.fromLTRB(16, _gridTop, 16, bottom),
        sliver: SliverToBoxAdapter(child: Center(
          child: SizedBox(
            width: _w,
            height: math.max(ovTotalHeight(rects), editing ? 200 : 0),
            child: Stack(
              key: _stackKeys[p],
              clipBehavior: Clip.none,
              children: [
                if (items.isEmpty)
                  Positioned.fill(
                    child: OvEmpty(editing
                        ? 'Màn hình trống. Kéo widget vào đây hoặc bấm Thêm widget.'
                            .tr
                        : 'Chưa có widget nào.'.tr),
                  ),
                for (var i = 0; i < items.length; i++)
                  _tile(items[i], rects[i], editing),
              ],
            ),
          ),
        )),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(layoutEditingProvider, _onEditingChanged);
    final st = ref.watch(ovLayoutProvider);
    final editing = ref.watch(ovEditingProvider);
    final scheme = Theme.of(context).colorScheme;
    final merged = Breakpoints.isWide(MediaQuery.sizeOf(context));
    if (merged != _merged) {
      _merged = merged;
      _page = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pc.hasClients) _pc.jumpToPage(0);
      });
    }
    final count = _view(st).length;
    final empty = ref.watch(shiftsStreamProvider).hasValue &&
        ref.watch(stockItemsStreamProvider).hasValue &&
        ref.watch(shiftsProvider).isEmpty &&
        ref.watch(stockItemsProvider).isEmpty;
    for (var i = 0; i < count; i++) {
      _sc(i);
    }
    if (_page >= count) _page = count - 1;

    final master = LayoutBuilder(builder: (context, c) {
      // Khung hình đầu lúc mở app trên Android có bề rộng 0: chưa dựng lưới.
      if (c.maxWidth <= 32) return const SizedBox.shrink();
      _cols = _merged ? ovColumns(c.maxWidth) : 1;
      _w = _cols > 1 ? c.maxWidth - 32 : math.min(c.maxWidth - 32, 720.0);
      return Column(
        children: [
          // Màn lớn: Thêm widget và Xong nằm trên thanh điều hướng.
          if (!_merged ||
              Breakpoints.isDual(MediaQuery.sizeOf(context)) ||
              Breakpoints.isPortraitWide(MediaQuery.sizeOf(context)))
            _editBar(editing),
          if (empty) const OvEmptyDataCard(),
          Expanded(
            child: LayoutBuilder(builder: (context, area) {
              _areaH = area.maxHeight;
              _safe = MediaQuery.viewPaddingOf(context).bottom;
              return Stack(
              key: _areaKey,
              children: [
                Padding(
                  // Màn lớn: trang cuộn dừng ngang đáy thanh điều hướng.
                  padding: EdgeInsets.only(bottom: _merged
                          ? _gridBottom - _tail(st, editing) + _safe
                          : 0),
                  child: NotificationListener<ScrollNotification>(
                  onNotification: _onPages,
                  child: PageView.builder(
                  controller: _pc,
                  itemCount: count,
                  physics: _dragId != null
                      ? const NeverScrollableScrollPhysics()
                      : const PageScrollPhysics(
                          parent: ClampingScrollPhysics()),
                  onPageChanged: (i) => setState(() => _page = i),
                  itemBuilder: (context, p) => _screen(p, st, editing),
                  ),
                  ),
                ),
                if (_dragChild != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ValueListenableBuilder<Offset>(
                        valueListenable: _finger,
                        child: _dragChild,
                        builder: (context, g, child) {
                          final rb = _areaKey.currentContext?.findRenderObject()
                              as RenderBox?;
                          final local = rb != null && rb.hasSize
                              ? rb.globalToLocal(g) - _grab
                              : Offset.zero;
                          return Align(
                            alignment: Alignment.topLeft,
                            child: Transform.translate(
                              offset: local,
                              child: SizedBox(
                                  width: _dragSize.width,
                                  height: _dragSize.height,
                                  child: child),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                if (!_merged)
                  Positioned(
                  left: 0,
                  right: 0,
                  bottom: MediaQuery.paddingOf(context).bottom + 10,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (count > 1 || editing)
                        IgnorePointer(
                          child: Center(
                            child: ValueListenableBuilder<bool>(
                            valueListenable: _dots,
                            builder: (context, on, child) => AnimatedOpacity(
                              opacity: on || editing ? 1 : 0,
                              duration: const Duration(milliseconds: 300),
                              child: child,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 5),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHigh
                                    .withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (var i = 0; i < count; i++)
                                      AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 200),
                                        margin: const EdgeInsets.symmetric(
                                            horizontal: 3),
                                        width: i == _page ? 16 : 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: i == _page
                                              ? scheme.primary
                                              : scheme.outlineVariant,
                                          borderRadius:
                                              BorderRadius.circular(3),
                                        ),
                                      ),
                                  ]),
                            ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
            }),
          ),
        ],
      );
    });

    return MasterDetail(
      tab: AppTab.today,
      reservePane: false,
      snapMaster: true,
      master: master,
    );
  }
}

/// Khung nổi (đổ bóng, phóng nhẹ) của widget đang được kéo.
class _DragShell extends StatelessWidget {
  const _DragShell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: 1.04,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(
                color: Color(0x55000000),
                blurRadius: 24,
                offset: Offset(0, 10)),
          ],
        ),
        child: child,
      ),
    );
  }
}

/// Một ô widget: nội dung + lớp chỉnh sửa (nút trừ, 3 nút cỡ). Cấu trúc cây
/// không đổi khi vào/ra chế độ chỉnh nên nội dung không bị dựng lại.
class _Tile extends ConsumerWidget {
  const _Tile({
    required this.item,
    required this.editing,
    required this.dragged,
    required this.content,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
  });

  final OvItem item;
  final bool editing;
  final bool dragged;
  final Widget content;
  final void Function(String id, OvSize size, RenderBox rb, Offset finger)
      onStart;
  final void Function(Offset finger) onMove;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final n = ref.read(ovLayoutProvider.notifier);
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
              duration: const Duration(milliseconds: 380)),
          (r) {
            r.onLongPressStart = (d) {
              final rb = context.findRenderObject() as RenderBox?;
              if (rb != null) onStart(item.id, item.size, rb, d.globalPosition);
            };
            r.onLongPressMoveUpdate = (d) => onMove(d.globalPosition);
            r.onLongPressEnd = (_) => onEnd();
            r.onLongPressCancel = onEnd;
          },
        ),
      },
      child: AnimatedScale(
        scale: editing && !dragged ? 0.975 : 1,
        duration: const Duration(milliseconds: 180),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: dragged ? 0.25 : 1,
                duration: const Duration(milliseconds: 150),
                child: IgnorePointer(ignoring: editing, child: content),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !editing || dragged,
                child: AnimatedOpacity(
                  opacity: editing && !dragged ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.45),
                                width: 1.2),
                            color: scheme.surface.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      Positioned(
                        top: -6,
                        left: -6,
                        child: GestureDetector(
                          onTap: () => n.hide(item.id),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: scheme.error,
                              shape: BoxShape.circle,
                              border:
                                  Border.all(color: scheme.surface, width: 2),
                            ),
                            child: Icon(Icons.remove,
                                size: 16, color: scheme.onError),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 8,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final s in OvSize.values)
                              Flexible(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 2),
                                  child: Tooltip(
                                    message: s.label,
                                    child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () => n.resize(item.id, s),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 150),
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 6),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: item.size == s
                                            ? scheme.primary
                                            : scheme.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: _SizeGlyph(
                                        s,
                                        color: item.size == s
                                            ? scheme.onPrimary
                                            : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Biểu tượng cỡ widget, vẽ đúng tỉ lệ ô: Nhỏ (vuông nhỏ), Vừa (ngang, thấp),
/// Lớn (ngang, cao).
class _SizeGlyph extends StatelessWidget {
  const _SizeGlyph(this.size, {required this.color});

  final OvSize size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final (w, h) = switch (size) {
      OvSize.s => (11.0, 11.0),
      OvSize.m => (22.0, 11.0),
      OvSize.l => (22.0, 18.0),
    };
    return SizedBox(
      height: 18,
      child: Center(
        widthFactor: 1,
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            border: Border.all(color: color, width: 1.8),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }
}
