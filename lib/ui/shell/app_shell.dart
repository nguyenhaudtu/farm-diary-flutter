import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../widgets/sync_dot.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/vn_format.dart';
import '../../core/layout/breakpoints.dart';
import '../../state/daily_maintenance.dart';
import '../../state/day_reminder_scheduler.dart';
import '../../state/sync_state.dart';
import '../../state/work_type_config.dart';
import '../../state/weather_state.dart';
import '../../state/layout/dash_layout.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/back_handlers.dart';
import '../../state/navigation/bars_visibility.dart';
import '../../state/navigation/detail_state.dart';
import '../../state/navigation/nav_controller.dart';
import '../../state/settings/app_settings.dart';
import '../pages/diary/diary_page.dart';
import '../pages/inventory/inventory_page.dart';
import '../pages/stats/stats_page.dart';
import '../pages/overview/overview_page.dart';
import '../widgets/auto_hide_bar.dart';
import '../widgets/keep_alive_page.dart';
import 'pill_nav_bar.dart';
import 'quick_add.dart';
import 'shell_tools.dart';
import 'side_rail.dart';
import '../../core/i18n/i18n.dart';

/// Khung app: Header + 5 trang (PageView) + thanh pill / cột trái.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// Giữ nguyên PageView (và mọi trang bên trong) khi bố cục đổi giữa
  /// điện thoại ↔ màn rộng (xoay máy, kéo cửa sổ).
  final GlobalKey _pagesKey = GlobalKey(debugLabel: 'shell-pages');

  @override
  void initState() {
    super.initState();
    // Chốt 23h + hoàn kho ca dự kiến: chạy nền, không chặn khung hình đầu.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(dailyMaintenanceProvider).start();
      ref.read(syncServiceProvider.notifier).start();
      ref.read(weatherControllerProvider.notifier).start();
      ref.read(dayReminderSchedulerProvider).start();
    });
    // Chuyển tab → thoát chế độ chỉnh bố cục của trang cũ, hiện lại thanh.
    _nav = ref.read(navControllerProvider)
      ..currentIndex.addListener(_onTabChanged)
      ..onReselect = _onReselect;
  }

  late final NavController _nav;
  Timer? _navSync;
  bool _immersive = false;

  /// Thanh lọc đang hiện (thu gọn khi cuộn xuống); các thanh lọc trong trang nghe.
  late final ValueNotifier<bool> _barsVisible = ref.read(barsVisibleProvider);
  late final ValueNotifier<bool> _tapHidden = ref.read(barsTapHiddenProvider);

  /// Bấm lại nút điều hướng của trang đang xem: các thanh đang ẩn (do bấm hay do
  /// cuộn) thì hiện lại, đang hiện thì ẩn.
  void _onReselect() {
    // Đang chỉnh Tổng quan: nút Xong nằm trên thanh công cụ.
    if (ref.read(layoutEditingProvider) != null) return;
    if (_tapHidden.value || !_barsVisible.value) {
      _tapHidden.value = false;
      _showBars();
    } else {
      _hiddenAt = DateTime.now();
      _tapHidden.value = true;
    }
    _syncTopShown();
  }

  /// Đã cuộn tới cuối trang (hiện nút lên đầu trang) + vị trí cuộn đang xem.
  final ValueNotifier<bool> _atEnd = ValueNotifier(false);
  ScrollPosition? _scrollPos;
  bool _barLogic = false;

  /// Quãng cuộn cộng dồn theo một chiều (lọc rung tay).
  double _scrollRun = 0;
  bool _scrollDown = false;
  // docs/01 mục 2: cuộn xuống > 8 px thì ẩn; cuộn lên ≥ 70 px thì hiện.
  static const double _hideAfter = 8;
  static const double _showAfter = 70;

  DateTime? _lastBackAtRoot;

  void _onTabChanged() {
    if (ref.read(layoutEditingProvider) != null) {
      ref.read(layoutEditingProvider.notifier).stop();
    }
    // Ẩn thanh bằng nút điều hướng áp cho mọi trang: sang trang khác vẫn giữ.
    _hold = null;
    _barsVisible.value = true;
    _atEnd.value = false;
    // Khung chi tiết mỗi trang được nhớ: quay lại vẫn còn mở.
    _syncTopShown();
    // Đồng bộ ngầm sau khi trang trượt xong (tránh giật lúc chuyển).
    _navSync?.cancel();
    _navSync = Timer(const Duration(milliseconds: 600), () {
      if (mounted) ref.read(syncServiceProvider.notifier).syncOnNavigate();
    });
  }

  @override
  void dispose() {
    _nav.currentIndex.removeListener(_onTabChanged);
    _nav.onReselect = null;
    _navSync?.cancel();
    super.dispose();
  }

  bool _topEnabled = true;
  AppTab _tab = AppTab.today;

  void _syncTopShown() {
    final v = _topEnabled && _atEnd.value && _atEndFor(_barsVisible.value, _tab);
    final n = ref.read(scrollTopShownProvider);
    if (n.value != v) n.value = v;
  }

  /// Nút lên đầu trang chỉ hiện khi không có thanh chức năng đè phía dưới.
  bool _atEndFor(bool barsVisible, AppTab tab) =>
      _wide || !barsVisible || _tapHidden.value || tab == AppTab.today;

  /// Màn rộng: không có thanh nổi để ẩn / hiện.
  bool _wide = false;

  /// Nút "lên đầu trang" (điện thoại: sát đáy; màn rộng: góc dưới vùng nội dung).
  Widget _topFab(bool show) => ValueListenableBuilder<bool>(
        valueListenable: _atEnd,
        builder: (context, atEnd, _) => AnimatedScale(
          scale: atEnd && show ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: IgnorePointer(
            ignoring: !(atEnd && show),
            child: FloatingActionButton.small(
              key: const ValueKey('scroll-top'),
              heroTag: null,
              tooltip: 'Lên đầu trang'.tr,
              onPressed: () {
                _showBars();
                _scrollPos?.animateTo(0,
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic);
              },
              child: const Icon(Icons.keyboard_arrow_up_rounded),
            ),
          ),
        ),
      );

  /// Cuộn xuống → ẩn thanh; cuộn lên, về đỉnh hoặc kéo nhẹ ở đỉnh → hiện.
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollStartNotification) _returning = false;
    final m = n.metrics;
    final barsH = ref.read(barsReserveProvider).take();
    // Nút "lên đầu trang": hiện khi đã cuộn tới cuối một trang đủ dài.
    final end = m.extentAfter < 48 && m.maxScrollExtent - m.minScrollExtent > 300;
    if (end != _atEnd.value) {
      _atEnd.value = end;
      _syncTopShown();
    }
    final ctx = n.context;
    if (ctx != null) _scrollPos = Scrollable.maybeOf(ctx)?.position;
    if (!_barLogic || _wide) return false;
    // Do ngón tay kéo (khác với cuộn quán tính / vị trí tự nảy khi trang co lại).
    final user = switch (n) {
      ScrollUpdateNotification(:final dragDetails) => dragDetails != null,
      OverscrollNotification(:final dragDetails) => dragDetails != null,
      _ => false,
    };
    if (n is OverscrollNotification) {
      if (n.overscroll < 0) {
        // Kéo ở đỉnh trang thì hiện lại.
        if (user || !_justHid) _showBars();
      }
      return false;
    }
    if (n is! ScrollUpdateNotification) return false;
    // Trang tự trượt về sau khi co lại (hoặc iOS nảy lại ở cuối trang): không
    // phải kéo lên, bỏ qua cho tới khi về hẳn.
    if (user) {
      _returning = false;
    } else if (m.pixels > m.maxScrollExtent) {
      _returning = true;
    }
    if (_returning) return false;
    // Vừa ẩn thanh: đệm đáy bớt đi nên trang co lại, vị trí tự lùi về —
    // không coi là kéo lên (trước đây làm thanh hiện lại ngay, ẩn mãi không được).
    if (!user && _justHid) return false;
    if (m.pixels <= m.minScrollExtent) {
      _showBars();
      return false;
    }
    final d = n.scrollDelta ?? 0;
    if (d == 0) return false;
    final down = d > 0;
    if (down != _scrollDown) {
      _scrollDown = down;
      _scrollRun = 0;
    }
    _scrollRun += d.abs();
    if (_scrollRun < (down ? _hideAfter : _showAfter)) return false;
    if (!down) {
      _showBars();
    } else {
      // Ẩn thanh thì đệm đáy bớt đi, trang ngắn lại: [over] là phần đang xem lố
      // quá cuối trang mới. Lố nhiều (kéo sát cuối trang) thì để thanh đứng yên,
      // ẩn sẽ kéo ngược nội dung; lố chút ít (trang ngắn) thì ẩn và giữ nguyên chỗ.
      final over = m.pixels -
          math.max(m.minScrollExtent,
              m.maxScrollExtent - barsH - _navShrink);
      if (over <= _maxHold) {
        if (_barsVisible.value) _hold = over > 0 ? m.pixels : null;
        _hideBars();
      }
    }
    return false;
  }

  /// Vị trí được giữ khi trang ngắn co lại do ẩn thanh (null: không cần giữ).
  double? _hold;
  static const double _maxHold = 56;

  /// Đệm đáy bớt đi khi thanh điều hướng ẩn theo cuộn.
  double _navShrink = 0;

  /// Lúc ẩn thanh gần nhất (bỏ qua cuộn không do tay trong 700 ms sau đó).
  DateTime _hiddenAt = DateTime(2000);
  bool get _justHid =>
      DateTime.now().difference(_hiddenAt) < const Duration(milliseconds: 700);

  /// Trang đang tự trượt về cuối mới sau khi co lại.
  bool _returning = false;

  void _hideBars() {
    if (_barsVisible.value) {
      _barsVisible.value = false;
      _hiddenAt = DateTime.now();
    }
    _scrollRun = 0;
  }

  void _showBars() {
    _hold = null;
    _barsVisible.value = true;
    _scrollRun = 0;
  }

  @override
  Widget build(BuildContext context) {
    final nav = ref.watch(navControllerProvider);
    ref.watch(workTypeConfigProvider); // nạp nhãn loại việc tự chỉnh
    final size = MediaQuery.sizeOf(context);
    final wide = Breakpoints.isWide(size);
    final side = ref.watch(appSettingsProvider.select((s) => s.navSide));
    final autoHide = ref.watch(appSettingsProvider.select((s) => s.autoHideBars));
    final hideNav =
        ref.watch(appSettingsProvider.select((s) => s.hideNavOnScroll));
    final hideHeader =
        ref.watch(appSettingsProvider.select((s) => s.hideHeaderOnScroll));
    _barLogic = autoHide || hideNav || hideHeader;
    _wide = wide;
    // Điện thoại xoay ngang: ẩn thanh trạng thái để nội dung hiện toàn màn hình.
    final immersive = Breakpoints.isDual(size);
    if (immersive != _immersive) {
      _immersive = immersive;
      WidgetsBinding.instance.addPostFrameCallback((_) =>
          SystemChrome.setEnabledSystemUIMode(
              immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge));
    }
    _topEnabled = ref.read(appSettingsProvider).scrollTopButton;
    _tab = nav.currentTab;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncTopShown());
    final scrollTopBtn =
        ref.watch(appSettingsProvider.select((s) => s.scrollTopButton));
    if ((!_barLogic || wide) && !_barsVisible.value) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _barsVisible.value = true);
    }

    // Trang luôn kéo được (kể cả khi vừa đủ màn hình): sau khi thanh ẩn, trang
    // co lại vừa màn hình vẫn kéo xuống được để thanh hiện lại.
    final baseScroll = ScrollConfiguration.of(context);
    final pages = KeyedSubtree(
      key: _pagesKey,
      child: ScrollConfiguration(
        behavior: baseScroll.copyWith(
          physics: _KeepOffsetPhysics(() => _tapHidden.value, () => _hold,
              parent: AlwaysScrollableScrollPhysics(
                  parent: baseScroll.getScrollPhysics(context))),
        ),
        child: _ShellPageView(nav: nav),
      ),
    );

    Widget wideBody() {
      final dual = Breakpoints.isDual(size);
      final navLeft = Breakpoints.navOnLeft(size, side == NavSide.left);
      Widget railOf(RailMode m, NavSide phys) => _RailSlideIn(
            key: ValueKey('shell-rail-${m.name}'),
            side: phys,
            child: SideRail(nav: nav, side: phys, mode: m),
          );
      final content = Expanded(
        key: const ValueKey('shell-content'),
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: Stack(
            children: [
              Positioned.fill(child: pages),
              // Các trang khác: nút nằm chung hàng nút nổi (FloatArea).
              if (scrollTopBtn && nav.currentTab == AppTab.today)
                Positioned(
                  left: navLeft ? 16 : null,
                  right: navLeft ? null : 16,
                  bottom: 16,
                  child: _topFab(true),
                ),
            ],
          ),
        ),
      );
      final Widget row;
      if (dual) {
        // Điện thoại xoay ngang: công cụ một bên, điều hướng bên kia.
        row = Row(children: [
          if (navLeft)
            railOf(RailMode.nav, NavSide.left)
          else
            TapHide(child: railOf(RailMode.tools, NavSide.left)),
          content,
          if (navLeft)
            TapHide(child: railOf(RailMode.tools, NavSide.right))
          else
            railOf(RailMode.nav, NavSide.right),
        ]);
      } else {
        final r = railOf(RailMode.full, navLeft ? NavSide.left : NavSide.right);
        row = Row(children: navLeft ? [r, content] : [content, r]);
      }
      // Không có thanh tiêu đề: trang và cụm nút cao hết màn hình.
      return SafeArea(
          left: false, right: false, bottom: false, child: row);
    }
    Widget phoneBody() {
      final media = MediaQuery.of(context);
      // Vùng tai thỏ / thanh trạng thái giữ nguyên.
      return Column(
        children: [
          SizedBox(height: media.padding.top),
          MediaQuery.removePadding(
            context: context,
            removeTop: true,
            // Ẩn tên trang + thanh công cụ khi cuộn xuống (Cài đặt › Điều hướng)
            // hoặc khi bấm lại nút điều hướng.
            child: BarCollapse(
              visible: ref.watch(pageBarShownProvider(hideHeader)),
              fromTop: true,
              child: _Header(nav: nav),
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: pages,
            ),
          ),
        ],
      );
    }
    // Thanh dưới nằm ở khe bottomNavigationBar → thông báo nổi phía trên nó.
    Widget? phoneBottomBar() {
      final media = MediaQuery.of(context);
      // Thanh điều hướng 4 tab luôn nằm dưới và luôn hiện.
      final column = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: _PhoneTabRow(nav: nav, onTop: false),
          ),
          SizedBox(height: media.padding.bottom),
        ],
      );
      // Tùy chọn: cuộn xuống ẩn luôn thanh điều hướng, cuối trang hiện lại.
      if (!hideNav) return column;
      return BarCollapse(
          visible: _barsVisible, fromTop: false, child: column);
    }
    // Thanh điều hướng nổi bằng Stack (không dùng khe bottomNavigationBar của
    // Scaffold) → không có nền nào quanh thanh tab và nút +; nội dung nhận đệm
    // đáy bằng chiều cao thanh qua MediaQuery.
    Widget phoneStack(Widget body, Widget? bar) {
      final mq = MediaQuery.of(context);
      final keyboard = mq.viewInsets.bottom > 0;
      return ListenableBuilder(
        listenable: Listenable.merge([_barsVisible, _tapHidden]),
        builder: (context, _) {
          final visible = _barsVisible.value;
          // Thanh điều hướng đã ẩn (cuộn xuống) → nội dung xuống sát đáy, chừa 12 px.
          final navHidden = hideNav && !visible && !wide;
          final full = 78.0 + mq.padding.bottom;
          final target = keyboard ? 0.0 : (navHidden ? 12.0 : full);
          _navShrink = hideNav ? full - 12 : 0;
          final showTop = _atEndFor(visible, nav.currentTab);
          _tab = nav.currentTab;
          _topEnabled = scrollTopBtn;
          WidgetsBinding.instance.addPostFrameCallback((_) => _syncTopShown());
          // Đệm đáy đổi một lần, ngay khi thanh bắt đầu ẩn / hiện: trang không
          // phải xếp lại từng khung hình và không hụt chỗ giữa chừng.
          return Stack(
              // Không cắt quầng sáng của thanh tab / nút + (hết dải nền cứng phía trên).
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: MediaQuery(
                    data: mq.copyWith(
                      padding: mq.padding
                          .copyWith(bottom: target),
                    ),
                    child: body,
                  ),
                ),
                if (bar != null && !keyboard)
                  Positioned(left: 0, right: 0, bottom: 0, child: bar),
                if (scrollTopBtn && !keyboard)
                  AnimatedPositioned(
                    duration: barSlideDuration,
                    curve: Curves.easeOutCubic,
                    right: 16,
                    // Sát dưới; chỉ hiện khi không còn thanh chức năng.
                    bottom: target,
                    child: _topFab(showTop),
                  ),
              ],
            );
        },
      );
    }

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack(nav);
      },
      // Esc: thoát chỉnh ô / đóng ô tìm kiếm / đóng khung chi tiết.
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              _closeOverlays(nav) || _closeDetail(nav),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            // Nội dung chạy xuống sau thanh điều hướng nổi (thấy được qua blur).
            body: wide ? wideBody() : phoneStack(phoneBody(), phoneBottomBar()),
          ),
        ),
      ),
    );
  }

  /// Thoát chế độ chỉnh bố cục ô, rồi các lớp phủ của trang (ô tìm kiếm…).
  bool _closeOverlays(NavController nav) {
    if (ref.read(layoutEditingProvider) != null) {
      ref.read(layoutEditingProvider.notifier).stop();
      return true;
    }
    return ref
        .read(backHandlersProvider)
        .run(nav.currentTab, BackLevel.overlay);
  }

  /// Đóng khung chi tiết đang mở (chỉ khi trang đang chia Master–Detail).
  bool _closeDetail(NavController nav) {
    if (!Breakpoints.isSplit(MediaQuery.sizeOf(context))) return false;
    final tab = nav.currentTab;
    if (ref.read(openDetailsProvider)[tab] == null) return false;
    ref.read(openDetailsProvider.notifier).close(tab);
    return true;
  }

  /// Back (bảng/hộp thoại tự đóng trước vì là route riêng):
  /// chỉnh ô → lớp phủ → khung chi tiết → tab con đầu → Hôm nay →
  /// bấm lần nữa trong 2 giây để thoát.
  Future<void> _handleBack(NavController nav) async {
    if (_closeOverlays(nav) || _closeDetail(nav)) return;
    if (ref.read(backHandlersProvider).run(nav.currentTab, BackLevel.subTab)) {
      return;
    }
    if (nav.currentTab != AppTab.today) {
      nav.goTo(AppTab.today);
      return;
    }
    _barsVisible.value = true;
    final now = DateTime.now();
    final last = _lastBackAtRoot;
    if (last != null && now.difference(last) < _exitWindow) {
      await SystemNavigator.pop();
      return;
    }
    _lastBackAtRoot = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Bấm Back lần nữa để thoát'.tr),
        duration: _exitWindow,
      ));
  }

  static const Duration _exitWindow = Duration(seconds: 2);
}

/// Các thanh ẩn thì trang co lại.
/// - Ẩn do cuộn: trang ngắn được giữ nguyên chỗ đang xem ([hold] = vị trí xa nhất
///   vẫn coi là trong trang), không tự trượt về.
/// - Ẩn do bấm nút điều hướng ([keep]): giữ nguyên rồi tự trượt êm về đúng mức.
/// - Tên trang thu lại làm vùng xem cao thêm: đáy trang dính đáy màn hình.
class _KeepOffsetPhysics extends ScrollPhysics {
  const _KeepOffsetPhysics(this.keep, this.hold, {super.parent});

  final ValueGetter<bool> keep;
  final ValueGetter<double?> hold;

  ScrollMetrics _held(ScrollMetrics p) {
    final h = hold();
    return h == null || h <= p.maxScrollExtent
        ? p
        : p.copyWith(maxScrollExtent: h);
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      super.applyPhysicsToUserOffset(_held(position), offset);

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) =>
      super.applyBoundaryConditions(_held(position), value);

  @override
  Simulation? createBallisticSimulation(
          ScrollMetrics position, double velocity) =>
      super.createBallisticSimulation(_held(position), velocity);

  @override
  _KeepOffsetPhysics applyTo(ScrollPhysics? ancestor) =>
      _KeepOffsetPhysics(keep, hold, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final max = _held(newPosition).maxScrollExtent;
    final now = newPosition.pixels;
    if (now > newPosition.maxScrollExtent) {
      if (keep() || now <= max) return now;
      // Trước đó còn trong trang: dừng đúng cuối trang mới ngay khung hình này.
      if (oldPosition.pixels <= oldPosition.maxScrollExtent + 0.5) return max;
    }
    return super.adjustPositionForNewDimensions(
        oldPosition: oldPosition,
        newPosition: newPosition,
        isScrolling: isScrolling,
        velocity: velocity);
  }
}

class _ShellPageView extends ConsumerWidget {
  const _ShellPageView({required this.nav});

  final NavController nav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Đang chỉnh bố cục ô: tắt vuốt ngang để kéo thả không nhầm sang trang.
    final swipe =
        ref.watch(appSettingsProvider.select((s) => s.swipeBetweenPages)) &&
            ref.watch(layoutEditingProvider) == null;
    return PageView(
      controller: nav.pageController,
      onPageChanged: nav.onPageChanged,
      physics: swipe
          ? const PageScrollPhysics(parent: ClampingScrollPhysics())
          : const NeverScrollableScrollPhysics(),
      // Dựng sẵn 1 trang kề hai bên → vuốt sang không phải chờ dựng.
      allowImplicitScrolling: true,
      children: const [
        KeepAlivePage(child: OverviewPage()),
        KeepAlivePage(child: DiaryPage()),
        KeepAlivePage(child: InventoryPage()),
        KeepAlivePage(child: StatsPage()),
      ],
    );
  }
}

/// Cụm điều hướng trượt vào từ cạnh mới mỗi khi đổi Trái ↔ Phải.
class _RailSlideIn extends StatefulWidget {
  const _RailSlideIn({super.key, required this.side, required this.child});

  final NavSide side;
  final Widget child;

  @override
  State<_RailSlideIn> createState() => _RailSlideInState();
}

class _RailSlideInState extends State<_RailSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  @override
  void didUpdateWidget(_RailSlideIn old) {
    super.didUpdateWidget(old);
    if (old.side != widget.side) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final from = widget.side == NavSide.left ? -1.0 : 1.0;
    return ClipRect(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = Curves.easeOutCubic.transform(_c.value);
          return FractionalTranslation(
            translation: Offset(from * (1 - t), 0),
            child: Opacity(opacity: 0.4 + 0.6 * t, child: child),
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.nav,
  });

  final NavController nav;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.only(left: 16, right: 12),
          child: Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<int>(
                  valueListenable: nav.currentIndex,
                  builder: (context, index, _) {
                    final tab = AppTab.values[index];
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...previous, if (current != null) current],
                      ),
                      child: Column(
                        key: ValueKey(tab),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  tab.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.appBarTheme.titleTextStyle,
                                ),
                              ),
                              if (tab == AppTab.today) const SyncDot(),
                            ],
                          ),
                          if (tab == AppTab.today)
                            Text(
                              '${VnFormat.weekdayShort(DateTime.now())}, '
                                      '${VnFormat.date(DateTime.now())}',
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const HeaderToolbar(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thanh 4 tab + nút Thêm trên điện thoại (dưới đáy hoặc trên cùng).
class _PhoneTabRow extends StatelessWidget {
  const _PhoneTabRow({required this.nav, required this.onTop});

  final NavController nav;
  final bool onTop;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: onTop
            ? const EdgeInsets.fromLTRB(12, 2, 12, 8)
            : const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Row(
          children: [
            Expanded(child: PillNavBar(nav: nav)),
            const SizedBox(width: 10),
            const QuickAddButton(size: 52),
          ],
        ),
      ),
    );
  }
}










