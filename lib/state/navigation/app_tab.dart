import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';

/// 4 tab chính. Thư viện nằm trong Kho, Tiền nằm trong Thống kê (từ 2.22.0).
enum AppTab {
  today('Tổng quan', Icons.wb_sunny_outlined, Icons.wb_sunny_rounded),
  diary('Nhật ký', Icons.calendar_today_outlined, Icons.calendar_today_rounded),
  inventory('Kho', Icons.inventory_2_outlined, Icons.inventory_2_rounded),
  stats('Thống kê', Icons.bar_chart_outlined, Icons.bar_chart_rounded);

  const AppTab(this._label, this.icon, this.activeIcon);

  final String _label;
  String get label => _label.tr;
  final IconData icon;
  final IconData activeIcon;
}

/// Chỉ số tab con của Kho.
abstract final class InventorySub {
  static const pesticide = 0;
  static const supply = 1;
  static const library = 2;
  static const count = 3;
}

/// Chỉ số tab con của Thống kê (Tiền gồm Công / Chi phí).
abstract final class StatsSub {
  static const money = 0;
  static const work = 1;
  static const cost = 2;
  static const recap = 3;
  static const count = 4;
}
