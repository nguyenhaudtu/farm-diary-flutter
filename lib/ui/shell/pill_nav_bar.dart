import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../state/settings/app_settings.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/nav_controller.dart';
import 'tab_icon.dart';

/// Thanh điều hướng điện thoại: tab đang chọn giãn rộng hiện icon + tên
/// trong viên thuốc; tab khác chỉ hiện icon.
///
/// Hiệu năng: chỉ phần này rebuild theo từng khung hình khi vuốt trang
/// (lắng nghe `PageController`), không đụng tới cây widget của các trang.
class PillNavBar extends StatelessWidget {
  const PillNavBar({super.key, required this.nav});

  final NavController nav;

  static const double height = 62;
  static const _tabs = AppTab.values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Consumer(builder: (context, ref, _) {
      final blur = ref.watch(appSettingsProvider.select((s) => s.blur));
      final sigma = ref.watch(appSettingsProvider.select((s) => s.navBlur));
      final opacity =
          ref.watch(appSettingsProvider.select((s) => s.navOpacity));
      final bar = Material(
        color: blur
            ? scheme.surfaceContainer.withValues(alpha: opacity)
            : scheme.surfaceContainer,
        shape: blur
            ? StadiumBorder(
                side: BorderSide(
                    color: scheme.primary.withValues(alpha: 0.55), width: 1.3))
            : StadiumBorder(
                side: BorderSide(
                    color: scheme.primary.withValues(alpha: 0.55), width: 1.3)),
        elevation: blur ? 0 : 3,
        shadowColor: scheme.shadow.withValues(alpha: 0.35),
        clipBehavior: Clip.antiAlias,
        child: _body(context, scheme),
      );
      // Quầng sáng mờ quanh thanh (không có nền đặc phía dưới).
      Widget glow(Widget child) => DecoratedBox(
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              shadows: [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.28),
                  blurRadius: 22,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: child,
          );
      if (!blur || sigma < 0.5) return glow(bar);
      // Làm mờ nền phía sau thanh (tắt được ở Cài đặt → Giao diện).
      return glow(ClipPath(
        clipper: const ShapeBorderClipper(shape: StadiumBorder()),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: bar,
        ),
      ));
    });
  }

  Widget _body(BuildContext context, ColorScheme scheme) {
    return SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            const pad = 8.0;
            final inner = constraints.maxWidth - pad * 2;
            final n = _tabs.length;
            final extra = math.min(84.0, inner * 0.32);
            final base = (inner - extra) / n;

            double pageAtDx(double dx) => (dx - pad) / inner * n - 0.5;

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              // Trượt ngón tay dọc thanh: chỉ di chuyển pill, nhấc tay mới
              // chuyển trang (tránh dựng trang theo từng icon đi qua).
              onHorizontalDragStart: (d) {
                HapticFeedback.selectionClick();
                nav.dragUpdate(pageAtDx(d.localPosition.dx));
              },
              onHorizontalDragUpdate: (d) {
                final before = nav.dragPage.value?.round();
                nav.dragUpdate(pageAtDx(d.localPosition.dx));
                if (nav.dragPage.value?.round() != before) {
                  HapticFeedback.selectionClick();
                }
              },
              onHorizontalDragEnd: (_) => nav.dragEnd(),
              onHorizontalDragCancel: nav.dragCancel,
              child: AnimatedBuilder(
                animation: nav.pillListenable,
                builder: (context, _) => _buildBar(
                  context,
                  scheme: scheme,
                  page: nav.page,
                  dragging: nav.dragPage.value != null,
                  base: base,
                  extra: extra,
                  pad: pad,
                ),
              ),
            );
          },
        ),
      );
  }

  Widget _buildBar(
    BuildContext context, {
    required ColorScheme scheme,
    required double page,
    required bool dragging,
    required double base,
    required double extra,
    required double pad,
  }) {
    final n = _tabs.length;
    final p = page.clamp(0.0, (n - 1).toDouble());

    // Độ "đang chọn" của từng tab (0..1), tổng luôn = 1.
    final active = [
      for (var i = 0; i < n; i++) math.max(0.0, 1 - (p - i).abs()),
    ];
    final widths = [for (final a in active) base + extra * a];
    final lefts = <double>[];
    var x = pad;
    for (final w in widths) {
      lefts.add(x);
      x += w;
    }

    final i0 = p.floor().clamp(0, n - 1);
    final i1 = math.min(i0 + 1, n - 1);
    final f = p - i0;
    final pillLeft = lerpDouble(lefts[i0], lefts[i1], f)!;
    final pillWidth = lerpDouble(widths[i0], widths[i1], f)!;
    const pillH = AppTheme.pillHeight;

    return Stack(
      children: [
        Positioned(
          left: pillLeft,
          width: pillWidth,
          top: (height - pillH) / 2,
          height: pillH,
          child: AnimatedScale(
            scale: dragging ? 1.06 : 1,
            duration: const Duration(milliseconds: 140),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(pillH / 2),
              ),
            ),
          ),
        ),
        for (var i = 0; i < n; i++)
          Positioned(
            left: lefts[i],
            width: widths[i],
            top: 0,
            bottom: 0,
            child: _NavSlot(
              tab: _tabs[i],
              activeness: active[i],
              selected: (p - i).abs() < 0.5,
              onTap: () {
                HapticFeedback.selectionClick();
                nav.goToIndex(i);
              },
            ),
          ),
      ],
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({
    required this.tab,
    required this.activeness,
    required this.selected,
    required this.onTap,
  });

  final AppTab tab;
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
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ClipRect(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TabIcon(tab: tab, active: selected, color: color),
              if (activeness > 0.001) ...[
                SizedBox(width: 6 * activeness),
                // Bề rộng chữ co giãn liên tục theo độ chọn → icon không
                // bị nhảy khi chữ xuất hiện / biến mất.
                Flexible(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: activeness,
                    child: Opacity(
                      opacity: activeness,
                      child: Text(
                        tab.label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: TextStyle(
                          color: color,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
