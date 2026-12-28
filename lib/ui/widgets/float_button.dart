import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/layout/breakpoints.dart';
import '../../state/navigation/bars_visibility.dart';
import '../../state/settings/app_settings.dart';
import 'auto_hide_bar.dart' show barSlideDuration;
import 'fab_side.dart';
import 'glass.dart';
import 'choice.dart';

/// Nút nổi góc dưới trang (Tìm kiếm, Xem & xếp…): tròn, hoặc viên thuốc khi
/// có [label].
class FloatButton extends StatelessWidget {
  const FloatButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.on = false,
    this.label,
  });

  static const double size = 52;

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  /// Đang có tác dụng (vd. đang lọc): tô nền màu nhấn.
  final bool on;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = on ? scheme.onPrimaryContainer : scheme.primary;
    return Tooltip(
      message: tooltip,
      child: GlassPill(
        color: on ? scheme.primaryContainer : null,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            width: label == null ? size : null,
            height: size,
            child: label == null
                ? Icon(icon, color: fg, size: 24)
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, color: fg, size: 22),
                      const SizedBox(width: 8),
                      Text(label!,
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: fg)),
                    ]),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Cụm chọn một trong vài mục, nổi cùng hàng với [FloatButton]. Chỗ hẹp thì tự
/// thu nhỏ, không tràn.
class FloatSegments extends StatelessWidget {
  const FloatSegments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.tips,
    this.menu = false,
  });

  final List<String> labels;
  final int index;

  /// Gọi cả khi bấm lại mục đang chọn.
  final ValueChanged<int> onChanged;
  final List<String>? tips;

  /// Mục đang chọn có mũi tên: bấm lại để chọn thêm.
  final bool menu;

  @override
  Widget build(BuildContext context) {
    Widget item(int i) {
      final on = i == index;
      final Widget child = ChoicePlate(
        selected: on,
        bare: true,
        round: true,
        onTap: () => onChanged(i),
        height: FloatButton.size - 8,
        constraints: const BoxConstraints(minWidth: 52, maxWidth: 170),
        padding: EdgeInsets.only(left: 10, right: on && menu ? 4 : 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child:
                  Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (on && menu) const Icon(Icons.arrow_drop_down_rounded, size: 18),
          ],
        ),
      );
      return tips == null ? child : Tooltip(message: tips![i], child: child);
    }

    return FloatGroup(
        children: [for (var i = 0; i < labels.length; i++) item(i)]);
  }
}

/// Khung kính chung cho một cụm nút liền nhau.
class FloatGroup extends StatelessWidget {
  const FloatGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: GlassPill(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );
}

/// Các nút / cụm nút nổi xếp một hàng, thiếu chỗ thì xuống hàng.
class FloatRow extends ConsumerWidget {
  const FloatRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment:
            fabOnLeft(context, ref) ? WrapAlignment.start : WrapAlignment.end,
        children: children,
      );
}

/// Nội dung trang + hàng nút nổi [bar] ở góc dưới, cùng cạnh với thanh điều
/// hướng. Đệm đáy của nội dung (qua MediaQuery) tự cộng chiều cao hàng nút nên
/// mục cuối không bị che.
///
/// Màn rộng: nút "lên đầu trang" đứng chung hàng; cả hàng tự ẩn khi cuộn xuống,
/// hiện lại khi cuộn lên hoặc tới cuối trang.
class FloatArea extends ConsumerStatefulWidget {
  const FloatArea(
      {super.key, required this.bar, required this.child, this.page});

  final Widget? bar;
  final Widget child;

  /// Trang con đang xem: đổi trang con thì hàng nút hiện lại.
  final Object? page;

  @override
  ConsumerState<FloatArea> createState() => _FloatAreaState();
}

class _FloatAreaState extends ConsumerState<FloatArea> {
  final _barKey = GlobalKey(debugLabel: 'float-bar');
  double _h = FloatButton.size;

  final _hidden = ValueNotifier(false);
  final _atEnd = ValueNotifier(false);
  ScrollPosition? _pos;
  double _run = 0;

  /// Cuộn xuống quá chừng này thì ẩn, cuộn lên quá chừng này thì hiện.
  static const double _hideAfter = 12, _showAfter = 24;

  void _reset() {
    _run = 0;
    _hidden.value = false;
    _atEnd.value = false;
  }

  @override
  void didUpdateWidget(FloatArea old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page || (old.bar == null) != (widget.bar == null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reset();
      });
    }
  }

  @override
  void dispose() {
    _hidden.dispose();
    _atEnd.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    final m = n.metrics;
    if (m.axis != Axis.vertical || n is! ScrollUpdateNotification) return false;
    if (n.context case final c?) _pos = Scrollable.maybeOf(c)?.position;
    final end = m.extentAfter < 48;
    _atEnd.value = end && m.maxScrollExtent - m.minScrollExtent > 300;
    if (end || m.pixels <= m.minScrollExtent) {
      _run = 0;
      _hidden.value = false;
      return false;
    }
    final d = n.scrollDelta ?? 0;
    // Đổi chiều thì đếm lại từ đầu.
    _run = _run * d < 0 ? d : _run + d;
    if (_run > _hideAfter) {
      _hidden.value = true;
    } else if (_run < -_showAfter) {
      _hidden.value = false;
    }
    return false;
  }

  Widget _topButton() => ValueListenableBuilder<bool>(
        valueListenable: _atEnd,
        builder: (context, on, child) => SizedBox.square(
          dimension: FloatButton.size,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, t) =>
                ScaleTransition(scale: t, child: child),
            child: on ? child : null,
          ),
        ),
        child: FloatButton(
          key: const ValueKey('float-top'),
          icon: Icons.keyboard_arrow_up_rounded,
          tooltip: 'Lên đầu trang'.tr,
          onTap: () => _pos?.animateTo(0,
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic),
        ),
      );

  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = _barKey.currentContext?.findRenderObject();
        if (!mounted || box is! RenderBox || !box.hasSize) return;
        final h = box.size.height;
        if (h > 0 && (h - _h).abs() > 0.5) setState(() => _h = h);
      });

  @override
  Widget build(BuildContext context) {
    _measure();
    final wide = context.isWide;
    final top =
        wide && ref.watch(appSettingsProvider.select((s) => s.scrollTopButton));
    final left = fabOnLeft(context, ref);
    // Chỗ của nút lên đầu trang luôn chừa sẵn: hiện ra không xô hàng nút.
    final bar = !top
        ? widget.bar
        : Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!left) ...[_topButton(), const SizedBox(width: 8)],
              if (widget.bar case final b?) Flexible(child: b),
              if (left) ...[const SizedBox(width: 8), _topButton()],
            ],
          );
    final mq = MediaQuery.of(context);
    final safe = mq.padding.bottom;
    final align = left ? Alignment.bottomLeft : Alignment.bottomRight;
    // Màn rộng: hàng nút là thanh chức năng của trang, bấm lại nút điều hướng
    // thì ẩn theo.
    final tapHide = ref.watch(barsTapHiddenProvider);
    return ValueListenableBuilder<bool>(
        valueListenable: tapHide,
        builder: (context, tapped, _) {
          final off = wide && tapped;
          final pad = widget.bar == null || off ? 0 : _h + (wide ? 24 : 12);
          return Stack(children: [
            Positioned.fill(
              child: MediaQuery(
                data: mq.copyWith(
                    padding: mq.padding.copyWith(bottom: safe + pad)),
                child: wide
                    ? NotificationListener<ScrollNotification>(
                        onNotification: _onScroll, child: widget.child)
                    : widget.child,
              ),
            ),
            if (bar != null)
              // Điện thoại: nút "lên đầu trang" (góc phải) hiện thì hàng nút đứng
              // ngang bên trái nó, sát đáy.
              ValueListenableBuilder<bool>(
                valueListenable: ref.read(scrollTopShownProvider),
                builder: (context, topShown, child) {
                  final beside = topShown && !wide;
                  return AnimatedPositioned(
                    duration: barSlideDuration,
                    curve: Curves.easeOutCubic,
                    left: 16,
                    right: beside && !left ? 72 : 16,
                    bottom: safe + (beside ? -2 : 16),
                    child: child!,
                  );
                },
                child: ValueListenableBuilder<bool>(
                  valueListenable: _hidden,
                  builder: (context, scrolled, child) {
                    final hidden = scrolled || off;
                    return IgnorePointer(
                      ignoring: hidden,
                      child: AnimatedSlide(
                        offset: Offset(0, hidden ? 0.6 : 0),
                        duration: barSlideDuration,
                        curve: Curves.easeOutCubic,
                        child: AnimatedOpacity(
                          opacity: hidden ? 0 : 1,
                          duration: barSlideDuration,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: Align(
                    alignment: align,
                    heightFactor: 1,
                    child: NotificationListener<SizeChangedLayoutNotification>(
                      onNotification: (_) {
                        _measure();
                        return true;
                      },
                      child: SizeChangedLayoutNotifier(
                        key: _barKey,
                        child: AnimatedSwitcher(
                          duration: barSlideDuration,
                          layoutBuilder: (cur, old) => Stack(
                              alignment: align,
                              children: [...old, if (cur != null) cur]),
                          child: bar,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]);
        });
  }
}
