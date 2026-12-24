import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Thông số giao diện Kính / Phẳng, đi theo ThemeData để mọi widget (thẻ, thanh
/// điều hướng, popup) dùng chung một bộ (Cài đặt › Giao diện).
@immutable
class GlassStyle extends ThemeExtension<GlassStyle> {
  const GlassStyle({
    this.on = false,
    this.clear = defaultClear,
    this.sigma = defaultSigma,
    this.light = defaultLight,
    this.shadow = defaultShadow,
    this.flatNavAlpha = 1,
    this.flatNavSigma = 0,
    this.backdrop = Colors.black,
  });

  static const defaultClear = 0.45;
  static const defaultSigma = 16.0;
  static const defaultLight = 0.6;
  static const defaultShadow = 0.5;
  static const maxSigma = 24.0;

  /// true = Kính, false = Phẳng (như bản cũ).
  final bool on;

  /// Độ trong suốt 0–1.
  final double clear;

  /// Độ mờ nền phía sau thanh điều hướng, popup (0–24).
  final double sigma;

  /// Cường độ ánh sáng nền 0–1.
  final double light;

  /// Đổ bóng của widget và thẻ 0–1 (0 = không bóng).
  final double shadow;

  /// Phẳng: thanh điều hướng vẫn theo Cài đặt › Thanh điều hướng.
  final double flatNavAlpha;
  final double flatNavSigma;

  /// Màu nền chính phía sau các lớp kính.
  final Color backdrop;

  /// Độ nổi khối đưa vào [GlassBorder.depth].
  double get depth => shadow * 2;

  double get cardAlpha => 1 - clear * 0.75;

  /// Popup không được làm mờ nền thì phải đặc hơn mới đọc được chữ.
  double get popupAlpha => 1 - clear * (sigma < 0.5 ? 0.05 : 0.45);
  double get navAlpha =>
      on ? 1 - clear * (sigma < 0.5 ? 0.4 : 0.85) : flatNavAlpha;
  double get navSigma => on ? sigma : flatNavSigma;

  static GlassStyle of(BuildContext context) =>
      Theme.of(context).extension<GlassStyle>() ?? const GlassStyle();

  @override
  GlassStyle copyWith({Color? backdrop}) => GlassStyle(
        on: on,
        clear: clear,
        sigma: sigma,
        light: light,
        shadow: shadow,
        flatNavAlpha: flatNavAlpha,
        flatNavSigma: flatNavSigma,
        backdrop: backdrop ?? this.backdrop,
      );

  @override
  GlassStyle lerp(GlassStyle? other, double t) {
    if (other == null) return this;
    return (t < 0.5 ? this : other)
        .copyWith(backdrop: Color.lerp(backdrop, other.backdrop, t));
  }

  @override
  bool operator ==(Object other) =>
      other is GlassStyle &&
      other.on == on &&
      other.clear == clear &&
      other.sigma == sigma &&
      other.light == light &&
      other.shadow == shadow &&
      other.flatNavAlpha == flatNavAlpha &&
      other.flatNavSigma == flatNavSigma &&
      other.backdrop == backdrop;

  @override
  int get hashCode => Object.hash(
      on, clear, sigma, light, shadow, flatNavAlpha, flatNavSigma, backdrop);
}

/// Viền kính: cạnh trên bắt sáng, nhạt dần xuống dưới, cộng bóng đổ nhiều lớp để
/// khối nổi lên khỏi nền. Bóng chỉ vẽ NGOÀI khối nên không làm bẩn lớp kính trong.
class GlassBorder extends RoundedRectangleBorder {
  const GlassBorder({
    super.borderRadius,
    required this.dark,
    required this.accent,
    this.light = GlassStyle.defaultLight,
    this.depth = 1,
    this.halo = 0,
  });

  final bool dark;
  final Color accent;
  final double light;

  /// Độ nổi khối (0 = không bóng).
  final double depth;

  /// Quầng sáng màu nhấn quanh khối (thanh điều hướng).
  final double halo;

  @override
  GlassBorder copyWith({BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      GlassBorder(
        borderRadius: borderRadius ?? this.borderRadius,
        dark: dark,
        accent: accent,
        light: light,
        depth: depth,
        halo: halo,
      );

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (rect.isEmpty) return;
    final rr = borderRadius.resolve(textDirection).toRRect(rect);
    if (depth > 0 || halo > 0) {
      canvas.save();
      canvas.clipPath(Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(80))
        ..addRRect(rr));
      void shadow(Color c, double dy, double blur, [double shrink = 0]) =>
          canvas.drawRRect(
              rr.shift(Offset(0, dy)).deflate(shrink),
              Paint()
                ..color = c
                ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
      if (halo > 0) {
        shadow(accent.withValues(alpha: halo), 0, 11);
      }
      if (depth > 0) {
        final ink = dark
            ? Colors.black
            : Color.lerp(accent, const Color(0xFF1B2430), 0.7)!;
        // Bóng xa, mềm (khối nổi) + bóng sát chân khối.
        shadow(ink.withValues(alpha: (dark ? 0.50 : 0.20) * depth), 12, 11,
            math.min(6, rect.shortestSide / 8));
        shadow(ink.withValues(alpha: (dark ? 0.35 : 0.12) * depth), 2, 2.5);
      }
      canvas.restore();
    }
    const w = 1.2;
    canvas.drawRRect(
      rr.deflate(w / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? [
                  Color.lerp(Colors.white, accent, 0.35)!
                      .withValues(alpha: 0.26 + 0.24 * light),
                  Colors.white.withValues(alpha: 0.09),
                  accent.withValues(alpha: 0.10 + 0.14 * light),
                ]
              : [
                  Colors.white,
                  Colors.white.withValues(alpha: 0.55),
                  accent.withValues(alpha: 0.18 + 0.20 * light),
                ],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GlassBorder &&
      other.borderRadius == borderRadius &&
      other.dark == dark &&
      other.accent == accent &&
      other.light == light &&
      other.depth == depth &&
      other.halo == halo;

  @override
  int get hashCode =>
      Object.hash(borderRadius, dark, accent, light, depth, halo);
}
