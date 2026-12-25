import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/glass_style.dart';

/// Nền fade nhẹ cho các thanh nổi (thanh chức năng, thanh lọc, ô tìm kiếm Cài
/// đặt): trong suốt ở trên, đậm dần xuống dưới theo màu nền giao diện Sáng / Tối.
/// Không blur, không khối nền trơn.
class GlassBar extends StatelessWidget {
  const GlassBar({super.key, required this.child, this.topRadius = 0});

  final Widget child;
  final double topRadius;

  @override
  Widget build(BuildContext context) {
    // Kính: các thanh tự có mặt kính như thanh điều hướng, không cần dải nền.
    if (GlassStyle.of(context).on) return child;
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

/// Viên thuốc nổi dùng chung cho thanh điều hướng, cụm dọc, ô tìm kiếm, thanh Kỳ.
/// Kính: viền bắt sáng, bóng đổ, quầng sáng; Phẳng: như bản cũ.
class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.child,
    this.glow = 22,
    this.radius = 99,
    this.blur = true,
    this.halo = true,
    this.color,
  });

  final Widget child;

  /// Độ tỏa quầng sáng (kiểu Phẳng).
  final double glow;

  final double radius;

  /// false: không có gì cuộn phía sau (đầu trang, trong danh sách) → khỏi làm mờ.
  final bool blur;

  /// Quầng sáng màu nhấn; tắt cho các nút nhỏ đứng cạnh nhau.
  final bool halo;

  /// Màu phủ thêm lên mặt kính (nút đang chọn).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = GlassStyle.of(context);
    // Nằm trong một khung kính khác: chỉ là rãnh chìm, không viền / bóng chồng nhau.
    if (context.findAncestorWidgetOfExactType<GlassPill>() != null) {
      return Material(
        color: color ?? scheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    final sigma = blur ? g.navSigma : 0.0;
    final base = scheme.surfaceContainer.withValues(
        alpha: !blur && g.on ? math.max(g.navAlpha, 0.85) : g.navAlpha);
    final fill = color == null ? base : Color.alphaBlend(color!, base);
    final stadium =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    Widget body = Material(
      color: fill,
      shape: g.on
          ? stadium
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
              side: BorderSide(
                  color: scheme.primary.withValues(alpha: 0.55), width: 1.3)),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
    if (sigma >= 0.5) {
      body = ClipPath(
        clipper: ShapeBorderClipper(shape: stadium),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: body,
        ),
      );
    }
    if (g.on) {
      return CustomPaint(
        foregroundPainter: _BorderPainter(GlassBorder(
          borderRadius: BorderRadius.circular(radius),
          dark: scheme.brightness == Brightness.dark,
          accent: scheme.primary,
          light: g.light,
          // Đổ bóng theo Cài đặt, như thẻ; tắt bóng thì tắt luôn quầng sáng.
          depth: (halo ? 1 : 0.45) * g.depth,
          halo: halo ? 0.40 * g.light * math.min(1, g.depth) : 0,
        )),
        child: body,
      );
    }
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: stadium,
        shadows: [
          if (halo)
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.28),
              blurRadius: glow,
              spreadRadius: 1,
            ),
        ],
      ),
      child: body,
    );
  }
}

class _BorderPainter extends CustomPainter {
  const _BorderPainter(this.border);
  final GlassBorder border;

  @override
  void paint(Canvas canvas, Size size) => border
      .paint(canvas, Offset.zero & size, textDirection: TextDirection.ltr);

  @override
  bool shouldRepaint(_BorderPainter o) => o.border != border;
}

/// [GlassPill] có chiều cao cố định (thanh tìm kiếm, nút Home ở Cài đặt).
class NavPillSurface extends StatelessWidget {
  const NavPillSurface({super.key, required this.child, this.height = 52});

  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) =>
      GlassPill(child: SizedBox(height: height, child: child));
}

/// Khối kính nổi (widget Tổng quan, lịch): mặt kính chuyển màu, viền bắt sáng và
/// bóng đổ. Riêng lịch bật [lamp]: vạch sáng màu nhấn ở giữa cạnh trên.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 26,
    this.popup = false,
    this.lamp = false,
    this.flatColor,
  });

  final Widget child;
  final double radius;

  /// Nằm trong popup: mặt kính đặc hơn để đọc chữ.
  final bool popup;

  /// Vạch sáng ở cạnh trên.
  final bool lamp;

  /// Màu mặt khối ở giao diện Phẳng.
  final Color? flatColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = GlassStyle.of(context);
    final br = BorderRadius.circular(radius);
    if (!g.on) {
      return Material(
        color: flatColor ?? scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: br,
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }
    final dark = scheme.brightness == Brightness.dark;
    return CustomPaint(
      painter: _PanelPainter(
        border: GlassBorder(
          borderRadius: br,
          dark: dark,
          accent: scheme.primary,
          light: g.light,
          depth: popup ? 1 : g.depth,
        ),
        fill: AppTheme.glassFill(scheme, popup ? g.popupAlpha : g.cardAlpha),
        lamp: lamp ? g.light : 0,
      ),
      child: ClipRRect(
        borderRadius: br,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

class _PanelPainter extends CustomPainter {
  const _PanelPainter(
      {required this.border, required this.fill, required this.lamp});

  final GlassBorder border;
  final Color fill;
  final double lamp;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = border.borderRadius.resolve(TextDirection.ltr).toRRect(rect);
    final accent = border.accent;
    canvas.save();
    canvas.clipRRect(rr);
    // Mặt kính: trên sáng hơn, dưới sẫm hơn một chút.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(fill, Colors.white.withValues(alpha: fill.a),
                border.dark ? 0.07 : 0.5)!,
            fill,
          ],
        ).createShader(rect),
    );
    if (lamp > 0) {
      final gw = size.width * 0.95;
      final gh = (size.height * 0.62).clamp(40.0, 150.0);
      final glow = Rect.fromCenter(
          center: Offset(size.width / 2, 0), width: gw, height: gh * 2);
      canvas.drawOval(
        glow,
        Paint()
          ..shader = RadialGradient(colors: [
            accent.withValues(alpha: (border.dark ? 0.55 : 0.38) * lamp),
            accent.withValues(alpha: (border.dark ? 0.18 : 0.12) * lamp),
            accent.withValues(alpha: 0),
          ], stops: const [
            0,
            0.5,
            1
          ]).createShader(glow),
      );
    }
    canvas.restore();
    border.paint(canvas, rect, textDirection: TextDirection.ltr);
    if (lamp > 0) {
      final bw = (size.width * 0.35).clamp(36.0, 150.0);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH((size.width - bw) / 2, 0, bw, 3),
          bottomLeft: const Radius.circular(3),
          bottomRight: const Radius.circular(3),
        ),
        Paint()..color = accent.withValues(alpha: (0.45 + 0.55 * lamp)),
      );
    }
  }

  @override
  bool shouldRepaint(_PanelPainter o) =>
      o.border != border || o.fill != fill || o.lamp != lamp;
}

/// Thẻ có nội dung cắt theo góc bo. `Card(clipBehavior: …)` cắt luôn bóng đổ của
/// viền kính nên ở đây chỉ cắt phần con.
class ClippedCard extends StatelessWidget {
  const ClippedCard({super.key, required this.child, this.color, this.margin});

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        margin: margin,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(GlassStyle.of(context).on
              ? AppTheme.glassRadius
              : AppTheme.radius),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      );
}

/// Khung popup lớn (cửa sổ công cụ): kính làm mờ nội dung phía sau.
class GlassPopupFrame extends StatelessWidget {
  const GlassPopupFrame({super.key, required this.child, this.radius = 24});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = GlassStyle.of(context);
    final br = BorderRadius.circular(radius);
    if (!g.on) {
      return Material(
        elevation: 12,
        borderRadius: br,
        clipBehavior: Clip.antiAlias,
        color: scheme.surface,
        child: child,
      );
    }
    return CustomPaint(
      foregroundPainter: _BorderPainter(GlassBorder(
        borderRadius: br,
        dark: scheme.brightness == Brightness.dark,
        accent: scheme.primary,
        light: g.light,
      )),
      child: ClipRRect(
        borderRadius: br,
        child: BackdropFilter(
          enabled: g.sigma >= 0.5,
          filter: ui.ImageFilter.blur(sigmaX: g.sigma, sigmaY: g.sigma),
          child: Material(
            color: g.backdrop.withValues(alpha: g.popupAlpha),
            child: child,
          ),
        ),
      ),
    );
  }
}
