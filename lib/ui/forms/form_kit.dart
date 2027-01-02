import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/layout/breakpoints.dart';
import '../../core/i18n/i18n.dart';
import '../../state/app_lock.dart';
import '../shell/old_app_bar.dart';
import '../widgets/app_popups.dart';
import '../widgets/app_date_picker.dart';
import '../widgets/choice.dart';

/// Mở form: màn rộng → hộp thoại giữa màn (rộng tối đa 560 px);
/// điện thoại → bảng trượt lên, tự đẩy lên khi bàn phím mở.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext context) builder,
}) {
  if (context.isWide) {
    return showAppDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
          ),
          child: _FormFrame(title: title, child: builder(ctx)),
        ),
      ),
    );
  }
  return showAppSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
        ),
        child: _FormFrame(title: title, child: builder(ctx)),
      ),
    ),
  );
}

class _FormFrame extends StatelessWidget {
  const _FormFrame({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20, context.isWide ? 20 : 0, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'Đóng'.tr,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Flexible(child: child),
      ],
    );
  }
}

/// Thân form cuộn được + hàng nút cố định ở đáy.
class FormBody extends StatelessWidget {
  const FormBody({
    super.key,
    required this.children,
    required this.onSave,
    this.saveLabel,
    this.saving = false,
    this.savingLabel,
    this.error,
    this.cancelLabel,
    this.onCancel,
  });

  final List<Widget> children;
  final VoidCallback? onSave;
  final String? saveLabel;
  final bool saving;
  final String? savingLabel;
  final String? error;

  /// Đổi nút Hủy thành việc khác (form vẫn đóng được bằng nút X).
  final String? cancelLabel;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(error!, style: TextStyle(color: scheme.error)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: cancelLabel == null
                      ? () => Navigator.of(context).pop()
                      : onCancel,
                  child: Text(cancelLabel ?? 'Hủy'.tr),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Consumer(builder: (context, ref, _) {
                  // Bản cũ: không lưu được, nút thành Cập nhật.
                  final locked =
                      ref.watch(appLockProvider.select((s) => s.locked));
                  return FilledButton(
                    onPressed: saving
                        ? null
                        : locked
                            ? () => startAppUpdate(context, ref)
                            : onSave,
                    child: Text(saving
                        ? (savingLabel ?? 'Đang lưu…'.tr)
                        : locked
                            ? 'Cập nhật để lưu'.tr
                            : (saveLabel ?? 'Lưu'.tr)),
                  );
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Khoảng cách chuẩn giữa các ô nhập.
const formGap = SizedBox(height: 12);

/// Đọc số lượng kiểu Việt Nam: "1,5" hoặc "1.5" → 1.5; "1.250" → 1250
/// (dấu chấm + đúng 3 chữ số sau = phân cách nghìn).
double? parseQty(String input) {
  var s = input.trim().replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}

/// Số lượng hiển thị trong ô nhập: 1.5 → "1,5"; 3.0 → "3".
String qtyText(double? v) {
  if (v == null) return '';
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toString().replaceAll('.', ',');
}

/// Ô chọn ngày (dd/mm/yyyy).
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await showAppDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2015),
          lastDate: DateTime.now().add(const Duration(days: 365)),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined),
        ),
        child: Text(VnFormat.date(value)),
      ),
    );
  }
}

/// Hàng gợi ý nhanh (chip) dưới ô nhập: bấm để điền.
class SuggestChips extends StatelessWidget {
  const SuggestChips({super.key, required this.values, required this.onPick});

  final List<String> values;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ChoiceTray(
          child: Row(
            spacing: ChoiceStyle.of(context).gap,
            children: [
              for (final v in values)
                ActionChip(
                  label: Text(v),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onPressed: () => onPick(v),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hỏi lại trước khi xóa (không còn Hoàn tác). Trả true khi người dùng bấm Xóa.
Future<bool> confirmDelete(BuildContext context, String title,
    {String? body}) async {
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body ?? 'Không hoàn tác được.'.tr),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: Text('Hủy'.tr)),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text('Xóa'.tr),
        ),
      ],
    ),
  );
  return ok == true;
}

void showToast(ScaffoldMessengerState messenger, String text) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
