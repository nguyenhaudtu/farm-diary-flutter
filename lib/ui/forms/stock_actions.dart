import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/money_input_formatter.dart';
import '../../core/format/vn_format.dart';
import '../../core/format/vn_text.dart';
import '../../data/repositories/stock_repository.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/models/stock_item.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/navigation/detail_state.dart';
import '../widgets/common.dart';
import 'form_kit.dart';
import 'item_form.dart';
import '../../core/i18n/i18n.dart';

/// Menu thao tác của mặt hàng.
enum StockAction {
  stockIn('Nhập', Icons.south_west_rounded),
  stockOut('Xuất', Icons.north_east_rounded),
  audit('Kiểm kê', Icons.fact_check_outlined),
  edit('Sửa', Icons.edit_outlined),
  merge('Gộp vào…', Icons.merge_rounded),
  delete('Xóa', Icons.delete_outline_rounded);

  const StockAction(this._label, this.icon);
  final String _label;
  String get label => _label.tr;
  final IconData icon;
}

/// Chạy một thao tác trên [item]. [onOpen] mở mặt hàng khác tại cùng khung
/// (gộp xong / mở mặt hàng trùng); [onClose] đóng khung (đã xóa).
Future<void> runStockAction(
  BuildContext context,
  WidgetRef ref,
  StockItem item,
  StockAction action, {
  required ValueChanged<DetailRef> onOpen,
  required VoidCallback onClose,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = ref.read(undoRepositoryProvider);
  final repo = ref.read(stockRepositoryProvider);
  switch (action) {
    case StockAction.stockIn:
    case StockAction.stockOut:
    case StockAction.audit:
      final done = await showMoveForm(context, item, action);
      if (done != null) showUndoToast(messenger, undo, done);
    case StockAction.edit:
      final r = await showItemForm(context, itemId: item.id);
      switch (r) {
        case ItemSaved():
          showUndoToast(messenger, undo, 'Đã lưu "{0}"'.trf([item.name]));
        case OpenExisting(:final itemId):
          onOpen(DetailRef.stockItem(itemId));
        case MergeInto(:final itemId):
          if (!context.mounted) return;
          await _confirmMerge(context, ref, item, itemId,
              onOpen: onOpen, messenger: messenger);
        case null:
          break;
      }
    case StockAction.merge:
      final target = await pickMergeTarget(context, item);
      if (target == null || !context.mounted) return;
      await _confirmMerge(context, ref, item, target,
          onOpen: onOpen, messenger: messenger);
    case StockAction.delete:
      final ok = await _confirm(
        context,
        title: 'Xóa "{0}"?'.trf([item.name]),
        body: 'Các phiếu nhập / kiểm kê của mặt hàng này cũng bị xóa. Có thể Hoàn tác.'.tr,
        action: 'Xóa'.tr,
      );
      if (!ok) return;
      try {
        await repo.deleteItem(item.id);
        onClose();
        showUndoToast(messenger, undo, 'Đã xóa "{0}"'.trf([item.name]));
      } on ItemInUseException catch (e) {
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Chưa xóa được'.tr),
            content: Text('$e'),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('Đã hiểu'.tr),
              ),
            ],
          ),
        );
      }
  }
}

Future<void> _confirmMerge(
  BuildContext context,
  WidgetRef ref,
  StockItem from,
  String intoId, {
  required ValueChanged<DetailRef> onOpen,
  required ScaffoldMessengerState messenger,
}) async {
  final into =
      ref.read(stockItemsProvider).where((i) => i.id == intoId).firstOrNull;
  if (into == null) return;
  final ok = await _confirm(
    context,
    title: 'Gộp vào "{0}"?'.trf([into.name]),
    body: 'Toàn bộ phiếu nhập/xuất, dòng phân thuốc trong ca và công thức của "{0}" chuyển sang "{1}"; tồn và giá BQ tính lại. "{2}" bị xóa. Có thể Hoàn tác.'.trf([from.name, into.name, from.name]),
    action: 'Gộp'.tr,
  );
  if (!ok) return;
  final undo = ref.read(undoRepositoryProvider);
  try {
    await ref
        .read(stockRepositoryProvider)
        .merge(fromId: from.id, intoId: into.id);
    onOpen(DetailRef.stockItem(into.id));
    showUndoToast(messenger, undo, 'Đã gộp vào "{0}"'.trf([into.name]));
  } catch (e) {
    showToast(messenger, '$e');
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text('Hủy'.tr),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

// ------------------------------------------------------------ Nhập / Xuất / Kiểm kê

/// Trả về câu báo kết quả nếu đã lưu.
Future<String?> showMoveForm(
  BuildContext context,
  StockItem item,
  StockAction action,
) {
  final title = switch (action) {
    StockAction.stockIn => 'Nhập "{0}"'.trf([item.name]),
    StockAction.stockOut => 'Xuất "{0}"'.trf([item.name]),
    _ => 'Kiểm kê "{0}"'.trf([item.name]),
  };
  return showFormSheet<String>(
    context,
    title: title,
    builder: (_) => _MoveForm(item: item, action: action),
  );
}

class _MoveForm extends ConsumerStatefulWidget {
  const _MoveForm({required this.item, required this.action});

  final StockItem item;
  final StockAction action;

  @override
  ConsumerState<_MoveForm> createState() => _MoveFormState();
}

class _MoveFormState extends ConsumerState<_MoveForm> {
  late final _qty = TextEditingController(
      text: widget.action == StockAction.audit
          ? qtyText(widget.item.quantity)
          : '');
  late final _price = TextEditingController(
      text: widget.item.avgPrice > 0
          ? VnFormat.number(widget.item.avgPrice)
          : '');
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qty.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _audit => widget.action == StockAction.audit;

  Future<void> _save() async {
    final q = parseQty(_qty.text);
    if (q == null || q < 0 || (!_audit && q == 0)) {
      setState(() => _error = 'Số lượng chưa đúng.'.tr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(stockRepositoryProvider);
    final nav = Navigator.of(context);
    final unit = widget.item.unit;
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    try {
      String msg;
      switch (widget.action) {
        case StockAction.stockIn:
          await repo.addMove(
            itemId: widget.item.id,
            type: StockMoveType.nhap,
            date: _date,
            qty: q,
            unitCost: VnFormat.parseMoney(_price.text)?.toDouble(),
            note: note,
          );
          msg = 'Đã nhập {0} {1}'.trf([VnFormat.number(q), unit]);
        case StockAction.stockOut:
          await repo.addMove(
            itemId: widget.item.id,
            type: StockMoveType.xuat,
            date: _date,
            qty: q,
            note: note,
          );
          msg = 'Đã xuất {0} {1}'.trf([VnFormat.number(q), unit]);
        default:
          final id = await repo.adjustTo(
            itemId: widget.item.id,
            actual: q,
            date: _date,
            note: note,
          );
          msg = id == null
              ? 'Tồn khớp sổ sách — không cần phiếu kiểm kê'.tr
              : 'Đã kiểm kê: tồn thực tế {0} {1}'.trf([VnFormat.number(q), unit]);
      }
      nav.pop(msg);
    } on InsufficientStockException catch (e) {
      setState(() {
        _saving = false;
        _error = '$e';
      });
    } catch (e) {
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final q = parseQty(_qty.text);
    final hint = switch (widget.action) {
      StockAction.stockOut =>
        'Tồn hiện tại: {0} {1}'.trf([VnFormat.number(item.quantity), item.unit]),
      StockAction.audit => q == null
          ? 'Sổ sách: {0} {1}'.trf([VnFormat.number(item.quantity), item.unit])
          : 'Sổ sách: {0} · chênh lệch {1}{2} {3}'.trf([VnFormat.number(item.quantity), q - item.quantity >= 0 ? '+' : '−', VnFormat.number((q - item.quantity).abs()), item.unit]),
      _ => 'Tồn hiện tại: {0} {1} · giá BQ {2}'.trf([VnFormat.number(item.quantity), item.unit, VnFormat.moneyCompact(item.avgPrice)]),
    };
    return FormBody(
      saving: _saving,
      error: _error,
      onSave: _save,
      saveLabel: switch (widget.action) {
        StockAction.stockIn => 'Nhập kho'.tr,
        StockAction.stockOut => 'Xuất kho'.tr,
        _ => 'Lưu kiểm kê'.tr,
      },
      children: [
        Text(hint, style: muted),
        formGap,
        TextField(
          controller: _qty,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: InputDecoration(
            labelText: _audit ? 'Tồn thực tế'.tr : 'Số lượng'.tr,
            suffixText: item.unit,
          ),
        ),
        if (widget.action == StockAction.stockIn) ...[
          formGap,
          TextField(
            controller: _price,
            keyboardType: TextInputType.number,
            inputFormatters: const [MoneyInputFormatter()],
            decoration: InputDecoration(
              labelText: 'Giá nhập / {0}'.trf([item.unit]),
              suffixText: 'đ'.tr,
              helperText: 'Giá BQ tính lại theo bình quân gia quyền'.tr,
            ),
          ),
        ],
        formGap,
        DateField(
          label: 'Ngày'.tr,
          value: _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        formGap,
        TextField(
          controller: _note,
          decoration: InputDecoration(labelText: 'Ghi chú'.tr),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------ Chọn mặt hàng để gộp

/// Chọn mặt hàng đích (cùng loại); tên gần giống xếp trước.
Future<String?> pickMergeTarget(BuildContext context, StockItem item) {
  return showFormSheet<String>(
    context,
    title: 'Gộp "{0}" vào…'.trf([item.name]),
    builder: (_) => _MergePicker(item: item),
  );
}

class _MergePicker extends ConsumerStatefulWidget {
  const _MergePicker({required this.item});

  final StockItem item;

  @override
  ConsumerState<_MergePicker> createState() => _MergePickerState();
}

class _MergePickerState extends ConsumerState<_MergePicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final candidates = [
      for (final i in ref.watch(stockItemsProvider))
        if (i.id != widget.item.id &&
            i.kind == widget.item.kind &&
            VnText.contains('${i.name} ${i.group}', _q))
          i,
    ];
    bool near(StockItem i) => VnText.similar(i.name, widget.item.name);
    candidates.sort((a, b) {
      final c = (near(b) ? 1 : 0) - (near(a) ? 1 : 0);
      return c != 0 ? c : VnText.compare(a.name, b.name);
    });
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Tìm mặt hàng cùng loại'.tr,
              isDense: true,
            ),
          ),
        ),
        Flexible(
          child: candidates.isEmpty
              ? EmptyHint('Không có mặt hàng cùng loại phù hợp.'.tr)
              : ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                  itemCount: candidates.length,
                  itemBuilder: (context, i) {
                    final c = candidates[i];
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 5,
                        backgroundColor: c.level.color(context),
                      ),
                      minLeadingWidth: 12,
                      title: Text(c.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${c.group} · ${VnFormat.number(c.quantity)} ${c.unit}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: near(c)
                          ? StatusChip(
                              label: 'Gần giống'.tr,
                              color: theme.colorScheme.tertiary)
                          : null,
                      onTap: () => Navigator.of(context).pop(c.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
