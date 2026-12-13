import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';

/// 6 tab chính (bản PWA có 5; Thống kê tách riêng từ Nhật ký + Tiền).
enum AppTab {
  today('Hôm nay', Icons.wb_sunny_outlined, Icons.wb_sunny_rounded),
  diary('Nhật ký', Icons.calendar_today_outlined, Icons.calendar_today_rounded),
  inventory('Kho', Icons.inventory_2_outlined, Icons.inventory_2_rounded),
  stats('Thống kê', Icons.bar_chart_outlined, Icons.bar_chart_rounded),
  library('Thư viện', Icons.photo_library_outlined, Icons.photo_library_rounded),
  money('Tiền', Icons.payments_outlined, Icons.payments_rounded);

  const AppTab(this._label, this.icon, this.activeIcon);

  final String _label;
  String get label => _label.tr;
  final IconData icon;
  final IconData activeIcon;
}
