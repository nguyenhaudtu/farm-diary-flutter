import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass_style.dart';

/// Nền phía sau mọi trang ở giao diện Kính: màu nền theo bảng màu giao diện cộng
/// các vệt sáng màu nhấn (cường độ ở Cài đặt › Giao diện). Phẳng: không vẽ gì.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final g = GlassStyle.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return CustomPaint(
      painter: g.on
          ? _BackdropPainter(
              base: g.backdrop,
              accent: scheme.primary,
              second: scheme.tertiary,
              light: g.light * (dark ? 0.34 : 0.40),
              dark: dark,
            )
          : null,
      child: child,
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({
    required this.base,
    required this.accent,
    required this.second,
    required this.light,
    required this.dark,
  });

  final Color base;
  final Color accent;
  final Color second;
  final double light;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(
      r,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [base, Color.lerp(base, Colors.black, dark ? 0.28 : 0.04)!],
        ).createShader(r),
    );
    void glow(Alignment at, double radius, Color c, double a) {
      if (a <= 0) return;
      canvas.drawRect(
        r,
        Paint()
          ..shader = RadialGradient(
            center: at,
            radius: radius,
            colors: [
              c.withValues(alpha: a),
              c.withValues(alpha: a * 0.35),
              c.withValues(alpha: 0),
            ],
            stops: const [0, 0.5, 1],
          ).createShader(r),
      );
    }

    glow(const Alignment(0.9, -0.75), 0.95, accent, light);
    glow(const Alignment(-1.0, 0.15), 0.85, second, light * 0.7);
    glow(const Alignment(0.7, 0.95), 0.9, accent, light * 0.75);
  }

  @override
  bool shouldRepaint(_BackdropPainter o) =>
      o.base != base ||
      o.accent != accent ||
      o.second != second ||
      o.light != light ||
      o.dark != dark;
}
