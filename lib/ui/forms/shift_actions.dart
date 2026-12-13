import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../data/repositories/shift_repository.dart';
import '../../data/system/notification_port.dart';
import '../../state/day_reminder_scheduler.dart';
import '../../domain/services/shift_rules.dart';
import '../../state/db_providers.dart';
import '../../state/settings/app_settings.dart';
import 'form_kit.dart';
import 'shift_form.dart';
import '../../core/i18n/i18n.dart';

/// Thêm ca (form) rồi báo kèm Hoàn tác. Trả về id ca (đầu chuỗi) hoặc null.
Future<String?> addShift(
  BuildContext context,
  WidgetRef ref, {
  DateTime? date,
  ShiftInput? initial,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = ref.read(undoRepositoryProvider);
  final id = await showShiftForm(context, date: date, initial: initial);
  if (id != null) showUndoToast(messenger, undo, 'Đã thêm ca'.tr);
  return id;
}

/// Sửa ca. Xong (Lưu hay Hủy) đều quay lại trang chi tiết ca đang mở bên dưới.
Future<String?> editShift(
    BuildContext context, WidgetRef ref, String shiftId) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = ref.read(undoRepositoryProvider);
  final id = await showShiftForm(context, shiftId: shiftId);
  if (id != null) showUndoToast(messenger, undo, 'Đã lưu ca'.tr);
  return id;
}

/// "Nhân bản ca": chọn ca gần đây (hoặc ca mẫu) → form Thêm ca điền sẵn.
Future<String?> cloneShiftFlow(
  BuildContext context,
  WidgetRef ref, {
  bool templates = false,
  DateTime? date,
}) async {
  final src = await pickShiftToCopy(context, templates: templates);
  if (src == null || !context.mounted) return null;
  final repo = ref.read(shiftRepositoryProvider);
  final day =
      date ?? repo.defaultNewShiftDate(diarySelectedDay: diaryDayHint(ref));
  final input = (await repo.inputOf(src)).asCopy(day);
  if (!context.mounted) return null;
  return addShift(context, ref, date: day, initial: input);
}

/// Nhân bản thẳng ca [shiftId] sang ngày [date] rồi mở form Thêm ca điền sẵn.
Future<String?> duplicateShiftForm(
  BuildContext context,
  WidgetRef ref,
  String shiftId, {
  DateTime? date,
}) async {
  final repo = ref.read(shiftRepositoryProvider);
  final day =
      date ?? repo.defaultNewShiftDate(diarySelectedDay: diaryDayHint(ref));
  try {
    final input = (await repo.inputOf(shiftId)).asCopy(day);
    if (!context.mounted) return null;
    return await addShift(context, ref, date: day, initial: input);
  } on ShiftRuleException catch (e) {
    if (context.mounted) showToast(ScaffoldMessenger.of(context), e.message);
    return null;
  }
}

/// Mã thông báo ổn định theo id ca (không phụ thuộc lần chạy).
int remindNotificationId(String shiftId) => shiftNotificationId(shiftId);

/// "Nhắc lại": chọn một ca đã làm trước đó → chọn ngày → tạo ca "Chưa làm"
/// bản sao vào ngày đó và hẹn thông báo của ứng dụng lúc 7h sáng hôm đó.
Future<String?> remindShiftFlow(BuildContext context, WidgetRef ref) async {
  final src = await pickShiftToCopy(context, templates: false);
  if (src == null || !context.mounted) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final picked = await showDatePicker(
    context: context,
    helpText: 'Chọn ngày nhắc lại'.tr,
    initialDate: today.add(const Duration(days: 1)),
    firstDate: today,
    lastDate: today.add(const Duration(days: 365)),
  );
  if (picked == null || !context.mounted) return null;
  return scheduleRemind(context, ref, src, picked);
}

/// Tạo ca "Chưa làm" bản sao của [src] vào ngày [picked] và hẹn thông báo 7h sáng hôm đó.
Future<String?> scheduleRemind(
    BuildContext context, WidgetRef ref, String src, DateTime picked) async {
  final now = DateTime.now();
  final messenger = ScaffoldMessenger.of(context);
  final undo = ref.read(undoRepositoryProvider);
  final repo = ref.read(shiftRepositoryProvider);
  try {
    final id = await repo.duplicate(src, picked);
    final name = (await repo.inputOf(id)).title ?? 'ca làm'.tr;
    final at = DateTime(picked.year, picked.month, picked.day, 7);
    if (at.isAfter(now) && ref.read(appSettingsProvider).remindByApp) {
      try {
        await ref.read(notificationPortProvider).scheduleOnce(
              remindNotificationId(id),
              at,
              'Nhắc lại ca làm'.tr,
              'Hôm nay cần làm: {0}'.trf([name]),
            );
      } on Object {
        // Không có quyền thông báo: ca vẫn nằm trong lịch.
      }
    }
    showUndoToast(
        messenger, undo, 'Đã hẹn nhắc lại vào {0}'.trf([VnFormat.date(picked)]));
    return id;
  } on ShiftRuleException catch (e) {
    showToast(messenger, e.message);
    return null;
  }
}

/// "Lưu mẫu": hỏi tên rồi lưu ca làm ca mẫu (để trống = bỏ mẫu).
Future<void> saveShiftTemplate(
  BuildContext context,
  WidgetRef ref, {
  required String shiftId,
  required String suggestedName,
  String? currentName,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = ref.read(undoRepositoryProvider);
  final repo = ref.read(shiftRepositoryProvider);
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => _TemplateNameDialog(
      initial: currentName ?? suggestedName,
      canClear: currentName != null,
    ),
  );
  if (name == null) return;
  await repo.saveTemplate(shiftId, name);
  showUndoToast(messenger, undo,
      name.trim().isEmpty ? 'Đã bỏ ca mẫu'.tr : 'Đã lưu ca mẫu "{0}"'.trf([name.trim()]));
}

/// Hộp thoại nhập tên ca mẫu (tự quản lý ô nhập để hủy đúng lúc).
class _TemplateNameDialog extends StatefulWidget {
  const _TemplateNameDialog({required this.initial, required this.canClear});

  final String initial;
  final bool canClear;

  @override
  State<_TemplateNameDialog> createState() => _TemplateNameDialogState();
}

class _TemplateNameDialogState extends State<_TemplateNameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Lưu làm ca mẫu'.tr),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: 'Tên ca mẫu'.tr),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Hủy'.tr)),
        if (widget.canClear)
          TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: Text('Bỏ mẫu'.tr)),
        FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text),
            child: Text('Lưu'.tr)),
      ],
    );
  }
}

