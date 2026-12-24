import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_theme.dart';

/// Web: thanh trạng thái / thanh địa chỉ của trình duyệt (meta `theme-color`)
/// lấy đúng màu nền app theo giao diện Sáng / Tối và màu chủ đạo đang chọn
/// của app (không theo giao diện hệ thống) → hết dải đen phía trên.
///
/// MaterialApp (widget Title) cũng đặt màu này mỗi khi dựng lại, nên gọi lại
/// sau mỗi khung hình để màu nền app luôn thắng.
class WebThemeColor extends StatelessWidget {
  const WebThemeColor({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      final color = AppTheme.page(Theme.of(context)).withValues(alpha: 1);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        SystemChrome.setApplicationSwitcherDescription(
          ApplicationSwitcherDescription(
              label: title, primaryColor: color.toARGB32()),
        );
      });
    }
    return child;
  }
}
