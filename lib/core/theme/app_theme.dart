import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_palette.dart';

/// Dựng ThemeData Sáng/Tối từ bảng phối 5 màu (xem [SchemeRoles]).
class AppTheme {
  const AppTheme._();

  static const double radius = 16;
  static const double pillHeight = 46;

  static ThemeData light(SchemeRoles r) => _build(r, Brightness.light);
  static ThemeData dark(SchemeRoles r) => _build(r, Brightness.dark);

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

  static ThemeData _build(SchemeRoles r, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = schemeOf(r, brightness);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor:
          isDark ? scheme.surface : scheme.surfaceContainerLowest,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      extensions: [isDark ? AppColors.dark : AppColors.light],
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
        color: r.content,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
        ),
      ),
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
      chipTheme: const ChipThemeData(showCheckmark: false),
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
