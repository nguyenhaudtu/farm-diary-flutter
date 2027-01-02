import 'package:material_ui/material_ui.dart';

import '../../core/theme/choice_style.dart';
import 'glass.dart';
import 'choice.dart';

export '../../core/theme/choice_style.dart' show ChoiceStyle;

/// Khung chung của một nhóm nút chọn. Phẳng: rãnh chìm; Kính: để trống.
/// [bar]: nhóm nằm đè lên nội dung cuộn (thanh lọc) nên cả hai kiểu đều có khung.
class ChoiceTray extends StatelessWidget {
  const ChoiceTray({super.key, required this.child, this.bar = false});

  final Widget child;
  final bool bar;

  @override
  Widget build(BuildContext context) {
    final st = ChoiceStyle.of(context);
    if (bar) {
      final theme = Theme.of(context);
      return Theme(
        data: theme.copyWith(
          chipTheme: theme.chipTheme.copyWith(
              color: st.chipColor(bare: true), shape: st.border(round: true)),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          canvasColor: Colors.transparent,
        ),
        child: GlassPill(
          blur: false,
          halo: false,
          // Đè lên danh sách đang cuộn: gần đặc để chữ phía sau không lẫn vào.
          color: st.glass
              ? st.scheme.surfaceContainer.withValues(alpha: 0.7)
              : null,
          child: Padding(padding: const EdgeInsets.all(4), child: child),
        ),
      );
    }
    // Chip của Material lót thêm một lớp nền trang phía dưới: bỏ đi cho kính trong.
    if (st.glass) {
      return Theme(
        data: Theme.of(context).copyWith(canvasColor: Colors.transparent),
        child: child,
      );
    }
    return Material(
      color: st.tray,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Theme(
          data: Theme.of(context).copyWith(canvasColor: Colors.transparent),
          child: child,
        ),
      ),
    );
  }
}

/// Các chip cùng nhóm, thiếu chỗ thì xuống hàng.
class ChipGroup extends StatelessWidget {
  const ChipGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final glass = ChoiceStyle.of(context).glass;
    final gap = glass ? 8.0 : 2.0;
    return Theme(
      // Bỏ vùng đệm 48 của chip để các hàng đứng sát nhau, bù chip cao hơn chút.
      data: Theme.of(context).copyWith(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: const VisualDensity(vertical: 1),
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        heightFactor: 1,
        child: ChoiceTray(
          child: Wrap(spacing: gap, runSpacing: gap, children: children),
        ),
      ),
    );
  }
}

/// Một ô chọn (dùng khi không phải chip của Material).
class ChoicePlate extends StatelessWidget {
  const ChoicePlate({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
    this.onDoubleTap,
    this.height,
    this.padding = EdgeInsets.zero,
    this.bare = false,
    this.round = false,
    this.tint,
    this.constraints,
    this.action = false,
  });

  /// Nút bấm (không phải ô chọn): Phẳng là miếng nổi trên rãnh.
  final bool action;

  final bool selected;
  final VoidCallback? onTap;

  /// Bấm nhanh 2 lần (có thì bấm 1 lần chậm khoảng 0,3 giây để phân biệt).
  final VoidCallback? onDoubleTap;
  final Widget child;
  final double? height;
  final EdgeInsetsGeometry padding;

  /// Nằm trong thanh có nền sẵn: ô chưa chọn để trống.
  final bool bare;
  final bool round;
  final Color? tint;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final st = ChoiceStyle.of(context);
    final on = selected || (action && !st.glass);
    final ink = tint ?? st.ink(on);
    final shape = st.border(round: round);
    return Semantics(
      button: true,
      selected: action ? null : selected,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        onDoubleTap: onDoubleTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: height,
          constraints: constraints,
          padding: padding,
          decoration: ShapeDecoration(
              shape: shape, color: st.fill(on, bare: bare, tint: tint)),
          child: IconTheme.merge(
            data: IconThemeData(color: ink, size: 18),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                  color: ink,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w500),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Hàng nút bấm bằng nhau (Nhập / Xuất / Kiểm kê), cùng kiểu với nút chọn.
class ActionRow extends StatelessWidget {
  const ActionRow({super.key, required this.actions});

  final List<({IconData icon, String label, VoidCallback onTap})> actions;

  @override
  Widget build(BuildContext context) => ChoiceTray(
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            spacing: ChoiceStyle.of(context).glass ? 8 : 3,
            children: [
              for (final a in actions)
                Expanded(
                  child: ChoicePlate(
                    selected: false,
                    action: true,
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    onTap: a.onTap,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(a.icon),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(a.label,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// Chọn một trong vài mục trên một hàng, các ô bằng nhau (thay SegmentedButton).
class ChoiceBar<T> extends StatelessWidget {
  const ChoiceBar({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
    this.compact = false,
  });

  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>> onSelectionChanged;

  /// Vừa đủ chữ, thấp hơn (đứng cạnh tiêu đề).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final st = ChoiceStyle.of(context);
    Widget cell(ButtonSegment<T> s) {
      final on = selected.contains(s.value);
      final plate = ChoicePlate(
        selected: on,
        height: compact ? 32 : 38,
        padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 6),
        onTap: on ? null : () => onSelectionChanged({s.value}),
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (s.icon != null) ...[s.icon!, const SizedBox(width: 6)],
            if (s.label != null) Flexible(child: s.label!),
          ],
        ),
      );
      return compact ? plate : Expanded(child: plate);
    }

    return ChoiceTray(
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          spacing: st.gap,
          children: [for (final s in segments) cell(s)],
        ),
      ),
    );
  }
}
