import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/stock_repository.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/day.dart';
import '../../domain/services/day_reminder.dart';
import '../../domain/services/shift_rules.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/settings/app_settings.dart';
import '../forms/form_kit.dart';
import '../widgets/common.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';

/// Bật / tắt nhắc ca 22:00 trong app (test tắt để không mở bảng bất ngờ).
final dayReminderEnabledProvider = Provider<bool>((ref) => true);

const _shownKey = 'ui.dayRemind.shown';

/// Bao quanh khung app: từ 22:00, nếu hôm nay còn ca Chưa làm / Đang làm thì
/// mở bảng "Cập nhật ca hôm nay" (mỗi ngày một lần). Kiểm tra khi mở app, khi
/// app trở lại nền trước và hẹn giờ đúng 22:00 lúc app đang mở.
///
/// Thông báo hệ thống lúc tắt app do DayReminderScheduler hẹn.
class DayReminderHost extends ConsumerStatefulWidget {
  const DayReminderHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<DayReminderHost> createState() => _DayReminderHostState();
}

class _DayReminderHostState extends ConsumerState<DayReminderHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _showing = false;

  @override
  void initState() {
    super.initState();
    if (!ref.read(dayReminderEnabledProvider)) return;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    ref.listenManual(
        appSettingsProvider.select((s) => (s.dayRemindOn, s.dayRemindMinutes)),
        (a, b) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (!mounted) return;
    final now = DateTime.now();
    _timer?.cancel();
    final s = ref.read(appSettingsProvider);
    if (!s.dayRemindOn) return;
    final wait =
        DayReminder.nextAt(now, minutes: s.dayRemindMinutes).difference(now);
    _timer = Timer(wait + const Duration(seconds: 1), _check);

    final prefs = ref.read(sharedPreferencesProvider);
    final pending = _pendingToday(ref.read(shiftsProvider), now);
    if (_showing ||
        !DayReminder.due(
          now: now,
          shownDay: prefs.getString(_shownKey),
          pendingToday: pending,
          minutes: s.dayRemindMinutes,
        )) {
      return;
    }
    _showing = true;
    await prefs.setString(_shownKey, DayReminder.dayKey(now));
    if (!mounted) return;
    await showDayReminder(context);
    _showing = false;
  }

  static int _pendingToday(List<Shift> shifts, DateTime now) {
    final today = Day.of(now);
    return shifts
        .where((s) => s.status.isPending && Day.same(s.date, today))
        .length;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Bảng đang mở: bấm thông báo và nhắc tự động không mở chồng hai bảng.
bool get dayReminderOpen => _sheetOpen;
bool _sheetOpen = false;

/// Mở bảng từ thông báo; đã tới giờ nhắc thì hôm nay không tự nhắc thêm lần nữa.
Future<void> openDayReminderFromNotice(
    BuildContext context, WidgetRef ref) async {
  final now = DateTime.now();
  if (now.hour * 60 + now.minute >=
      ref.read(appSettingsProvider).dayRemindMinutes) {
    unawaited(ref
        .read(sharedPreferencesProvider)
        .setString(_shownKey, DayReminder.dayKey(now)));
  }
  await showDayReminder(context);
}

/// Bảng cập nhật nhanh trạng thái các ca trong ngày hôm nay.
Future<void> showDayReminder(BuildContext context) async {
  if (_sheetOpen) return;
  _sheetOpen = true;
  try {
    await _showSheet(context);
  } finally {
    _sheetOpen = false;
  }
}

Future<void> _showSheet(BuildContext context) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => ConstrainedBox(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
        child: const DayReminderSheet(),
      ),
    );

class DayReminderSheet extends ConsumerWidget {
  const DayReminderSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = Day.of(DateTime.now());
    final shifts = [
      for (final s in ref.watch(shiftsProvider))
        if (Day.same(s.date, today)) s,
    ];
    final pending = shifts.where((s) => s.status.isPending).length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Cập nhật ca hôm nay'.tr,
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            pending == 0
                ? 'Đã cập nhật hết ca hôm nay.'.tr
                : 'Còn {0} ca chưa xong. Ca "Chưa làm hôm nay" sẽ dời sang ngày mai.'.trf([pending]),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        Flexible(
          child: shifts.isEmpty
              ? EmptyHint('Hôm nay không có ca nào.'.tr)
              : ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  itemCount: shifts.length,
                  separatorBuilder: (c, i) => const SizedBox(height: 8),
                  itemBuilder: (c, i) => _ReminderRow(shift: shifts[i]),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Xong'),
          ),
        ),
      ],
    );
  }
}

class _ReminderRow extends ConsumerWidget {
  const _ReminderRow({required this.shift});

  final Shift shift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final repo = ref.read(shiftRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);

    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
        HapticFeedback.selectionClick();
      } on ShiftRuleException catch (e) {
        showToast(messenger, e.message);
      } on InsufficientStockException catch (e) {
        showToast(messenger, e.toString());
      }
    }

    final open = shift.status.isPending;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(shift.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                StatusChip(
                    label: shift.status.label,
                    color: shift.status.color(context)),
              ],
            ),
            if (open) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonal(
                    onPressed: () =>
                        run(() => repo.setStatus(shift.id, ShiftStatus.done)),
                    child: Text('Đã làm'.tr),
                  ),
                  if (shift.status != ShiftStatus.inProgress)
                    OutlinedButton(
                      onPressed: () => run(() =>
                          repo.setStatus(shift.id, ShiftStatus.inProgress)),
                      child: Text('Đang làm'.tr),
                    ),
                  OutlinedButton(
                    onPressed: () => run(() => repo.slip(shift.id)),
                    child: Text('Chưa làm hôm nay'.tr),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
