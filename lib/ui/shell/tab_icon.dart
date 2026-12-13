import 'package:material_ui/material_ui.dart';

import '../../state/navigation/app_tab.dart';
import 'today_icon.dart';

/// Icon tab; riêng Nhật ký hiện số ngày hôm nay trong lịch.
class TabIcon extends StatelessWidget {
  const TabIcon({
    super.key,
    required this.tab,
    required this.active,
    required this.color,
    this.size = 24,
  });

  final AppTab tab;
  final bool active;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (tab == AppTab.today) return TodayTabIcon(color: color, size: size);
    if (tab != AppTab.diary) {
      return Icon(active ? tab.activeIcon : tab.icon, color: color, size: size);
    }
    final day = DateTime.now().day;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.calendar_today_outlined, color: color, size: size),
          Padding(
            padding: EdgeInsets.only(top: size * 0.28),
            child: Text(
              '$day',
              style: TextStyle(
                color: color,
                fontSize: size * 0.38,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
