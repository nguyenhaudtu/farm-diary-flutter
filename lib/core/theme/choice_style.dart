import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'glass_style.dart';

/// Kiểu nút chọn dùng chung (chip, nút phân đoạn, kỳ trên widget, tab):
/// - Kính (mẫu D "giọt kính"): viên kính trong, mép trên bắt sáng, không bóng;
///   ô chọn là kính nhuộm màu nhấn.
/// - Phẳng (mẫu C "rãnh liền"): các nút nằm chung một rãnh chìm, ô chọn là miếng
///   sáng, chữ màu nhấn.
@immutable
class ChoiceStyle {
  const ChoiceStyle(this.scheme, this.glass);

  factory ChoiceStyle.of(BuildContext context) =>
      ChoiceStyle(Theme.of(context).colorScheme, GlassStyle.of(context).on);

  final ColorScheme scheme;
  final bool glass;

  bool get _dark => scheme.brightness == Brightness.dark;

  /// Khoảng cách giữa các nút cùng nhóm.
  double get gap => glass ? 6 : 2;

  /// Nền rãnh chung (Phẳng). Đặc để đọc được khi nằm đè lên nội dung.
  Color get tray => Color.alphaBlend(
      scheme.onSurface.withValues(alpha: _dark ? 0.09 : 0.07), scheme.surface);

  /// [bare]: nằm trong một thanh có nền sẵn nên ô chưa chọn để trống.
  /// [tint]: màu riêng của ô chọn (trạng thái ca); mặc định màu nhấn.
  Color fill(bool selected, {bool bare = false, Color? tint}) {
    if (!glass) {
      if (!selected) return Colors.transparent;
      final plate = _dark
          ? Color.alphaBlend(
              Colors.white.withValues(alpha: 0.2), scheme.surface)
          : Color.lerp(scheme.surface, Colors.white, 0.85)!;
      return tint == null
          ? plate
          : Color.alphaBlend(tint.withValues(alpha: 0.18), plate);
    }
    if (selected) {
      return (tint ?? scheme.primary).withValues(alpha: _dark ? 0.52 : 0.42);
    }
    if (bare) return Colors.transparent;
    return Colors.white.withValues(alpha: _dark ? 0.16 : 0.85);
  }

  Color ink(bool selected) => selected
      ? (glass ? scheme.onPrimaryContainer : scheme.primary)
      : (glass ? scheme.onSurface : scheme.onSurfaceVariant);

  /// [round]: bo tròn hẳn (nằm trong thanh hình viên thuốc).
  ChoiceBorder border({bool round = false}) => ChoiceBorder(
      radius: glass || round ? 99 : 11, glass: glass, dark: _dark);

  /// Thẻ một dòng (ô ca làm): cùng chất liệu với nút chọn nhưng bo góc vừa.
  static const double tileRadiusGlass = 22, tileRadiusFlat = 14;
  double get tileRadius => glass ? tileRadiusGlass : tileRadiusFlat;

  ShapeDecoration tile(bool selected) => glass
      ? ShapeDecoration(
          color: selected
              ? fill(true)
              : Colors.white.withValues(alpha: _dark ? 0.13 : 0.8),
          shape: ChoiceBorder(radius: tileRadius, glass: true, dark: _dark),
        )
      : ShapeDecoration(
          color: selected ? fill(true) : tray,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tileRadius),
            side: selected
                ? BorderSide(color: scheme.primary, width: 1.2)
                : BorderSide.none,
          ),
        );

  /// Nhãn trạng thái: viên nhỏ nhuộm màu [c].
  ShapeDecoration badge(Color c) => ShapeDecoration(
        color: c.withValues(alpha: glass ? (_dark ? 0.30 : 0.24) : 0.14),
        shape: glass ? border() : const StadiumBorder(),
      );

  WidgetStateProperty<Color?> chipColor({bool bare = false}) =>
      WidgetStateProperty.resolveWith((s) {
        final c = fill(s.contains(WidgetState.selected), bare: bare);
        return s.contains(WidgetState.disabled)
            ? c.withValues(alpha: c.a * 0.5)
            : c;
      });

  ChipThemeData get chipTheme => ChipThemeData(
        showCheckmark: false,
        pressElevation: 0,
        color: chipColor(),
        labelStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: WidgetStateColor.resolveWith((s) {
            final c = ink(s.contains(WidgetState.selected));
            return s.contains(WidgetState.disabled)
                ? c.withValues(alpha: 0.45)
                : c;
          }),
        ),
        shape: border(),
      );
}

/// Hình nút chọn. Tự tô mặt kính, mép sáng theo màu nền được giao, nên dùng được
/// cho cả chip của Material lẫn [ShapeDecoration]. Nền trong suốt thì không vẽ gì.
class ChoiceBorder extends RoundedRectangleBorder {
  ChoiceBorder({required this.radius, required this.glass, required this.dark})
      : super(borderRadius: BorderRadius.circular(radius));

  final double radius;
  final bool glass;
  final bool dark;

  @override
  ChoiceBorder copyWith(
          {BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      this;

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      a is ChoiceBorder ? (t < 0.5 ? a : this) : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      b is ChoiceBorder ? (t < 0.5 ? this : b) : super.lerpTo(b, t);

  @override
  bool get preferPaintInterior => true;

  @override
  void paintInterior(Canvas canvas, Rect rect, Paint paint,
      {TextDirection? textDirection}) {
    final c = paint.color;
    if (rect.isEmpty || c.a == 0) return;
    final rr = RRect.fromRectAndRadius(
        rect, Radius.circular(radius.clamp(0, rect.shortestSide / 2)));
    if (!glass) {
      canvas.drawRRect(
          rr.shift(const Offset(0, 1)),
          Paint()
            ..color = Colors.black.withValues(alpha: dark ? 0.28 : 0.13)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
      canvas.drawRRect(rr, Paint()..color = c);
      return;
    }
    canvas.drawRRect(
        rr,
        Paint()
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
            c,
            c.withValues(alpha: c.a * 0.42),
            c.withValues(alpha: c.a * 0.55),
          ], const [
            0,
            0.55,
            1
          ]));
    // Mép kính mảnh, sáng ở cạnh trên.
    canvas.drawRRect(
        rr.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [
            Colors.white.withValues(alpha: dark ? 0.42 : 1),
            Colors.white.withValues(alpha: dark ? 0.12 : 0.5),
            Color.lerp(c, dark ? Colors.white : Colors.black, 0.25)!
                .withValues(alpha: dark ? 0.14 : 0.10),
          ], const [
            0,
            0.4,
            1
          ]));
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  bool operator ==(Object other) =>
      other is ChoiceBorder &&
      other.radius == radius &&
      other.glass == glass &&
      other.dark == dark;

  @override
  int get hashCode => Object.hash(radius, glass, dark);
}
