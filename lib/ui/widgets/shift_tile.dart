import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/theme/choice_style.dart';
import '../../data/repositories/stock_repository.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/day.dart';
import '../../domain/services/shift_rules.dart';
import '../../state/db_providers.dart';
import '../../state/settings/app_settings.dart';
import '../../state/navigation/detail_state.dart';
import '../details/master_detail.dart';
import '../pages/diary/shift_actions_sheet.dart';
import 'common.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';

/// Ô ca làm. Vuốt (quy ước bản cũ):
/// - vuốt trái → **Nhân bản** sang hôm nay (ca dự kiến);
/// - vuốt phải → **Xong** (ca Chưa làm/Đang làm) hoặc **Chưa làm** (ca đã
///   xong). Ca ở tương lai luôn Chưa làm nên chỉ vuốt trái được.
/// Ô bật lại chỗ cũ, thao tác báo bằng thông báo ngắn.
///
/// Bấm nhãn trạng thái: Chưa làm → Đang làm → Đã làm → Chưa làm, không cần mở
/// chi tiết. Ca quá hạn: bấm nhãn để dời sang hôm nay.
class ShiftTile extends ConsumerWidget {
  const ShiftTile({
    super.key,
    required this.shift,
    this.showDate = true,
    this.compact = false,
  });

  final Shift shift;
  final bool showDate;

  /// Ô thấp (56 px) dùng trong thẻ Hôm nay.
  final bool compact;

  /// Kéo quá ngưỡng này (theo bề rộng ô) thì thực hiện.
  static const double swipeThreshold = 0.35;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final statusColor = shift.status.color(context);
    final dateText = VnFormat.relativeDay(shift.date);
    final selected = isDetailSelected(context, ref, DetailRef.shift(shift.id));
    final future = Day.before(Day.of(DateTime.now()), shift.date);
    final pending = shift.status.isPending;
    final today = Day.of(DateTime.now());
    final overdue =
        shift.status == ShiftStatus.planned && Day.before(shift.date, today)
            ? Day.diff(shift.date, today)
            : 0;
    final swipeOn = ref.watch(appSettingsProvider.select((s) => s.swipeTile));

    final st = ChoiceStyle.of(context);
    final radius = BorderRadius.circular(st.tileRadius);
    final card = DecoratedBox(
      decoration: st.tile(selected),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: () => showShiftActions(context, ref, shift),
          child: Padding(
            // Lề phải nằm trong vùng bấm của nhãn trạng thái.
            padding: EdgeInsets.only(
                left: 12, top: compact ? 5 : 10, bottom: compact ? 5 : 10),
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: compact ? 34 : 40,
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    // Chiếm hết khung cao cố định, chữ nằm giữa.
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              shift.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          if (shift.rainTag != null) ...[
                            const SizedBox(width: 6),
                            ShiftRainTag(shift),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (showDate) dateText,
                          shift.workType,
                          VnFormat.moneyCompact(shift.totalCost),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (overdue > 0)
                  // Ca lỡ không còn tự dời: nhãn Quá hạn, chạm để dời sang hôm nay.
                  _StatusButton(
                    hint: 'Chạm để dời sang hôm nay'.tr,
                    label: 'Quá hạn {0} ngày'.trf([overdue]),
                    color: theme.colorScheme.error,
                    onTap: () {
                      if (!_StatusTaps.allow(shift.id, moveDay: true)) return;
                      _runSwipe(
                          ScaffoldMessenger.of(context),
                          () => ref
                              .read(shiftRepositoryProvider)
                              .moveToToday(shift.id),
                          'Đã dời sang hôm nay'.tr);
                    },
                  )
                else
                  _StatusButton(
                    hint: 'Chạm để đổi trạng thái'.tr,
                    label: shift.status.label,
                    color: statusColor,
                    onTap: () {
                      if (!_StatusTaps.allow(shift.id)) return;
                      HapticFeedback.selectionClick();
                      final next = shift.status.next;
                      _runSwipe(
                          ScaffoldMessenger.of(context),
                          () => ref
                              .read(shiftRepositoryProvider)
                              .setStatus(shift.id, next),
                          '${shift.name}: ${next.label}');
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    final toggleLabel = pending ? 'Xong' : 'Chưa làm'.tr;
    final toggleColor = pending
        ? ShiftStatus.done.color(context)
        : ShiftStatus.planned.color(context);

    return ClipRRect(
      borderRadius: radius,
      child: Dismissible(
        key: ValueKey('swipe-${shift.id}'),
        direction: !swipeOn
            ? DismissDirection.none
            : future
                ? DismissDirection.endToStart
                : DismissDirection.horizontal,
        dismissThresholds: const {
          DismissDirection.startToEnd: swipeThreshold,
          DismissDirection.endToStart: swipeThreshold,
        },
        // Vuốt phải (lộ nền bên trái): Xong / Chưa làm.
        background: _SwipeBg(
          label: toggleLabel,
          icon: pending ? Icons.check_rounded : Icons.undo_rounded,
          color: toggleColor,
          alignStart: true,
        ),
        // Vuốt trái (lộ nền bên phải): Nhân bản.
        secondaryBackground: _SwipeBg(
          label: 'Nhân bản'.tr,
          icon: Icons.content_copy_rounded,
          color: theme.colorScheme.primary,
          alignStart: false,
        ),
        confirmDismiss: (direction) async {
          HapticFeedback.mediumImpact();
          final messenger = ScaffoldMessenger.of(context);
          final repo = ref.read(shiftRepositoryProvider);
          if (direction == DismissDirection.endToStart) {
            // Vuốt nhầm khi cuộn rất dễ tạo ca thừa ở mọi máy → hỏi lại.
            final ok = await showAppDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text('Nhân bản ca sang hôm nay?'.tr),
                content: Text(
                    'Tạo thêm một ca Chưa làm "{0}" vào hôm nay {1}. Ca mới sẽ đồng bộ sang mọi máy.'
                        .trf([
                  shift.displayName,
                  VnFormat.date(Day.of(DateTime.now())),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text('Hủy'.tr)),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text('Nhân bản'.tr)),
                ],
              ),
            );
            if (ok != true) return false;
            _runSwipe(
                messenger,
                () => repo.duplicate(shift.id, Day.of(DateTime.now())),
                'Đã nhân bản sang hôm nay'.tr);
          } else {
            _runSwipe(
                messenger,
                () => repo.setStatus(
                    shift.id, pending ? ShiftStatus.done : ShiftStatus.planned),
                pending ? 'Đã đánh dấu Xong'.tr : 'Đã chuyển về Chưa làm'.tr);
          }
          // Ô luôn bật về chỗ cũ: danh sách tự cập nhật theo dữ liệu.
          return false;
        },
        child: card,
      ),
    );
  }
}

Future<void> _runSwipe(
  ScaffoldMessengerState messenger,
  Future<Object?> Function() action,
  String done,
) async {
  void toast(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
    ));
  try {
    await action();
    toast(done);
  } on ShiftRuleException catch (e) {
    toast(e.message.tr);
  } on InsufficientStockException catch (e) {
    toast(e.toString());
  }
}

/// Đổi trạng thái xong ô có thể nhảy chỗ (xếp theo trạng thái, rời Ca dự kiến)
/// và ca khác trượt vào dưới ngón tay: trong 1 giây sau đó chỉ nhận bấm tiếp
/// trên chính ca vừa đổi, và không nhận lệnh dời ngày.
abstract final class _StatusTaps {
  static String? _id;
  static DateTime _at = DateTime(0);

  static bool allow(String id, {bool moveDay = false}) {
    final now = DateTime.now();
    final recent = now.difference(_at).abs() < const Duration(seconds: 1);
    if (recent && (moveDay || id != _id)) return false;
    _id = id;
    _at = now;
    return true;
  }
}

/// Nhãn trạng thái bấm được; vùng chạm rộng hơn nhãn để không bấm nhầm vào ô.
class _StatusButton extends StatelessWidget {
  const _StatusButton({
    required this.hint,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String hint;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: hint,
        child: Semantics(
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 9, 12, 9),
              child: StatusChip(label: label, color: color),
            ),
          ),
        ),
      );
}

class _SwipeBg extends StatelessWidget {
  const _SwipeBg({
    required this.label,
    required this.icon,
    required this.color,
    required this.alignStart,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool alignStart;

  @override
  Widget build(BuildContext context) {
    final fg = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return ColoredBox(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          mainAxisAlignment:
              alignStart ? MainAxisAlignment.start : MainAxisAlignment.end,
          children: [
            Icon(icon, color: fg, size: 20),
            const SizedBox(width: 8),
            Text(label,
                maxLines: 1,
                style: TextStyle(color: fg, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
