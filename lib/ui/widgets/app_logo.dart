import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Logo ứng dụng (vẽ bằng mã, không cần ảnh). Cùng bộ vẽ này dùng cho ô chọn logo trong
/// Cài đặt và để xuất ảnh icon Android / web (xem `tool/make_icons_test.dart`).
enum AppLogo {
  notebook('notebook', 'Sổ nhật ký', Color(0xFFF6EEDA)),
  durian('durian', 'Sầu riêng', Color(0xFFFFFFFF)),
  seedling('seedling', 'Mầm non', Color(0xFFF6EEDA)),
  field('field', 'Ruộng và mặt trời', Color(0xFFFFFFFF)),
  tree('tree', 'Cây sầu riêng', Color(0xFFFFFFFF)),
  wheat('wheat', 'Bông lúa', Color(0xFFF6EEDA));

  const AppLogo(this.code, this.label, this.background);

  /// Mã lưu trong cài đặt (`ui.logo`) và tên alias Android.
  final String code;
  final String label;
  final Color background;

  static AppLogo of(String? code) => values.firstWhere(
        (l) => l.code == code,
        orElse: () => AppLogo.notebook,
      );
}

/// Vẽ logo trong hệ tọa độ 180×180. [background] vẽ nền bo góc; [shadow] đổ bóng biểu
/// tượng lên nền.
class LogoPainter extends CustomPainter {
  const LogoPainter(this.logo, {this.background = true, this.shadow = true});

  final AppLogo logo;
  final bool background;
  final bool shadow;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 180, size.height / 180);
    if (background) {
      final r = RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, 180, 180), const Radius.circular(40));
      canvas.drawRRect(r, Paint()..color = logo.background);
      if (logo.background == const Color(0xFFFFFFFF)) {
        canvas.drawRRect(r.deflate(1),
            Paint()
              ..color = const Color(0xFFE2DCC8)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
    }
    if (shadow) {
      canvas.saveLayer(
        const Rect.fromLTWH(-30, -30, 240, 240),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 3.5, sigmaY: 3.5)
          ..colorFilter =
              const ColorFilter.mode(Color(0x59000000), BlendMode.srcIn),
      );
      canvas.translate(0, 5);
      _symbol(canvas);
      canvas.restore();
    }
    _symbol(canvas);
    canvas.restore();
  }

  Paint _fill(int argb) => Paint()..color = Color(argb);

  Paint _stroke(int argb, double w) => Paint()
    ..color = Color(argb)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  void _oval(Canvas c, double cx, double cy, double rx, double ry, double deg,
      Paint p) {
    c.save();
    c.translate(cx, cy);
    c.rotate(deg * math.pi / 180);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), p);
    c.restore();
  }

  void _symbol(Canvas c) {
    switch (logo) {
      case AppLogo.notebook:
        c.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(36, 44, 108, 92), const Radius.circular(8)),
            _fill(0xFF1F8A3E));
        c.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(44, 52, 92, 76), const Radius.circular(4)),
            _fill(0xFFFFFFFF));
        c.drawLine(const Offset(90, 52), const Offset(90, 128),
            _stroke(0xFFD8D2BE, 2));
        for (final (y, x2) in [(74.0, 80.0), (90.0, 80.0), (106.0, 72.0)]) {
          c.drawLine(Offset(52, y), Offset(x2, y), _stroke(0xFFD8D2BE, 3));
        }
        c.save();
        c.translate(113, 90);
        c.drawPath(
            Path()
              ..moveTo(0, -24)
              ..cubicTo(20, -10, 20, 14, 0, 26)
              ..cubicTo(-20, 14, -20, -10, 0, -24)
              ..close(),
            _fill(0xFF4CB851));
        c.drawLine(const Offset(0, -18), const Offset(0, 26),
            _stroke(0xFF1F8A3E, 2));
        c.restore();
      case AppLogo.durian:
        c.save();
        c.translate(90, 98);
        final spike = Path()
          ..moveTo(-6, -36)
          ..lineTo(0, -54)
          ..lineTo(6, -36)
          ..close();
        for (var i = 0; i < 12; i++) {
          c.save();
          c.rotate(i * 30 * math.pi / 180);
          c.drawPath(spike, _fill(0xFF7FA32A));
          c.restore();
        }
        c.drawCircle(Offset.zero, 38, _fill(0xFFB5CF3F));
        for (final o in const [
          Offset(-12, -8),
          Offset(10, 4),
          Offset(-6, 16),
          Offset(14, -18)
        ]) {
          c.drawCircle(o, 3, _fill(0xFF7FA32A));
        }
        c.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(-3, -68, 6, 16), const Radius.circular(2)),
            _fill(0xFF6B4A2B));
        c.drawPath(
            Path()
              ..moveTo(3, -62)
              ..relativeQuadraticBezierTo(22, -14, 34, 2)
              ..relativeQuadraticBezierTo(-18, 10, -34, -2)
              ..close(),
            _fill(0xFF2E9E4F));
        c.restore();
      case AppLogo.seedling:
        c.save();
        c.translate(90, 100);
        c.drawOval(const Rect.fromLTWH(-44, 26, 88, 20), _fill(0xFF8B5E34));
        c.drawLine(const Offset(0, 34), const Offset(0, -10),
            _stroke(0xFF2E9E4F, 5));
        c.drawPath(
            Path()
              ..moveTo(0, 2)
              ..cubicTo(-10, -28, -45, -28, -52, -16)
              ..cubicTo(-40, -2, -14, 2, 0, 2)
              ..close(),
            _fill(0xFF4CB851));
        c.drawPath(
            Path()
              ..moveTo(0, -12)
              ..cubicTo(10, -42, 44, -44, 52, -30)
              ..cubicTo(40, -14, 14, -10, 0, -12)
              ..close(),
            _fill(0xFF1F8A3E));
        c.restore();
      case AppLogo.field:
        c.drawCircle(const Offset(90, 76), 26, _fill(0xFFF6A623));
        final rows = [(122.0, 0xFF8FD18A), (140.0, 0xFF4CB851), (158.0, 0xFF1F8A3E)];
        for (final (y, col) in rows) {
          c.drawPath(
              Path()
                ..moveTo(26, y)
                ..quadraticBezierTo(90, y - 32, 154, y),
              _stroke(col, 7));
        }
      case AppLogo.tree:
        c.drawRect(const Rect.fromLTWH(84, 100, 12, 58), _fill(0xFF7B5230));
        c.drawCircle(const Offset(90, 76), 34, _fill(0xFF4CB851));
        c.drawCircle(const Offset(64, 94), 24, _fill(0xFF1F8A3E));
        c.drawCircle(const Offset(116, 94), 24, _fill(0xFF1F8A3E));
        for (final o in const [Offset(70, 110), Offset(112, 112), Offset(92, 98)]) {
          c.drawCircle(o, 9, _fill(0xFFB5CF3F));
          c.drawCircle(o, 9, _stroke(0xFF7FA32A, 2));
        }
        c.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTWH(48, 156, 84, 7), const Radius.circular(3)),
            _fill(0xFF8B5E34));
      case AppLogo.wheat:
        c.drawLine(const Offset(90, 152), const Offset(90, 52),
            _stroke(0xFFC98F10, 4));
        final grain = _fill(0xFFE8A91C);
        _oval(c, 90, 40, 6, 13, 0, grain);
        for (final y in const [62.0, 84.0, 106.0, 128.0]) {
          _oval(c, 78, y, 6, 13, -30, grain);
          _oval(c, 102, y, 6, 13, 30, grain);
        }
        c.drawPath(
            Path()
              ..moveTo(90, 140)
              ..cubicTo(70, 138, 60, 128, 56, 118)
              ..cubicTo(74, 118, 86, 126, 90, 140)
              ..close(),
            _fill(0xFF4CB851));
        c.drawPath(
            Path()
              ..moveTo(90, 140)
              ..cubicTo(110, 138, 120, 128, 124, 118)
              ..cubicTo(106, 118, 94, 126, 90, 140)
              ..close(),
            _fill(0xFF1F8A3E));
    }
  }

  @override
  bool shouldRepaint(LogoPainter old) =>
      old.logo != logo || old.background != background || old.shadow != shadow;
}

/// Logo vuông [size] px, dùng trong giao diện.
class AppLogoView extends StatelessWidget {
  const AppLogoView(this.logo, {super.key, this.size = 56});

  final AppLogo logo;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: LogoPainter(logo)),
      );
}
