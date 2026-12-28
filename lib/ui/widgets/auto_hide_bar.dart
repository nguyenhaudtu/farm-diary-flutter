import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../state/navigation/bars_visibility.dart';
import '../../state/settings/app_settings.dart';
import '../details/master_detail.dart' show MasterDetailScope;
import 'function_strip.dart';
import 'glass.dart';

/// Thời gian ẩn / hiện các thanh khi cuộn (cùng một nhịp cho mọi thanh).
const barSlideDuration = Duration(milliseconds: 240);

/// Thanh co / giãn theo chiều cao, đồng thời mờ dần và trượt.
///
/// Bộ điều khiển chạy tuyến tính, đường cong áp lên giá trị hiện tại → đang
/// chạy dở mà đổi hướng thì quay đầu ngay tại chỗ, không giật về đầu.
class BarCollapse extends StatefulWidget {
  const BarCollapse({
    super.key,
    required this.visible,
    required this.fromTop,
    required this.child,
  });

  final ValueListenable<bool> visible;

  final bool fromTop;
  final Widget child;

  @override
  State<BarCollapse> createState() => _BarCollapseState();
}

class _BarCollapseState extends State<BarCollapse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: barSlideDuration,
    value: widget.visible.value ? 1 : 0,
  );
  late final Animation<double> _t =
      _c.drive(CurveTween(curve: Curves.easeOutCubic));

  @override
  void initState() {
    super.initState();
    widget.visible.addListener(_sync);
  }

  @override
  void didUpdateWidget(BarCollapse old) {
    super.didUpdateWidget(old);
    if (old.visible != widget.visible) {
      old.visible.removeListener(_sync);
      widget.visible.addListener(_sync);
      _sync();
    }
  }

  void _sync() => _c.animateTo(widget.visible.value ? 1 : 0);

  @override
  void dispose() {
    widget.visible.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Nội dung thanh vẽ một lần (RepaintBoundary); mỗi khung hình chỉ đổi
    // độ mờ / vị trí (lớp ghép) và chiều cao khung.
    final faded = FadeTransition(
      opacity: _t,
      child: RepaintBoundary(child: widget.child),
    );
    return AnimatedBuilder(
      animation: _t,
      builder: (context, child) {
        final t = _t.value;
        // Hiện đủ thì không cắt: quầng sáng của thanh không bị cắt thành dải cứng.
        return ClipRect(
          clipBehavior: t >= 0.999 ? Clip.none : Clip.hardEdge,
          child: Align(
            alignment:
                widget.fromTop ? Alignment.bottomCenter : Alignment.topCenter,
            heightFactor: t,
            // Ẩn hẳn: bỏ khỏi cây truy cập / hit-test.
            child: Offstage(offstage: _c.value == 0, child: child),
          ),
        );
      },
      child: faded,
    );
  }
}

/// Thanh lọc nằm dưới thanh chức năng: tự thu gọn khi cuộn xuống (điện thoại,
/// khi bật "Ẩn thanh khi cuộn xuống"), hiện lại khi cuộn lên; cũng ẩn / hiện khi
/// bấm lại nút điều hướng.
class AutoHideBar extends ConsumerWidget {
  const AutoHideBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled =
        ref.watch(appSettingsProvider.select((s) => s.autoHideBars)) &&
            !context.isWide;
    return BarCollapse(
      visible: ref.watch(pageBarShownProvider(enabled)),
      fromTop: true,
      child: child,
    );
  }
}

/// Phần tự thu lại khi bấm lại nút điều hướng của trang đang xem (cột nút của
/// màn lớn, điện thoại xoay ngang).
class TapHide extends ConsumerWidget {
  const TapHide({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ValueListenableBuilder<bool>(
        valueListenable: ref.watch(barsTapHiddenProvider),
        builder: (context, hidden, child) => AnimatedSize(
          duration: barSlideDuration,
          curve: Curves.easeOutCubic,
          child: hidden ? const SizedBox.shrink() : child,
        ),
        child: child,
      );
}

/// Bố cục trang có thanh chức năng (Tuần / Tháng / Ca làm…; Phân thuốc / Vật
/// tư…) và thanh lọc đi kèm (kỳ ngày tháng, phân loại).
///
/// - Điện thoại, thanh chức năng ở DƯỚI: các thanh nổi phía trên thanh điều
///   hướng, đè lên nội dung. Nội dung được chừa đệm đáy đúng bằng chiều cao
///   các thanh (qua MediaQuery) nên kéo hết trang thì không bị che, không để
///   hở. Cuộn xuống thanh trượt xuống và mờ đi mà KHÔNG đổi kích thước vùng
///   nội dung → hết giật khi kéo nhanh tới cuối trang.
/// - Thanh chức năng ở TRÊN và màn rộng: xếp cột như cũ (thanh lọc thu gọn
///   khi cuộn xuống ở điện thoại).
class FunctionBarLayout extends ConsumerWidget {
  const FunctionBarLayout({
    super.key,
    this.bar,
    this.filter,
    this.barActions,
    this.filterActions,
    required this.child,
  });

  final Widget? bar;
  final Widget? filter;

  /// Màn hình lớn (bật cột icon): nút hiện thẳng thay cho popup.
  final List<StripAction>? barActions;
  final List<StripAction>? filterActions;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    final layout = _layout(context, ref);
    // Màn lớn không có tiêu đề: nội dung bắt đầu ngang đỉnh thanh điều hướng.
    return Breakpoints.isWide(size) && !Breakpoints.isDual(size)
        ? Padding(padding: const EdgeInsets.only(top: 6), child: layout)
        : layout;
  }

  Widget _layout(BuildContext context, WidgetRef ref) {
    final bottom = ref.watch(appSettingsProvider.select((s) => s.tabBarPos)) ==
        TabBarPos.bottom;
    final dual = Breakpoints.isDual(MediaQuery.sizeOf(context));
    final barW = bar == null
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(
                dual ? 8 : 16, 4, dual ? 8 : 16, bottom ? 10 : 8),
            child: bar,
          );
    // Điện thoại xoay ngang: thanh chức năng gom thành một cột nút icon nhỏ ở
    // góc trái, chia theo cụm; nội dung bên phải rộng hết cỡ.
    if (functionStripShown(context, ref)) {
      return FunctionSideStrip(
        bar: bar,
        filter: filter,
        barActions: dual ? null : barActions,
        filterActions: dual ? null : filterActions,
        child: child,
      );
    }
    if (bottom) {
      final hideEnabled =
          ref.watch(appSettingsProvider.select((s) => s.autoHideBars));
      return _BottomOverlay(
        visible: ref.watch(pageBarShownProvider(hideEnabled)),
        reserve: hideEnabled ? ref.watch(barsReserveProvider) : null,
        bars: [if (filter != null) filter!, if (barW != null) barW],
        child: child,
      );
    }
    final filterW = filter == null ? null : AutoHideBar(child: filter!);
    if (Breakpoints.isDual(MediaQuery.sizeOf(context))) {
      return Column(children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (barW != null) Expanded(child: barW),
            if (filterW != null) Expanded(child: filterW),
          ],
        ),
        Expanded(child: child),
      ]);
    }
    return Column(children: [
      if (barW != null) AutoHideBar(child: barW),
      if (filterW != null) filterW,
      Expanded(child: child),
    ]);
  }
}

/// Thanh chức năng đang là cột icon cạnh thanh điều hướng?
bool functionStripShown(BuildContext context, WidgetRef ref) {
  final size = MediaQuery.sizeOf(context);
  return Breakpoints.isDual(size) ||
      (Breakpoints.isWide(size) &&
          ref.watch(appSettingsProvider.select((s) => s.iconStripWide)));
}

/// Cột nút chức năng nằm sát thanh điều hướng, cùng phía với nó.
class FunctionSideStrip extends ConsumerWidget {
  const FunctionSideStrip({
    super.key,
    this.bar,
    this.filter,
    this.barActions,
    this.filterActions,
    required this.child,
  });

  final Widget? bar;
  final Widget? filter;
  final List<StripAction>? barActions;
  final List<StripAction>? filterActions;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final side = ref.watch(appSettingsProvider.select((s) => s.navSide));
    final onLeft = Breakpoints.navOnLeft(
        MediaQuery.sizeOf(context), side == NavSide.left);
    final size = MediaQuery.sizeOf(context);
    final tab = Breakpoints.isWide(size) && !Breakpoints.isDual(size)
        ? MasterDetailScope.maybeOf(context)?.tab
        : null;
    final strip = FunctionStrip(
      inRail: tab != null,
      bar: bar,
      filter: filter,
      barActions: barActions,
      filterActions: filterActions,
      onLeft: onLeft,
    );
    // Có khung Master–Detail: cột icon ra mép ngoài cùng (sát thanh điều hướng).
    // Màn lớn: nút do thanh điều hướng hiện.
    final slot = tab != null
        ? ref.watch(railStripsProvider)[tab]
        : StripSlot.maybeOf(context);
    if (slot != null) {
      return StripPublisher(
          notifier: slot,
          strip: tab != null ? strip : TapHide(child: strip),
          onLeft: onLeft, child: child);
    }
    return Row(children: [
      if (onLeft) TapHide(child: strip),
      Expanded(child: child),
      if (!onLeft) TapHide(child: strip),
    ]);
  }
}

/// Thanh nổi ở đáy (trên thanh điều hướng) + nội dung có đệm đáy.
class _BottomOverlay extends StatefulWidget {
  const _BottomOverlay({
    required this.visible,
    required this.reserve,
    required this.bars,
    required this.child,
  });

  final ValueListenable<bool> visible;

  /// Nơi báo chiều cao các thanh (null: thanh không ẩn theo cuộn).
  final BarsReserve? reserve;
  final List<Widget> bars;
  final Widget child;

  @override
  State<_BottomOverlay> createState() => _BottomOverlayState();
}

class _BottomOverlayState extends State<_BottomOverlay>
    with SingleTickerProviderStateMixin {
  final GlobalKey _barsKey = GlobalKey(debugLabel: 'function-bars');
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: barSlideDuration,
    value: widget.visible.value ? 1 : 0,
  );

  /// Các thanh đang ẩn: bỏ đệm đáy ngay một lần. Vỏ ứng dụng chỉ ẩn theo cuộn khi
  /// phần còn lại của trang đủ dài nên nội dung đang xem không bị kéo ngược.
  late bool _gone = !widget.visible.value;

  late final Animation<double> _t =
      _c.drive(CurveTween(curve: Curves.easeOutCubic));
  late final Animation<Offset> _slide =
      Tween(begin: const Offset(0, 1), end: Offset.zero).animate(_t);

  /// Chiều cao riêng các thanh, chưa tính phần thanh điều hướng bên dưới (đo
  /// sau khung hình); ước lượng ban đầu.
  double _h = 96;
  double _safe = 0;

  @override
  void initState() {
    super.initState();
    widget.visible.addListener(_sync);
  }

  @override
  void didUpdateWidget(_BottomOverlay old) {
    super.didUpdateWidget(old);
    if (old.visible != widget.visible) {
      old.visible.removeListener(_sync);
      widget.visible.addListener(_sync);
    }
    final gone = !widget.visible.value;
    _gone = gone;
    _c.animateTo(gone ? 0 : 1);
  }

  void _sync() {
    final gone = !widget.visible.value;
    _c.animateTo(gone ? 0 : 1);
    if (gone != _gone) setState(() => _gone = gone);
  }

  @override
  void dispose() {
    widget.visible.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  /// Màn rộng: các thanh nằm trong một khung bo tròn nổi có nền (không dải kéo suốt bề ngang), không đè lên ảnh khó nhìn.
  Widget _wrap(BuildContext context, Widget inner) =>
      Breakpoints.isWide(MediaQuery.sizeOf(context))
          ? KeyedSubtree(
              key: _barsKey,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: GlassPill(
                  radius: 28,
                  child: inner,
                ),
              ))
          : GlassBar(key: _barsKey, child: inner);

  void _measure() {
    final box = _barsKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final h = box.size.height - _safe;
    if ((h - _h).abs() > 0.5 && mounted) setState(() => _h = h);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    final mq = MediaQuery.of(context);
    // Bàn phím mở: các thanh nhường chỗ (ô nhập nằm ngay trên bàn phím).
    final keyboard = mq.viewInsets.bottom > 0;
    _safe = mq.padding.bottom;
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(
                  bottom: keyboard ? 0 : _safe + (_gone ? 0 : _h)),
            ),
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.metrics.axis == Axis.vertical) {
                  widget.reserve?.bottom = _h;
                }
                return false;
              },
              child: widget.child,
            ),
          ),
        ),
        if (!keyboard)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedBuilder(
              animation: _t,
              builder: (context, child) =>
                  IgnorePointer(ignoring: _t.value < 0.05, child: child),
              child: SlideTransition(
                  position: _slide,
                  child: FadeTransition(
                      opacity: _t,
                      child: RepaintBoundary(
                        child: _wrap(
                          context,
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SizedBox(height: 6),
                              // Điện thoại xoay ngang: thanh chức năng chia ra hai bên.
                              if (Breakpoints.isDual(
                                  MediaQuery.sizeOf(context)))
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    // Thanh lọc rộng hơn thanh chức năng.
                                    for (final (i, b) in widget.bars.indexed)
                                      Expanded(
                                          flex: widget.bars.length == 2
                                              ? (i == 0 ? 3 : 2)
                                              : 1,
                                          child: b),
                                  ],
                                )
                              else
                                ...widget.bars,
                              // Nền fade kéo xuống tận đáy màn hình, sau thanh điều hướng.
                              SizedBox(height: mq.padding.bottom),
                            ],
                          ),
                        ),
                      ))),
            ),
          ),
      ],
    );
  }
}
