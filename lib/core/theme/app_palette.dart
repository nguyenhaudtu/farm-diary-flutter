import 'package:material_ui/material_ui.dart';

/// Màu giao diện có sẵn (người dùng có thể chọn thêm màu tùy ý).
class AppPalette {
  const AppPalette._();

  /// "Đen trắng": seed không sắc độ → dựng bảng màu đơn sắc
  /// (Sáng: chữ/nút đen trên nền trắng; Tối: ngược lại).
  static const Color mono = Color(0xFF000000);

  static const Color defaultSeed = Color(0xFF8BC48A); // Xanh lá pastel

  /// 8 màu: 7 màu pastel + Đen trắng.
  static const List<(String, Color)> presets = [
    ('Xanh lá', Color(0xFF8BC48A)),
    ('Xanh bạc hà', Color(0xFF80CBC4)),
    ('Xanh da trời', Color(0xFF90CAF9)),
    ('Tím oải hương', Color(0xFFB39DDB)),
    ('Hồng phấn', Color(0xFFF48FB1)),
    ('Cam đào', Color(0xFFFFAB91)),
    ('Vàng bơ', Color(0xFFFFD97A)),
    ('Đen trắng', mono),
  ];

  /// Seed xám (R = G = B) → dùng bảng màu đơn sắc.
  static bool isMono(Color c) {
    final v = c.toARGB32();
    final r = (v >> 16) & 0xFF, g = (v >> 8) & 0xFF, b = v & 0xFF;
    return r == g && g == b;
  }
}
