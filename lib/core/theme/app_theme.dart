import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_palette.dart';
import 'glass_style.dart';

/// Dựng ThemeData Sáng/Tối từ bảng phối 5 màu (xem [SchemeRoles]).
class AppTheme {
  const AppTheme._();

  static const double radius = 16;
  static const double glassRadius = 22;

  /// Màu nền trang. Giao diện Kính: Scaffold trong suốt, nền do `AppBackdrop` vẽ.
  static Color page(ThemeData t) {
    final g = t.extension<GlassStyle>();
    return g != null && g.on ? g.backdrop : t.scaffoldBackgroundColor;
  }

  /// Mặt kính: Tối sẫm hơn nền, Sáng gần trắng → khối tách hẳn khỏi nền.
  static Color glassFill(ColorScheme s, double alpha) =>
      (s.brightness == Brightness.dark
              ? Color.lerp(s.surface, s.surfaceContainer, 0.35)!
              : Color.lerp(s.surface, Colors.white, 0.75)!)
          .withValues(alpha: alpha);

  static Color _backdrop(ColorScheme s) => s.brightness == Brightness.dark
      ? Color.lerp(
          Color.lerp(s.surfaceContainer, s.onSurfaceVariant, 0.16)!, s.primary, 0.06)!
      : Color.lerp(
          Color.lerp(s.surface, s.onSurfaceVariant, 0.10)!, s.primary, 0.08)!;
  static const double pillHeight = 46;

  static ThemeData light(SchemeRoles r, {GlassStyle glass = const GlassStyle()}) =>
      _build(r, Brightness.light, glass);
  static ThemeData dark(SchemeRoles r, {GlassStyle glass = const GlassStyle()}) =>
      _build(r, Brightness.dark, glass);

  static Color _on(Color c) =>
      c.computeLuminance() > 0.45 ? const Color(0xFF111111) : Colors.white;

  /// Bảng màu Material từ 5 vai trò: các màu phụ (container, tertiary…)
  /// sinh từ màu Nhấn; 5 vai trò ghi đè đúng chỗ của nó.
  static ColorScheme schemeOf(SchemeRoles r, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final base = ColorScheme.fromSeed(
      seedColor: r.accent,
      brightness: brightness,
      dynamicSchemeVariant: AppPalette.isMono(r.accent)
          ? DynamicSchemeVariant.monochrome
          : DynamicSchemeVariant.tonalSpot,
    );
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    // Nền trang: Sáng nhạt hơn nền thẻ, Tối sẫm hơn.
    final page = isDark
        ? mix(r.content, Colors.black, 0.35)
        : mix(r.content, Colors.white, 0.6);
    return base.copyWith(
      primary: r.accent,
      onPrimary: _on(r.accent),
      onSurface: r.title,
      onSurfaceVariant: r.desc,
      outlineVariant: r.divider,
      outline: mix(r.divider, r.desc, 0.45),
      surface: isDark ? page : r.content,
      surfaceContainerLowest: isDark ? mix(page, Colors.black, 0.3) : page,
      surfaceContainerLow: mix(isDark ? page : r.content, isDark ? r.content : page, 0.5),
      surfaceContainer: isDark ? r.content : mix(r.content, r.title, 0.04),
      surfaceContainerHigh: mix(r.content, r.title, isDark ? 0.05 : 0.07),
      surfaceContainerHighest: mix(r.content, r.title, isDark ? 0.09 : 0.10),
    );
  }

  static ThemeData _build(SchemeRoles r, Brightness brightness, GlassStyle style) {
    final isDark = brightness == Brightness.dark;
    final scheme = schemeOf(r, brightness);
    final g = style.copyWith(backdrop: _backdrop(scheme));
    GlassBorder edge(BorderRadius br, {double depth = 1}) => GlassBorder(
        borderRadius: br,
        dark: isDark,
        accent: scheme.primary,
        light: g.light,
        depth: depth);
    final popup = scheme.surfaceContainerHigh.withValues(alpha: g.popupAlpha);
    final scrim = Colors.black.withValues(alpha: isDark ? 0.42 : 0.28);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: g.on
          ? Colors.transparent
          : (isDark ? scheme.surface : scheme.surfaceContainerLowest),
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      extensions: [isDark ? AppColors.dark : AppColors.light, g],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: g.on ? glassFill(scheme, g.cardAlpha) : r.content,
        shape: g.on
            ? edge(BorderRadius.circular(glassRadius), depth: g.depth * 0.8)
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
                side: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.7)),
              ),
      ),
      dialogTheme: g.on
          ? DialogThemeData(
              backgroundColor: popup,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              barrierColor: scrim,
              shape: edge(BorderRadius.circular(28)),
            )
          : null,
      bottomSheetTheme: g.on
          ? BottomSheetThemeData(
              backgroundColor: popup,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              modalElevation: 0,
              modalBarrierColor: scrim,
              shape: edge(
                  const BorderRadius.vertical(top: Radius.circular(28))),
            )
          : null,
      popupMenuTheme: g.on
          ? PopupMenuThemeData(
              // Menu nhỏ không có lớp mờ phía sau nên gần đặc.
              color: scheme.surfaceContainerHigh.withValues(alpha: 0.96),
              surfaceTintColor: Colors.transparent,
              shape: edge(BorderRadius.circular(18)),
            )
          : null,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 44),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 44),
        ),
      ),
      // Không dấu tích trên chip: chọn chip không làm đổi chiều rộng (hết nhảy giật).
      chipTheme: g.on
          ? ChipThemeData(
              showCheckmark: false,
              // Cùng kiểu thanh điều hướng: viên kính, ô chọn màu nhấn nhạt.
              color: WidgetStateProperty.resolveWith((s) =>
                  s.contains(WidgetState.selected)
                      ? scheme.primaryContainer
                      : scheme.surfaceContainer.withValues(alpha: 0.92)),
              labelStyle: TextStyle(color: scheme.onSurface),
              secondaryLabelStyle: TextStyle(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700),
              shape: edge(BorderRadius.circular(99), depth: 0.35),
            )
          : const ChipThemeData(showCheckmark: false),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        showCloseIcon: true,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      },
    ),
    );
  }
}
