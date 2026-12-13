import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/layout/breakpoints.dart';
import '../../data/repositories/undo_repository.dart';
import '../../core/i18n/i18n.dart';

/// Mở form: màn rộng → hộp thoại giữa màn (rộng tối đa 560 px);
/// điện thoại → bảng trượt lên, tự đẩy lên khi bàn phím mở.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(BuildContext context) builder,
}) {
  if (context.isWide) {
    return showDialog<T>(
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
  return showModalBottomSheet<T>(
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
  FormBody({
    super.key,
    required this.children,
    required this.onSave,
    this.saveLabel,
    this.saving = false,
    this.error,
  });

  final List<Widget> children;
  final VoidCallback? onSave;
  final String? saveLabel;
  final bool saving;
  final String? error;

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
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('Hủy'.tr),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: saving ? null : onSave,
                  child: Text(saving ? 'Đang lưu…'.tr : (saveLabel ?? 'Lưu'.tr)),
                ),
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
        final picked = await showDatePicker(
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
        child: Row(
          children: [
            for (final v in values)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  label: Text(v),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onPick(v),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Thông báo kèm nút Hoàn tác (tự tắt sau 4 giây).
void showUndoToast(
  ScaffoldMessengerState messenger,
  UndoRepository undo,
  String text,
) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(text),
      persist: false,
      duration: const Duration(seconds: 4),
      action: SnackBarAction(
          label: 'Hoàn tác'.tr, onPressed: () => runUndo(messenger, undo)),
    ));
}

/// Hoàn tác (hoặc Làm lại nếu [redo]); báo lý do nếu bị chặn.
Future<String?> runUndo(ScaffoldMessengerState messenger, UndoRepository undo,
    {bool redo = false}) async {
  try {
    return await (redo ? undo.redo() : undo.undo());
  } on UndoBlockedException catch (e) {
    showToast(messenger, e.message.tr);
    return null;
  }
}

void showToast(ScaffoldMessengerState messenger, String text) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
