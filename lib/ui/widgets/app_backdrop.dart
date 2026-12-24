import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Nền toàn app: chuyển màu chéo + quầng sáng màu nhấn ở góc trên phải (kiểu
/// bảng điều khiển kính). Các trang dùng nền trong suốt nên hiện nền này.
class AppBackdrop extends StatelessWidget {
  const AppBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final page = AppTheme.page(theme);
    final accent = theme.colorScheme.primary;
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [mix(page, accent, 0.14), page, mix(page, Colors.black, 0.4)]
              : [mix(page, accent, 0.10), page, mix(page, accent, 0.05)],
          stops: const [0, 0.5, 1],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0.95, -0.85),
            radius: 1.0,
            colors: [
              accent.withValues(alpha: dark ? 0.16 : 0.10),
              accent.withValues(alpha: 0),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}
