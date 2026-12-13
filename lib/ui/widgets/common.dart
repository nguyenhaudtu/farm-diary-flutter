import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/stock_item.dart';
import '../../core/i18n/i18n.dart';

/// Tiêu đề nhóm trong danh sách.
class GroupHeader extends StatelessWidget {
  const GroupHeader(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

/// Nhãn trạng thái nhỏ dạng viên thuốc.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

extension ShiftStatusColor on ShiftStatus {
  Color color(BuildContext context) {
    final c = context.appColors;
    return switch (this) {
      ShiftStatus.planned => c.planned,
      ShiftStatus.inProgress => c.inProgress,
      ShiftStatus.done => c.done,
      ShiftStatus.endedEarly => c.endedEarly,
    };
  }
}

extension StockLevelColor on StockLevel {
  Color color(BuildContext context) {
    final c = context.appColors;
    return switch (this) {
      StockLevel.ok => c.stockOk,
      StockLevel.low => c.stockLow,
      StockLevel.out => c.stockOut,
    };
  }
}

/// Trạng thái trống của một danh sách.
class EmptyHint extends StatelessWidget {
  const EmptyHint(this.text, {super.key, this.icon = Icons.inbox_outlined});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: color)),
          ],
        ),
      ),
    );
  }
}

/// Thông báo tạm cho tính năng của giai đoạn sau.
void showComingSoon(BuildContext context, String feature) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text('{0} — sẽ làm ở giai đoạn sau'.trf([feature])),
        duration: const Duration(milliseconds: 1400),
      ),
    );
}

/// Nhãn thời tiết có mưa (Mưa / Giông bão) cạnh tên ca; không có mưa thì ẩn.
class ShiftRainTag extends StatelessWidget {
  const ShiftRainTag(this.shift, {super.key});

  final Shift shift;

  @override
  Widget build(BuildContext context) {
    final tag = shift.rainTag;
    if (tag == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.water_drop_outlined,
              size: 12, color: scheme.onTertiaryContainer),
          const SizedBox(width: 3),
          Text(tag.label,
              maxLines: 1,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: scheme.onTertiaryContainer)),
        ],
      ),
    );
  }
}
