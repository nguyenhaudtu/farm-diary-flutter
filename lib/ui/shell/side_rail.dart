import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/navigation/app_tab.dart';
import '../../state/navigation/nav_controller.dart';
import '../../state/settings/app_settings.dart';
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
    final scheme = Theme.of(context).colorScheme;
    final full = mode == RailMode.full;
    final tools = ref.watch(orderedToolsProvider).length;
    // Độ mờ / blur giống thanh pill điện thoại (Cài đặt › Giao diện).
    final blur = ref.watch(appSettingsProvider.select((s) => s.blur));
    final sigma = ref.watch(appSettingsProvider.select((s) => s.navBlur));
    final opacity = ref.watch(appSettingsProvider.select((s) => s.navOpacity));
    final glow = full ? 14.0 : 8.0;
    final margin = full ? 12.0 : 6.0;

    Widget pill(Widget child) {
      Widget m = Material(
        color: blur
            ? scheme.surfaceContainer.withValues(alpha: opacity)
            : scheme.surfaceContainer,
        shape: StadiumBorder(
            side: BorderSide(
                color: scheme.primary.withValues(alpha: 0.55), width: 1.3)),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
      if (blur && sigma >= 0.5) {
        m = ClipPath(
          clipper: const ShapeBorderClipper(shape: StadiumBorder()),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: m,
          ),
        );
      }
      // Quầng sáng mờ dần theo màu giao diện (chừa đủ lề để không bị cắt).
      return DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          shadows: [
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.26),
              blurRadius: glow,
            ),
          ],
        ),
        child: m,
      );
    }

    return SafeArea(
      left: side == NavSide.left,
      right: side == NavSide.right,
      top: false,
      child: SizedBox(
        width: widthOf(mode),
        child: Padding(
          padding: EdgeInsets.fromLTRB(margin, 10, margin, 18),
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
                (full ? (dense ? 8 : 16) : 0) +
                (navPart ? (dense ? 46 : 54) : 0) +
                (mode != RailMode.nav ? 36 : 0) +
                10 + 6;
            // 6 tab: thiếu chỗ một chút thì thu ô tab cho vừa, khỏi phải cuộn.
            final tight = full && !portrait && dense && needFor(52) + 16 > h;
            Widget content(bool even) => Column(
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
                          tight: tight,
                          compact: !full || portrait),
                    if (full) SizedBox(height: dense ? 2 : 4),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      if (mode != RailMode.nav)
                        _SwapButton(side: side, dense: dense),
                      if (navPart) ...[
                        const SizedBox(height: 2),
                        QuickAddButton(size: dense ? 44 : 50),
                      ],
                    ]),
                  ],
                );
            const pad = EdgeInsets.fromLTRB(6, 10, 6, 6);
            if (portrait) {
              return Align(
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(context).height * 0.5)
                          .clamp(0.0, h)),
                  child: pill(SingleChildScrollView(
                      primary: false,
                      reverse: true,
                      padding: pad,
                      child: content(false))),
                ),
              );
            }
            final need = needFor(tight ? 44.0 : (dense ? 52.0 : 62.0));
            return SizedBox(
              height: h,
              // Ước lượng có sai số vài px (chữ, viền) → chừa 16 px.
              child: pill(need + 16 <= h
                  ? Padding(padding: pad, child: content(true))
                  : SingleChildScrollView(
                      primary: false, padding: pad, child: content(false))),
            );
          }),
        ),
      ),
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
  const _ToolColumn({required this.dense, required this.labels});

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
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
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
      this.tight = false});

  final NavController nav;
  final bool dense;

  /// Màn thấp: ô tab thấp hơn (44) để cả cột vừa, không phải cuộn.
  final bool tight;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const tabs = AppTab.values;
    final itemHeight = compact ? 40.0 : (tight ? 44.0 : (dense ? 52.0 : 62.0));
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
                        nav.goToIndex(i);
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






