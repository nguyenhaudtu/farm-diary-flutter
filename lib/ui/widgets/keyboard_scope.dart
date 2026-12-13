import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/settings/app_settings.dart';

/// Cuộn trang bằng tay khi đang nhập mà ô còn TRỐNG thì tự ẩn bàn phím.
/// Ô đã có chữ thì giữ nguyên bàn phím (không làm mất chỗ đang gõ).
class KeyboardScope extends StatelessWidget {
  const KeyboardScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollStartNotification>(
      onNotification: (n) {
        if (n.dragDetails == null || n.metrics.axis != Axis.vertical) {
          return false;
        }
        final focus = FocusManager.instance.primaryFocus;
        final ctx = focus?.context;
        if (focus == null || ctx == null) return false;
        // Bỏ qua cuộn bên trong chính ô nhập (nhiều dòng).
        if (n.context?.findAncestorStateOfType<EditableTextState>() != null) {
          return false;
        }
        final field = ctx.findAncestorStateOfType<EditableTextState>();
        if (field != null && field.textEditingValue.text.isEmpty) {
          focus.unfocus();
        }
        return false;
      },
      child: child,
    );
  }
}

/// Đổi kiểu ngày ở Cài đặt → dựng lại toàn bộ cây để mọi ngày đổi theo ngay.
class DateFormatRefresh extends ConsumerStatefulWidget {
  const DateFormatRefresh({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DateFormatRefresh> createState() => _DateFormatRefreshState();
}

class _DateFormatRefreshState extends ConsumerState<DateFormatRefresh> {
  static void _rebuild(Element e) {
    e.markNeedsBuild();
    e.visitChildren(_rebuild);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appSettingsProvider.select((s) => s.dateFormat), (a, b) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) (context as Element).visitChildren(_rebuild);
      });
    });
    return widget.child;
  }
}