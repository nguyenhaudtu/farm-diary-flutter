import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/settings/app_settings.dart';
import '../../core/theme/app_theme.dart';

/// Nền fade nhẹ cho các thanh nổi (thanh chức năng, thanh lọc, ô tìm kiếm Cài
/// đặt): trong suốt ở trên, đậm dần xuống dưới theo màu nền giao diện Sáng / Tối.
/// Không blur, không khối nền trơn.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.child, this.topRadius = 0});

  final Widget child;
  final double topRadius;

  @override
  Widget build(BuildContext context) {
    final bg = AppTheme.page(Theme.of(context));
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            bg.withValues(alpha: 0),
            bg.withValues(alpha: 0.72),
            bg.withValues(alpha: 0.9),
          ],
          stops: const [0, 0.35, 1],
        ),
      ),
      child: child,
    );
  }
}

/// Viên thuốc kính cùng kiểu thanh điều hướng 4 tab: viền màu giao diện, tỏa
/// nhẹ, blur / độ trong suốt theo Cài đặt › Điều hướng. Dùng cho thanh tìm
/// kiếm và nút Home ở Cài đặt.
class NavPillSurface extends ConsumerWidget {
  const NavPillSurface({super.key, required this.child, this.height = 52});

  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final blur = ref.watch(appSettingsProvider.select((s) => s.blur));
    final sigma = ref.watch(appSettingsProvider.select((s) => s.navBlur));
    final opacity = ref.watch(appSettingsProvider.select((s) => s.navOpacity));
    final bar = Material(
      color: blur
          ? scheme.surfaceContainer.withValues(alpha: opacity)
          : scheme.surfaceContainer,
      shape: StadiumBorder(
          side: BorderSide(
              color: scheme.primary.withValues(alpha: 0.55), width: 1.3)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(height: height, child: child),
    );
    final Widget body = (!blur || sigma < 0.5)
        ? bar
        : ClipPath(
            clipper: const ShapeBorderClipper(shape: StadiumBorder()),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
              child: bar,
            ),
          );
    return DecoratedBox(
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
      child: body,
    );
  }
}