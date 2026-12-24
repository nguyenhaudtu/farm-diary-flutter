import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import 'pill_segmented.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';
import '../../state/navigation/app_tab.dart';

/// Một nút icon của cột chức năng (hoặc đường ngăn cách).
class StripAction {
  const StripAction(this.icon, this.tip, this.onTap,
      {this.on = false, this.color, String? label})
      : text = null,
        label = label ?? tip;
  const StripAction.divider()
      : icon = null,
        text = null,
        color = null,
        tip = '',
        label = '',
        onTap = null,
        on = false;

  /// Nhãn chữ nhỏ (vd kỳ đang xem), tự thu vừa bề ngang cột.
  const StripAction.text(String this.text, this.tip, this.onTap)
      : icon = null,
        color = null,
        label = '',
        on = false;

  final IconData? icon;
  final String tip;

  /// Tên ngắn dưới icon khi cột nằm trong thanh điều hướng (mặc định = [tip]).
  final String label;
  final VoidCallback? onTap;
  final String? text;

  /// Màu riêng của nút (vd trạng thái ca); null = theo giao diện.
  final Color? color;
  final bool on;
}

/// Cột icon đang được đăng ký lên khung Master–Detail (nằm ở mép ngoài cùng,
/// sát thanh điều hướng, kể cả khi khung chi tiết bên phải mở).
typedef StripPlacement = ({Widget strip, bool onLeft});

/// Ô chứa cột icon; đánh dấu đã hủy để lệnh trễ không ghi vào nữa.
class StripValue extends ValueNotifier<StripPlacement?> {
  StripValue() : super(null);
  bool dead = false;

  @override
  void dispose() {
    dead = true;
    super.dispose();
  }
}

/// Màn lớn: nút chức năng của từng trang do SideRail hiện (trang đang xem) —
/// màn dọc: cột riêng ngay trên thanh; màn ngang: nằm trong thanh, có tên.
final railStripsProvider = Provider<Map<AppTab, StripValue>>((ref) {
  final m = {for (final t in AppTab.values) t: StripValue()};
  ref.onDispose(() {
    for (final v in m.values) {
      v.dispose();
    }
  });
  return m;
});

/// Khung Master–Detail cấp chỗ cho trang đặt cột icon ra mép ngoài.
class StripSlot extends InheritedWidget {
  const StripSlot({super.key, required this.notifier, required super.child});

  final StripValue notifier;

  static StripValue? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StripSlot>()?.notifier;

  @override
  bool updateShouldNotify(StripSlot old) => false;
}

/// Đăng ký [strip] lên [StripSlot] (sau khung hình, tránh setState khi dựng).
class StripPublisher extends StatefulWidget {
  const StripPublisher({
    super.key,
    required this.notifier,
    required this.strip,
    required this.onLeft,
    required this.child,
  });

  final StripValue notifier;
  final Widget strip;
  final bool onLeft;
  final Widget child;

  @override
  State<StripPublisher> createState() => _StripPublisherState();
}

class _StripPublisherState extends State<StripPublisher> {
  Widget? _published;

  void _publish() {
    final s = widget.strip;
    _published = s;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!widget.notifier.dead && identical(_published, s)) {
        widget.notifier.value = (strip: s, onLeft: widget.onLeft);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _publish();
  }

  @override
  void didUpdateWidget(StripPublisher old) {
    super.didUpdateWidget(old);
    // Đổi chỗ đặt (xoay ngang ↔ dọc): gỡ khỏi chỗ cũ, tránh hiện hai cột.
    if (old.notifier != widget.notifier) _retract(old.notifier, _published);
    _publish();
  }

  void _retract(StripValue n, Widget? mine) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!n.dead && n.value != null && identical(n.value!.strip, mine)) {
        n.value = null;
      }
    });
  }

  @override
  void dispose() {
    final mine = _published;
    _published = null;
    _retract(widget.notifier, mine);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Cột nút icon gọn của thanh chức năng (điện thoại xoay ngang), chia theo cụm:
/// cụm trên = các tab con (Tuần / Tháng / Ca làm…), cụm dưới = bộ lọc / kỳ.
/// Bộ lọc mở ra trong hộp thoại nhỏ (giữ nguyên giao diện thanh ngang).
class FunctionStrip extends StatelessWidget {
  const FunctionStrip({
    super.key,
    this.bar,
    this.filter,
    this.barActions,
    this.filterActions,
    this.onLeft = true,
    this.inRail = false,
  });

  /// Nằm trong cột thanh điều hướng (màn dọc): rộng bằng thanh, không lề.
  final bool inRail;

  /// Nếu có: thay cho nút mở popup / dạng PillSegmented, các nút hiện thẳng.
  final List<StripAction>? barActions;
  final List<StripAction>? filterActions;

  /// Cột nằm cạnh trái (sát thanh điều hướng bên trái) hay cạnh phải.
  final bool onLeft;
  final Widget? bar;
  final Widget? filter;

  /// Các nút theo thứ tự hiện trong thanh điều hướng (màn ngang).
  List<StripAction> get railItems => [
        ...?barActions,
        if ((barActions ?? const []).isNotEmpty &&
            (filterActions ?? const []).isNotEmpty)
          const StripAction.divider(),
        ...?filterActions,
      ];

  static IconData iconFor(String label) =>
      {
        'Tuần'.tr: Icons.view_week_outlined,
        'Tháng'.tr: Icons.calendar_month_outlined,
        'Ca làm'.tr: Icons.event_note_outlined,
        'Thống kê'.tr: Icons.bar_chart_rounded,
        'Công'.tr: Icons.groups_outlined,
        'Chi phí'.tr: Icons.receipt_long_outlined,
        'Phân thuốc'.tr: Icons.science_outlined,
        'Vật tư'.tr: Icons.handyman_outlined,
        'Ngày'.tr: Icons.today_outlined,
        'Tiền chi'.tr: Icons.payments_outlined,
        'Tổng kết mùa'.tr: Icons.emoji_events_outlined,
      }[label] ??
      Icons.label_outline_rounded;

  void _show(BuildContext context, String title, Widget w) {
    showAppDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Text(title,
                        style: Theme.of(ctx)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  w,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget btn(IconData icon, String tip, VoidCallback? onTap,
            {bool on = false, Color? color}) =>
        IconButton(
          tooltip: tip,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
          iconSize: 20,
          isSelected: on,
          style: color != null
              ? IconButton.styleFrom(
                  backgroundColor: on ? color.withValues(alpha: 0.24) : null,
                  foregroundColor: color)
              : on
                  ? IconButton.styleFrom(
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer)
                  : null,
          onPressed: onTap,
          icon: Icon(icon),
        );

    Widget act(StripAction a) => a.text != null
        ? Tooltip(
            message: a.tip,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: a.onTap,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    // Nhãn dài (tên vụ) xuống dòng thay vì thu quá nhỏ.
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 52),
                      child: Text(a.text!,
                          maxLines: 3,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface)),
                    ),
                  ),
                ),
              ),
            ),
          )
        : a.icon == null
        ? const SizedBox(width: 28, child: Divider(height: 14, thickness: 1))
        : btn(a.icon!, a.tip, a.onTap, on: a.on, color: a.color);
    final b = bar;
    final cluster1 = <Widget>[
      if (barActions != null)
        for (final a in barActions!) act(a)
      else if (b is PillSegmented)
        for (final (i, l) in b.labels.indexed)
          btn(b.icons != null && i < b.icons!.length ? b.icons![i] : iconFor(l),
              l, () => b.onChanged(i),
              on: i == b.index)
      else if (b != null)
        btn(Icons.view_agenda_outlined, 'Chế độ xem'.tr,
            () => _show(context, 'Chế độ xem'.tr, b)),
    ];
    final cluster2 = <Widget>[
      if (filterActions != null)
        for (final a in filterActions!) act(a)
      else if (filter != null)
        btn(Icons.tune_rounded, 'Bộ lọc / thời gian'.tr,
            () => _show(context, 'Bộ lọc / thời gian'.tr, filter!)),
    ];
    return Padding(
      padding: inRail
          ? EdgeInsets.zero
          : onLeft
          ? const EdgeInsets.fromLTRB(4, 12, 0, 12)
          : const EdgeInsets.fromLTRB(0, 12, 4, 12),
      child: GlassPill(
        radius: 26,
        glow: 12,
        // Thêm / bớt nút: thanh trượt giãn ra / thu lại vừa đủ, không chớp.
        child: AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
            child: SizedBox(
              width: inRail ? double.infinity : null,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...cluster1,
                if (cluster1.isNotEmpty && cluster2.isNotEmpty)
                  const SizedBox(
                      width: 28, child: Divider(height: 14, thickness: 1)),
                ...cluster2,
              ],
            ),
            ),
          ),
        ),
      ),
    );
  }
}
