import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/choice_style.dart';
import '../../data/repositories/shift_repository.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/services/day.dart';
import '../../domain/services/today_rules.dart';
import '../forms/shift_actions.dart';

/// Mở form Thêm ca điền sẵn việc Tưới, số phút, ngày hôm nay.
Future<void> openWaterReminder(
        BuildContext context, WidgetRef ref, WaterAdvice advice) =>
    addShift(context, ref,
        // Form tự lấy ngày mai khi đã quá 21h: nhắc tưới luôn là hôm nay.
        date: Day.of(DateTime.now()),
        initial: ShiftInput(
          workTypes: const [WorkType.tuoi],
          date: Day.of(DateTime.now()),
          waterMin: advice.minutes,
        ));

/// Dòng nhắc tưới, đứng đầu Ca dự kiến và trang Ca làm. Chỉ là lời nhắc, không
/// phải ca: viền màu nước, biểu tượng giọt nước, không tính vào số ca.
class WaterReminderTile extends ConsumerWidget {
  const WaterReminderTile({
    super.key,
    required this.advice,
    this.compact = false,
  });

  final WaterAdvice advice;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final color = (advice.dueIn ?? 0) < 0 && !advice.rainHold
        ? theme.colorScheme.error
        : context.appColors.inProgress;
    final radius =
        BorderRadius.circular(ChoiceStyle.of(context).tileRadius);
    return Material(
      color: color.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: color.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openWaterReminder(context, ref, advice),
        child: Padding(
          padding:
              EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 5 : 10),
          child: Row(
            children: [
              Icon(Icons.water_drop_outlined, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      advice.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      advice.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                advice.dueLabel,
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: color, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
