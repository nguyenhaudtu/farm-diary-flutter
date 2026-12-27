
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/breakpoints.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/bars_visibility.dart';
import '../../state/navigation/nav_controller.dart';
import '../../state/layout/overview_layout.dart';
import '../../state/settings/app_settings.dart';
import '../widgets/auto_hide_bar.dart' show TapHide;
import '../widgets/glass.dart';
import '../widgets/function_strip.dart';
import '../widgets/sync_dot.dart';
import 'quick_add.dart';
import 'shell_tools.dart';
import 'tab_icon.dart';
import '../../core/i18n/i18n.dart';

/// Phần hiển thị của cột nút.
enum RailMode {
  /// Màn rộng: công cụ (icon + tên) + 4 tab + đổi cạnh + nút Thêm.
  full,

  /// Điện thoại xoay ngang: chỉ cột công cụ (+ đổi cạnh).
  tools,

  /// Điện thoại xoay ngang: chỉ 4 tab + nút Thêm.
  nav,
}

/// Cụm điều hướng dọc màn rộng: viên thuốc nổi, viền + quầng sáng mềm theo màu
/// giao diện, bo cong hai đầu ôm sát nút Thêm. Cao bằng khung bên phải (dưới
/// thanh tiêu đề), các nhóm dàn đều. Chạm giữ rồi vuốt dọc trên cụm tab để đổi
/// trang.
///
/// Điện thoại xoay ngang tách làm hai cột ([RailMode.tools] / [RailMode.nav]).
class SideRail extends ConsumerWidget {
  const SideRail({
    super.key,
    required this.nav,
    required this.side,
    this.mode = RailMode.full,
  });

  final NavController nav;
  final NavSide side;
  final RailMode mode;

  static const double width = 90;

  static double widthOf(RailMode m) => switch (m) {
        RailMode.full => 90,
        RailMode.tools => 56,
        RailMode.nav => 64,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final full = mode == RailMode.full;
    final tools = ref.watch(orderedToolsProvider).length;
    final glow = full ? 14.0 : 8.0;
    final margin = full ? 12.0 : 6.0;

    Widget pill(Widget child) => GlassPill(glow: glow, child: child);

    return SafeArea(
      left: side == NavSide.left,
      right: side == NavSide.right,
      top: false,
      child: SizedBox(
        width: widthOf(mode),
        child: Padding(
          padding: EdgeInsets.fromLTRB(margin, 10, margin, 18),
          child: _WithEditPill(
            nav: nav,
            enabled: full,
            child: LayoutBuilder(builder: (context, c) {
            final h = c.maxHeight;
            // Màn dọc: gọn (icon), bám đáy, tối đa nửa màn hình.
            final portrait = full &&
                MediaQuery.sizeOf(context).height >
                    MediaQuery.sizeOf(context).width;
            final dense = !full || portrait || h < 780;
            final toolsPart = mode != RailMode.nav;
            final navPart = mode != RailMode.tools;
            final tile = dense ? 46.0 : 54.0;
            double needFor(double tabH) =>
                (toolsPart ? tools * (tile + 4) : 0) +
                (mode == RailMode.tools ? 22 : 0) +
                (navPart ? (full ? tabH : 40.0) * AppTab.values.length : 0) +
                (full ? (dense ? 8 : 16) + SyncDot.sizeOf(12) : 0) +
                (navPart ? (dense ? 46 : 54) : 0) +
                (mode != RailMode.nav ? 36 : 0) +
                10 + 6;
            Widget groups(bool even) => Column(
                  mainAxisSize: even ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: even
                      ? MainAxisAlignment.spaceEvenly
                      : MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Điện thoại xoay ngang: tên trang nhỏ nằm đầu cột công cụ.
                    if (mode == RailMode.tools) _RailTitle(nav: nav),
                    if (toolsPart)
                      _ToolColumn(dense: dense, labels: full && !portrait),
                    if (full)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: dense ? 4 : 8),
                        child: const Divider(height: 1),
                      ),
                    if (navPart)
                      _TabList(
                          nav: nav,
                          dense: dense,
                          compact: !full || portrait),
                    if (full) SizedBox(height: dense ? 2 : 4),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      if (mode != RailMode.nav)
                        _SwapButton(side: side, dense: dense),
                      if (navPart) ...[
                        SizedBox(height: portrait ? 8 : 2),
                        QuickAddButton(size: dense ? 44 : 50),
                      ],
                    ]),
                  ],
                );
            // Nút trạng thái đồng bộ ghim đầu thanh, ngoài phần dàn đều.
            Widget content(bool even) {
              final body = groups(even);
              if (!full) return body;
              return Column(
                mainAxisSize: even ? MainAxisSize.max : MainAxisSize.min,
                children: [
                  const SyncDot(pad: 12),
                  if (even) Expanded(child: body) else body,
                ],
              );
            }
            const pad = EdgeInsets.fromLTRB(6, 6, 6, 6);
            if (portrait) {
              return Column(children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: _PageStrip(nav: nav),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(context).height * 0.5)
                          .clamp(0.0, h)),
                  child: pill(SingleChildScrollView(
                      primary: false,
                      reverse: true,
                      padding: pad,
                      child: content(false))),
                ),
              ]);
            }
            if (full) {
              return SizedBox(
                height: h,
                child: pill(Padding(
                  padding: pad,
                  child: _RailBody(nav: nav, side: side, height: h - 12),
                )),
              );
            }
            final need = needFor(dense ? 52.0 : 62.0);
            return SizedBox(
              height: h,
              // Ước lượng có sai số vài px (chữ, viền) → chừa 16 px.
              child: pill(need + 16 <= h
                  ? Padding(padding: pad, child: content(true))
                  : SingleChildScrollView(
                      primary: false, padding: pad, child: content(false))),
            );
          })),
        ),
      ),
    );
  }
}

/// Màn lớn đặt dọc: cột nút chức năng của trang đang xem, trên thanh điều hướng.
class _PageStrip extends ConsumerWidget {
  const _PageStrip({required this.nav});

  final NavController nav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strips = ref.watch(railStripsProvider);
    return ValueListenableBuilder<int>(
      valueListenable: nav.currentIndex,
      builder: (context, i, _) => ValueListenableBuilder<StripPlacement?>(
        valueListenable: strips[AppTab.values[i]]!,
        builder: (context, v, _) => v == null
            ? const SizedBox.shrink()
            : TapHide(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: v.strip,
                ),
              ),
      ),
    );
  }
}

/// Thanh điều hướng màn ngang. Từ trên xuống: đồng bộ, công cụ, nút chức năng
/// của trang (icon + tên), 4 tab, đổi cạnh, nút Thêm. Phần điều hướng (4 tab,
/// đổi cạnh, nút Thêm) luôn chiếm 45–60% chiều cao. Nút chức năng ở giữa, cần
/// thêm chỗ thì lấn lên công cụ: công cụ mất tên, rồi thu vào nút ba chấm cạnh
/// nút đồng bộ; cuối cùng mới cuộn. Mọi thay đổi kích thước đều có hiệu ứng.
class _RailBody extends ConsumerWidget {
  const _RailBody(
      {required this.nav, required this.side, required this.height});

  final NavController nav;
  final NavSide side;
  final double height;

  static const navMin = 0.45, navMax = 0.60;
  static const _anim = Duration(milliseconds: 280);
  static const _curve = Curves.easeOutCubic;
  static const double _dotH = 36;

  /// Cao một nút công cụ: thoáng có tên / gọn có tên / chỉ icon / ẩn.
  static const double _toolRoomy = 59, _toolNamed = 55, _toolIcon = 38;

  /// (cao một công cụ, cao một nút chức năng), ưu tiên từ thoáng tới chật.
  static const _steps = [
    (_toolRoomy, 48.0),
    (_toolNamed, 44.0),
    (_toolNamed, 40.0),
    (_toolNamed, 36.0),
    (_toolIcon, 44.0),
    (_toolIcon, 40.0),
    (_toolIcon, 36.0),
    (0.0, 48.0),
    (0.0, 44.0),
    (0.0, 40.0),
    (0.0, 36.0),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strips = ref.watch(railStripsProvider);
    final tapHide = ref.watch(barsTapHiddenProvider);
    final tools = ref.watch(orderedToolsProvider);
    final roomy = height >= 860;
    final swapH = roomy ? 40.0 : 32.0;
    final addH = roomy ? 50.0 : 44.0;
    final extra = swapH + 2 + addH;
    // Màn quá thấp: ô tab không dưới 44 để còn đọc được tên.
    final low = math.max(height * navMin, 44.0 * AppTab.values.length + extra);
    return ValueListenableBuilder<int>(
      valueListenable: nav.currentIndex,
      builder: (context, i, _) => ValueListenableBuilder<StripPlacement?>(
        valueListenable: strips[AppTab.values[i]]!,
        builder: (context, v, _) => ValueListenableBuilder<bool>(
        valueListenable: tapHide,
        builder: (context, tapHidden, _) {
          final strip = v?.strip;
          final items = strip is FunctionStrip && !tapHidden
              ? strip.railItems
              : const <StripAction>[];
          double toolsH(double tool) =>
              tool == 0 ? 0 : tools.length * tool + _RailLine.height;
          final room = height - _dotH - _RailLine.height;
          final (tool, item) = _steps.firstWhere(
              (s) => toolsH(s.$1) + _stripHeight(items, s.$2) + low <= room,
              orElse: () => _steps.last);
          final hidden = tool == 0 && tools.isNotEmpty;
          // Còn dư chỗ thì ô tab cao thêm (tới 84), vẫn trong 45–60%.
          final navH = math.min(
              room - toolsH(tool) - _stripHeight(items, item),
              84.0 * AppTab.values.length + extra);
          final maxNav = math.max(low, height * navMax);
          // Trang không có nút chức năng: bỏ khoảng giữa, công cụ và các tab
          // giãn đều cho kín thanh.
          final navTarget = (items.isEmpty
                  ? math.min(maxNav, 100.0 * AppTab.values.length + extra)
                  : navH)
              .clamp(low, maxNav)
              .toDouble();
          final toolTarget = items.isEmpty && !hidden
              ? math.max(toolsH(tool), room - navTarget)
              : toolsH(tool);

          return TweenAnimationBuilder<Offset>(
            // dx = cao phần công cụ, dy = cao phần điều hướng.
            tween: Tween(end: Offset(toolTarget, navTarget)),
            duration: _anim,
            curve: _curve,
            builder: (context, o, strip) {
              final nh = o.dy.clamp(extra + 40, math.max(extra + 40, room));
              final th = o.dx.clamp(0.0, math.max(0.0, room - nh));
              return Column(
                children: [
                  SizedBox(
                    height: _dotH,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SyncDot(),
                        AnimatedSize(
                          duration: _anim,
                          curve: _curve,
                          child: hidden
                              ? _ToolsMenu(tools: tools)
                              : const SizedBox(height: 36),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: th.toDouble(),
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: AnimatedOpacity(
                          duration: _anim,
                          opacity: hidden ? 0 : 1,
                          child: th < 1
                              ? const SizedBox.shrink()
                              : Column(children: [
                                  _ToolColumn(
                                      dense: tool != _toolRoomy,
                                      labels: tool != _toolIcon && !hidden,
                                      gap: math.max(0, th - toolsH(tool)) /
                                          (tools.length + 1)),
                                  if (items.isNotEmpty) const _RailLine(),
                                ]),
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: strip!),
                  const _RailLine(),
                  _TabList(
                    nav: nav,
                    dense: !roomy,
                    compact: false,
                    height: (nh - extra) / AppTab.values.length,
                  ),
                  SizedBox(
                      height: swapH,
                      child: _SwapButton(side: side, dense: !roomy)),
                  const SizedBox(height: 2),
                  QuickAddButton(size: addH),
                ],
              );
            },
            child: Center(
              // Đổi trang: cụm nút cũ mờ đi, cụm mới hiện ra; cùng trang mà
              // thêm / bớt nút thì cụm giãn ra / thu lại.
              child: AnimatedSwitcher(
                duration: _anim,
                child: SingleChildScrollView(
                  key: ValueKey(i),
                  primary: false,
                  child: AnimatedSize(
                    duration: _anim,
                    curve: _curve,
                    child: Column(children: [
                      for (final a in items)
                        _RailAction(action: a, height: item),
                    ]),
                  ),
                ),
              ),
            ),
          );
        },
        ),
      ),
    );
  }

  static double _stripHeight(List<StripAction> items, double h) => items.fold(
      0, (s, a) => s + (a.icon == null && a.text == null ? _RailLine.height : h));
}

class _RailLine extends StatelessWidget {
  const _RailLine();

  static const double height = 9;

  @override
  Widget build(BuildContext context) => const Divider(height: height);
}

/// Một nút chức năng trong thanh điều hướng: icon + tên, tô nền khi đang chọn.
class _RailAction extends StatelessWidget {
  const _RailAction({required this.action, required this.height});

  final StripAction action;
  final double height;

  @override
  Widget build(BuildContext context) {
    final a = action;
    if (a.icon == null && a.text == null) return const _RailLine();
    final scheme = Theme.of(context).colorScheme;
    var fg = a.color ??
        (a.on ? scheme.onPrimaryContainer : scheme.onSurfaceVariant);
    if (a.onTap == null) fg = fg.withValues(alpha: 0.38);
    final weight = a.on ? FontWeight.w700 : FontWeight.w500;
    final Widget body = a.text != null
        ? Text(a.text!,
            textAlign: TextAlign.center,
            maxLines: 3,
            style: TextStyle(
                fontSize: 11.5,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface))
        : Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(a.icon, size: height >= 44 ? 20 : 18, color: fg),
            const SizedBox(height: 1),
            Text(a.label,
                maxLines: 1,
                style: TextStyle(
                    fontSize: 10.5, height: 1.2, fontWeight: weight, color: fg)),
          ]);
    return Tooltip(
      message: a.tip,
      child: Semantics(
        button: true,
        selected: a.on,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Material(
            color: !a.on
                ? Colors.transparent
                : a.color?.withValues(alpha: 0.2) ?? scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: a.onTap,
              child: AnimatedContainer(
                duration: _RailBody._anim,
                curve: _RailBody._curve,
                height: height - 2,
                width: double.infinity,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(fit: BoxFit.scaleDown, child: body),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hàng công cụ đang ẩn vì hết chỗ: nút ba chấm mở danh sách công cụ.
class _ToolsMenu extends ConsumerWidget {
  const _ToolsMenu({required this.tools});

  final List<ShellTool> tools;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox(
        width: 26,
        height: 36,
        child: PopupMenuButton<ShellTool>(
          tooltip: 'Công cụ'.tr,
          padding: EdgeInsets.zero,
          icon: const Icon(Icons.more_horiz_rounded, size: 20),
          onSelected: (t) => runShellTool(context, ref, t),
          itemBuilder: (_) => [
            for (final t in tools)
              PopupMenuItem(
                value: t,
                child: Row(children: [
                  Icon(t.icon, size: 20),
                  const SizedBox(width: 12),
                  Text(t.label),
                ]),
              ),
          ],
        ),
      );
}

/// Đang chỉnh Tổng quan: hai nút Thêm widget / Xong nằm trên thanh điều hướng,
/// bấm Xong thì ẩn.
class _WithEditPill extends ConsumerWidget {
  const _WithEditPill(
      {required this.nav, required this.enabled, required this.child});

  final NavController nav;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editing = enabled && ref.watch(ovEditingProvider);
    return ValueListenableBuilder<int>(
      valueListenable: nav.currentIndex,
      child: child,
      builder: (context, i, child) {
        final show = editing && AppTab.values[i] == AppTab.today;
        final h = ref.read(ovEditHandlersProvider);
        final portrait = Breakpoints.isPortraitWide(MediaQuery.sizeOf(context));
        final pill = Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GlassPill(
            radius: 26,
            glow: 12,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _RailAction(
                  height: 46,
                  action: StripAction(Icons.add_rounded, 'Thêm widget'.tr,
                      () => h.addWidget?.call()),
                ),
                _RailAction(
                  height: 46,
                  action: StripAction(
                      Icons.check_rounded, 'Xong'.tr, () => h.done?.call(),
                      on: true),
                ),
              ]),
            ),
          ),
        );
        return Column(
          children: [
            AnimatedSize(
              duration: _RailBody._anim,
              curve: _RailBody._curve,
              alignment: Alignment.topCenter,
              child: show && !portrait
                  ? pill
                  : const SizedBox(width: double.infinity),
            ),
            Expanded(child: child!),
          ],
        );
      },
    );
  }
}

/// Tên trang đang xem, chữ nhỏ (đầu cột công cụ khi điện thoại xoay ngang).
class _RailTitle extends StatelessWidget {
  const _RailTitle({required this.nav});

  final NavController nav;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: nav.currentIndex,
      builder: (context, i, _) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            AppTab.values[i].label,
            maxLines: 1,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: scheme.primary),
          ),
        ),
      ),
    );
  }
}
/// Nút đổi cạnh cụm điều hướng, nằm sát nút Thêm.
class _SwapButton extends ConsumerWidget {
  const _SwapButton({required this.side, required this.dense});

  final NavSide side;
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: IconButton(
        tooltip: 'Chuyển cụm điều hướng sang {0}'.trf([side.flipped.label.toLowerCase()]),
        visualDensity: dense
            ? const VisualDensity(horizontal: -4, vertical: -4)
            : VisualDensity.compact,
        iconSize: 20,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        onPressed: () {
          HapticFeedback.selectionClick();
          ref.read(appSettingsProvider.notifier).toggleNavSide();
        },
        icon: const Icon(Icons.swap_horiz_rounded),
      ),
    );
  }
}

/// Thanh công cụ xếp dọc: nút tròn + tên (màn dọc: chỉ icon).
class _ToolColumn extends ConsumerWidget {
  const _ToolColumn(
      {required this.dense, required this.labels, this.gap = 0});

  /// Giãn thêm trên mỗi nút.
  final double gap;

  final bool dense;
  final bool labels;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tools = ref.watch(orderedToolsProvider);
    final scheme = Theme.of(context).colorScheme;
    final circle = dense ? 30.0 : 34.0;
    return Column(
      children: [
        for (var i = 0; i < tools.length; i++)
          Padding(
            padding: EdgeInsets.only(top: gap + (i == 0 ? 0 : 4)),
            child: ToolHold(
              message: tools[i].label,
              tool: tools[i],
              axis: Axis.vertical,
              gap: 4,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => runShellTool(context, ref, tools[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: circle,
                        height: circle,
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(tools[i].icon,
                            size: circle * 0.55,
                            color: scheme.onSecondaryContainer),
                      ),
                      if (labels)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            tools[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
/// 6 tab: ô vuông bo, icon + chữ dưới; viên nền trượt dọc theo
/// `PageController.page`. Chạm giữ rồi vuốt dọc: chỉ di chuyển viên nền, nhấc
/// tay mới chuyển trang.
class _TabList extends StatelessWidget {
  const _TabList(
      {required this.nav,
      required this.dense,
      required this.compact,
      this.height});

  final NavController nav;
  final bool dense;

  /// Cao một ô tab (null = theo [compact], [dense]).
  final double? height;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const tabs = AppTab.values;
    final itemHeight = height ?? (compact ? 40.0 : (dense ? 52.0 : 62.0));
    double pageAt(double dy) => dy / itemHeight - 0.5;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (d) {
        HapticFeedback.selectionClick();
        nav.dragUpdate(pageAt(d.localPosition.dy));
      },
      onVerticalDragUpdate: (d) {
        final before = nav.dragPage.value?.round();
        nav.dragUpdate(pageAt(d.localPosition.dy));
        if (nav.dragPage.value?.round() != before) {
          HapticFeedback.selectionClick();
        }
      },
      onVerticalDragEnd: (_) => nav.dragEnd(),
      onVerticalDragCancel: nav.dragCancel,
      child: SizedBox(
        height: itemHeight * tabs.length,
        child: AnimatedBuilder(
          animation: nav.pillListenable,
          builder: (context, _) {
            final p = nav.page.clamp(0.0, tabs.length - 1.0);
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: p * itemHeight + 2,
                  height: itemHeight - 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
                for (var i = 0; i < tabs.length; i++)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: i * itemHeight,
                    height: itemHeight,
                    child: _RailItem(
                      tab: tabs[i],
                      compact: compact,
                      activeness: (1 - (p - i).abs()).clamp(0.0, 1.0),
                      selected: (p - i).abs() < 0.5,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        nav.tapIndex(i);
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.tab,
    required this.compact,
    required this.activeness,
    required this.selected,
    required this.onTap,
  });

  final AppTab tab;
  final bool compact;
  final double activeness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = Color.lerp(
      scheme.onSurfaceVariant,
      scheme.onPrimaryContainer,
      activeness,
    )!;
    final item = Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TabIcon(tab: tab, active: selected, color: color),
            if (!compact) ...[
            const SizedBox(height: 3),
            Text(
              tab.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            ],
          ],
        ),
      ),
    );
    return compact ? Tooltip(message: tab.label, child: item) : item;
  }
}






