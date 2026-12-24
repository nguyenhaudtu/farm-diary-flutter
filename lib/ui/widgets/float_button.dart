import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/navigation/bars_visibility.dart';
import 'auto_hide_bar.dart' show barSlideDuration;
import 'fab_side.dart';
import 'glass.dart';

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
    final scheme = Theme.of(context).colorScheme;
    Widget item(int i) {
      final on = i == index;
      final fg = on ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
      final Widget child = Semantics(
        button: true,
        selected: on,
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => onChanged(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: FloatButton.size - 8,
            constraints: const BoxConstraints(minWidth: 52, maxWidth: 170),
            padding: EdgeInsets.only(left: 10, right: on && menu ? 4 : 10),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: on ? 1 : 0),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: on ? FontWeight.w700 : FontWeight.w600,
                          color: fg)),
                ),
                if (on && menu)
                  Icon(Icons.arrow_drop_down_rounded, size: 18, color: fg),
              ],
            ),
          ),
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
class FloatArea extends ConsumerStatefulWidget {
  const FloatArea({super.key, required this.bar, required this.child});

  final Widget? bar;
  final Widget child;

  @override
  ConsumerState<FloatArea> createState() => _FloatAreaState();
}

class _FloatAreaState extends ConsumerState<FloatArea> {
  final _barKey = GlobalKey(debugLabel: 'float-bar');
  double _h = FloatButton.size;

  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final box = _barKey.currentContext?.findRenderObject();
        if (!mounted || box is! RenderBox || !box.hasSize) return;
        final h = box.size.height;
        if (h > 0 && (h - _h).abs() > 0.5) setState(() => _h = h);
      });

  @override
  Widget build(BuildContext context) {
    _measure();
    final bar = widget.bar;
    final mq = MediaQuery.of(context);
    final safe = mq.padding.bottom;
    final align =
        fabOnLeft(context, ref) ? Alignment.bottomLeft : Alignment.bottomRight;
    return Stack(children: [
      Positioned.fill(
        child: MediaQuery(
          data: mq.copyWith(
              padding: mq.padding
                  .copyWith(bottom: safe + (bar == null ? 0 : _h + 12))),
          child: widget.child,
        ),
      ),
      if (bar != null)
        // Nút "lên đầu trang" hiện thì hàng nút nằm cao hơn nó.
        ValueListenableBuilder<bool>(
          valueListenable: ref.read(scrollTopShownProvider),
          builder: (context, topShown, child) => AnimatedPositioned(
            duration: barSlideDuration,
            curve: Curves.easeOutCubic,
            left: 16,
            right: 16,
            bottom: safe + (topShown ? 52 : 16),
            child: child!,
          ),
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
                      alignment: align, children: [...old, if (cur != null) cur]),
                  child: bar,
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}
