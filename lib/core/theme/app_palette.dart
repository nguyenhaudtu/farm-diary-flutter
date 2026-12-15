import 'package:material_ui/material_ui.dart';

/// 5 vai trò màu của một bảng phối.
enum SchemeRole {
  accent('Nhấn'),
  title('Tiêu đề'),
  desc('Mô tả'),
  content('Nền thẻ'),
  divider('Phân cách');

  const SchemeRole(this.label);
  final String label;
}

/// Bộ 5 màu phối cho một chế độ (Sáng hoặc Tối).
@immutable
class SchemeRoles {
  const SchemeRoles({
    required this.accent,
    required this.title,
    required this.desc,
    required this.content,
    required this.divider,
  });

  /// Nút, tab đang chọn, biểu tượng nhấn.
  final Color accent;

  /// Chữ tiêu đề / nội dung chính.
  final Color title;

  /// Chữ mô tả, phụ đề, biểu tượng thường.
  final Color desc;

  /// Nền thẻ (nền trang suy ra từ màu này).
  final Color content;

  /// Đường kẻ, viền thẻ.
  final Color divider;

  Color of(SchemeRole r) => switch (r) {
        SchemeRole.accent => accent,
        SchemeRole.title => title,
        SchemeRole.desc => desc,
        SchemeRole.content => content,
        SchemeRole.divider => divider,
      };

  SchemeRoles withRole(SchemeRole r, Color c) => SchemeRoles(
        accent: r == SchemeRole.accent ? c : accent,
        title: r == SchemeRole.title ? c : title,
        desc: r == SchemeRole.desc ? c : desc,
        content: r == SchemeRole.content ? c : content,
        divider: r == SchemeRole.divider ? c : divider,
      );

  /// Lưu gọn: 5 số ARGB nối bằng dấu phẩy.
  String encode() =>
      [for (final r in SchemeRole.values) of(r).toARGB32()].join(',');

  static SchemeRoles? decode(String? s) {
    if (s == null) return null;
    final parts = s.split(',').map(int.tryParse).toList();
    if (parts.length != 5 || parts.contains(null)) return null;
    return SchemeRoles(
      accent: Color(parts[0]!),
      title: Color(parts[1]!),
      desc: Color(parts[2]!),
      content: Color(parts[3]!),
      divider: Color(parts[4]!),
    );
  }

  @override
  bool operator ==(Object other) => other is SchemeRoles && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}

/// Một bảng phối có sẵn: tên + bản Sáng + bản Tối.
class SchemePreset {
  const SchemePreset(this.id, this.name, this.light, this.dark);

  final String id;
  final String name;
  final SchemeRoles light;
  final SchemeRoles dark;

  SchemeRoles of(Brightness b) => b == Brightness.dark ? dark : light;
}

/// Các bảng phối màu có sẵn (người dùng có thể tự phối ở mục Tùy chỉnh).
class AppPalette {
  const AppPalette._();

  static const String customId = 'custom';
  static const String defaultId = 'garden';

  static const List<SchemePreset> presets = [
    SchemePreset(
      'garden',
      'Vườn xanh',
      SchemeRoles(
        accent: Color(0xFF3F7D3A),
        title: Color(0xFF1B2A1A),
        desc: Color(0xFF5C6B5A),
        content: Color(0xFFF6FAF3),
        divider: Color(0xFFDCE6D6),
      ),
      SchemeRoles(
        accent: Color(0xFF8BC48A),
        title: Color(0xFFE6EFE2),
        desc: Color(0xFFA9B8A5),
        content: Color(0xFF1E261D),
        divider: Color(0xFF34402F),
      ),
    ),
    SchemePreset(
      'durian',
      'Sầu riêng',
      SchemeRoles(
        accent: Color(0xFF7A6200),
        title: Color(0xFF2A2410),
        desc: Color(0xFF6B6450),
        content: Color(0xFFFCF8EC),
        divider: Color(0xFFE9E0C4),
      ),
      SchemeRoles(
        accent: Color(0xFFE8C547),
        title: Color(0xFFF2ECD9),
        desc: Color(0xFFB8AF95),
        content: Color(0xFF26231A),
        divider: Color(0xFF423C2A),
      ),
    ),
    SchemePreset(
      'mint',
      'Bạc hà',
      SchemeRoles(
        accent: Color(0xFF00796B),
        title: Color(0xFF102624),
        desc: Color(0xFF526966),
        content: Color(0xFFF1F9F7),
        divider: Color(0xFFD2E6E2),
      ),
      SchemeRoles(
        accent: Color(0xFF6FD1C2),
        title: Color(0xFFDFF2EF),
        desc: Color(0xFF9DBAB5),
        content: Color(0xFF172422),
        divider: Color(0xFF2C3E3B),
      ),
    ),
    SchemePreset(
      'ocean',
      'Trời biển',
      SchemeRoles(
        accent: Color(0xFF1F6FA8),
        title: Color(0xFF14222E),
        desc: Color(0xFF56677A),
        content: Color(0xFFF3F7FB),
        divider: Color(0xFFD6E1EC),
      ),
      SchemeRoles(
        accent: Color(0xFF7DB8E8),
        title: Color(0xFFE3ECF4),
        desc: Color(0xFF9FB0C2),
        content: Color(0xFF1A222B),
        divider: Color(0xFF2F3B48),
      ),
    ),
    SchemePreset(
      'lavender',
      'Oải hương',
      SchemeRoles(
        accent: Color(0xFF6750A4),
        title: Color(0xFF1F1A2B),
        desc: Color(0xFF625B71),
        content: Color(0xFFF8F5FC),
        divider: Color(0xFFE3DCEE),
      ),
      SchemeRoles(
        accent: Color(0xFFCFBCFF),
        title: Color(0xFFECE6F4),
        desc: Color(0xFFB4ABC4),
        content: Color(0xFF221F2A),
        divider: Color(0xFF3A3546),
      ),
    ),
    SchemePreset(
      'rose',
      'Hồng phấn',
      SchemeRoles(
        accent: Color(0xFFA8406A),
        title: Color(0xFF2B1720),
        desc: Color(0xFF735863),
        content: Color(0xFFFCF5F8),
        divider: Color(0xFFEEDBE3),
      ),
      SchemeRoles(
        accent: Color(0xFFFFB0CC),
        title: Color(0xFFF5E6EC),
        desc: Color(0xFFC3A7B2),
        content: Color(0xFF2A1E23),
        divider: Color(0xFF45343B),
      ),
    ),
    SchemePreset(
      'terracotta',
      'Đất nung',
      SchemeRoles(
        accent: Color(0xFFB4532A),
        title: Color(0xFF2B1A14),
        desc: Color(0xFF735A50),
        content: Color(0xFFFCF6F3),
        divider: Color(0xFFEEDDD5),
      ),
      SchemeRoles(
        accent: Color(0xFFFFB59A),
        title: Color(0xFFF5E8E3),
        desc: Color(0xFFC2A99F),
        content: Color(0xFF2A201C),
        divider: Color(0xFF46362F),
      ),
    ),
    SchemePreset(
      'mono',
      'Đen trắng',
      SchemeRoles(
        accent: Color(0xFF1A1A1A),
        title: Color(0xFF111111),
        desc: Color(0xFF5F5F5F),
        content: Color(0xFFFFFFFF),
        divider: Color(0xFFE0E0E0),
      ),
      SchemeRoles(
        accent: Color(0xFFF0F0F0),
        title: Color(0xFFF2F2F2),
        desc: Color(0xFFA8A8A8),
        content: Color(0xFF1E1E1E),
        divider: Color(0xFF383838),
      ),
    ),
  ];

  static SchemePreset byId(String? id) =>
      presets.firstWhere((p) => p.id == id, orElse: () => presets.first);

  /// Bản cũ lưu một màu gốc (seed): đổi sang bảng phối gần nhất.
  static const Map<int, String> _legacySeeds = {
    0xFF8BC48A: 'garden',
    0xFF80CBC4: 'mint',
    0xFF90CAF9: 'ocean',
    0xFFB39DDB: 'lavender',
    0xFFF48FB1: 'rose',
    0xFFFFAB91: 'terracotta',
    0xFFFFD97A: 'durian',
    0xFF000000: 'mono',
  };

  static String? fromLegacySeed(int? argb) =>
      argb == null ? null : _legacySeeds[argb];

  /// Màu xám (R = G = B) → dựng bảng màu đơn sắc.
  static bool isMono(Color c) {
    final v = c.toARGB32();
    final r = (v >> 16) & 0xFF, g = (v >> 8) & 0xFF, b = v & 0xFF;
    return r == g && g == b;
  }
}
