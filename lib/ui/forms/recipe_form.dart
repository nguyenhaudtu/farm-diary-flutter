import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/vn_format.dart';
import '../../core/format/vn_text.dart';
import '../../data/repositories/recipe_repository.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/models/stock_item.dart';
import '../../domain/services/shift_form_rules.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../widgets/common.dart';
import 'form_kit.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/choice.dart';

/// Form Thêm / Sửa công thức. Trả về id công thức đã lưu (null nếu hủy).
/// [recipeId] = sửa; [initial] = điền sẵn (nhân bản, lưu từ ca / gợi ý).
Future<String?> showRecipeForm(
  BuildContext context, {
  String? recipeId,
  RecipeFields? initial,
}) {
  return showFormSheet<String>(
    context,
    title: recipeId == null ? 'Thêm công thức'.tr : 'Sửa công thức'.tr,
    builder: (_) => RecipeForm(recipeId: recipeId, initial: initial),
  );
}

class _Row {
  _Row(this.key, this.itemId, double qty)
      : qty = TextEditingController(text: qtyText(qty == 0 ? null : qty));

  final int key;
  final String itemId;
  final TextEditingController qty;
}

class RecipeForm extends ConsumerStatefulWidget {
  const RecipeForm({super.key, this.recipeId, this.initial});

  final String? recipeId;
  final RecipeFields? initial;

  @override
  ConsumerState<RecipeForm> createState() => _RecipeFormState();
}

class _RecipeFormState extends ConsumerState<RecipeForm> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _water = TextEditingController(
      text: qtyText(widget.initial?.waterL));
  late final _method =
      TextEditingController(text: widget.initial?.method ?? '');
  late final _note = TextEditingController(text: widget.initial?.note ?? '');
  late RecipeKind _kind = widget.initial?.kind ?? RecipeKind.phun;
  late GrowthStage? _stage = widget.initial?.stage;
  final _rows = <_Row>[];
  int _seq = 0;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final l in widget.initial?.lines ?? const <RecipeLine>[]) {
      _rows.add(_Row(_seq++, l.itemId, l.qty));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _water.dispose();
    _method.dispose();
    _note.dispose();
    for (final r in _rows) {
      r.qty.dispose();
    }
    super.dispose();
  }

  Future<void> _addItem() async {
    final id = await pickStockItem(
      context,
      exclude: {for (final r in _rows) r.itemId},
    );
    if (id == null || !mounted) return;
    setState(() => _rows.add(_Row(_seq++, id, 0)));
  }

  void _reorder(int from, int to) {
    setState(() => _rows.insert(to, _rows.removeAt(from)));
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nhập tên công thức.'.tr);
      return;
    }
    if (_rows.isEmpty) {
      setState(() => _error = 'Thêm ít nhất 1 phân thuốc / vật tư.'.tr);
      return;
    }
    final lines = <RecipeLine>[];
    for (final r in _rows) {
      final q = parseQty(r.qty.text);
      if (q == null || q <= 0) {
        setState(() => _error = 'Liều ở dòng {0} chưa đúng.'.trf([lines.length + 1]));
        return;
      }
      lines.add(RecipeLine(itemId: r.itemId, qty: q));
    }
    final dup = ref.read(recipesStreamProvider).value?.any((r) =>
            r.id != widget.recipeId &&
            VnText.fold(r.name) == VnText.fold(name)) ??
        false;
    if (dup) {
      setState(() => _error = 'Đã có công thức tên "{0}".'.trf([name]));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(recipeRepositoryProvider);
    final nav = Navigator.of(context);
    final f = RecipeFields(
      name: name,
      kind: _kind,
      stage: _stage,
      lines: lines,
      waterL: parseQty(_water.text),
      method: _method.text,
      note: _note.text,
    );
    try {
      final id = widget.recipeId;
      if (id == null) {
        nav.pop(await repo.create(f));
      } else {
        await repo.update(id, f);
        nav.pop(id);
      }
    } catch (e) {
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = {for (final i in ref.watch(stockItemsProvider)) i.id: i};
    return FormBody(
      saving: _saving,
      error: _error,
      onSave: _save,
      children: [
        TextField(
          controller: _name,
          autofocus: widget.recipeId == null && widget.initial == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'Tên công thức'.tr),
        ),
        formGap,
        Text('Loại'.tr, style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        ChipGroup(children: [
            for (final k in RecipeKind.values)
              ChoiceChip(
                label: Text(k.label),
                selected: _kind == k,
                onSelected: (_) => setState(() => _kind = k),
              ),
          ],
        ),
        formGap,
        Text('Giai đoạn'.tr, style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        ChipGroup(children: [
            ChoiceChip(
              label: Text('Mọi giai đoạn'.tr),
              selected: _stage == null,
              onSelected: (_) => setState(() => _stage = null),
            ),
            for (final s in GrowthStage.values)
              ChoiceChip(
                label: Text(s.label),
                selected: _stage == s,
                onSelected: (_) => setState(() => _stage = s),
              ),
          ],
        ),
        formGap,
        Row(
          children: [
            Expanded(
              child: Text('Thứ tự pha'.tr, style: theme.textTheme.labelLarge),
            ),
            if (_rows.length > 1)
              Text('Giữ tay nắm để kéo'.tr,
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 4),
        if (_rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Chưa có phân thuốc nào.'.tr),
          )
        else
          ReorderableListView(
            shrinkWrap: true,
            primary: false,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: _reorder,
            children: [
              for (var i = 0; i < _rows.length; i++)
                _LineTile(
                  key: ValueKey(_rows[i].key),
                  index: i,
                  row: _rows[i],
                  item: items[_rows[i].itemId],
                  onRemove: () => setState(() {
                    _rows.removeAt(i).qty.dispose();
                  }),
                ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _addItem,
            icon: const Icon(Icons.add_rounded),
            label: Text('Thêm phân thuốc / vật tư'.tr),
          ),
        ),
        formGap,
        TextField(
          controller: _water,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          decoration: InputDecoration(
            labelText: 'Lượng nước'.tr,
            suffixText: 'lít'.tr,
          ),
        ),
        formGap,
        TextField(
          controller: _method,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Cách pha'.tr,
            hintText: 'Vd: hòa riêng từng loại, khuấy đều rồi đổ chung'.tr,
          ),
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

class _LineTile extends StatelessWidget {
  const _LineTile({
    super.key,
    required this.index,
    required this.row,
    required this.item,
    required this.onRemove,
  });

  final int index;
  final _Row row;
  final StockItem? item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = item == null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Tooltip(
              message: 'Giữ và kéo để đổi thứ tự'.tr,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                child: Icon(Icons.drag_indicator_rounded,
                    color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ),
          CircleAvatar(
            radius: 11,
            backgroundColor: theme.colorScheme.primaryContainer,
            foregroundColor: theme.colorScheme.onPrimaryContainer,
            child: Text('${index + 1}', style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              missing ? 'Mặt hàng đã xóa'.tr : item!.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: missing ? theme.colorScheme.error : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: TextField(
              controller: row.qty,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                isDense: true,
                labelText: 'Liều'.tr,
              ),
            ),
          ),
          if (item != null) ...[
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 72),
              child: Text(item!.unit,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
          IconButton(
            tooltip: 'Bỏ dòng này'.tr,
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

/// Chọn một mặt hàng trong kho (cả Phân thuốc và Vật tư).
///
/// [allowedGroups] (theo loại việc của ca): chỉ hiện các nhóm này, có nút
/// "Hiện tất cả" để bỏ lọc.
Future<String?> pickStockItem(
  BuildContext context, {
  Set<String> exclude = const {},
  Set<String>? allowedGroups,
}) {
  return showFormSheet<String>(
    context,
    title: 'Chọn phân thuốc / vật tư'.tr,
    builder: (_) => _ItemPicker(exclude: exclude, allowedGroups: allowedGroups),
  );
}

class _ItemPicker extends ConsumerStatefulWidget {
  const _ItemPicker({required this.exclude, this.allowedGroups});

  final Set<String> exclude;
  final Set<String>? allowedGroups;

  @override
  ConsumerState<_ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends ConsumerState<_ItemPicker> {
  String _q = '';
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final allowed = _showAll ? null : widget.allowedGroups;
    final list = [
      for (final i in ref.watch(stockItemsProvider))
        if (!widget.exclude.contains(i.id) &&
            WorkMaterials.allows(allowed, i.group) &&
            VnText.contains('${i.name} ${i.group}', _q))
          i,
    ]..sort((a, b) {
        final k = a.kind.index - b.kind.index;
        return k != 0 ? k : VnText.compare(a.name, b.name);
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
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Tìm trong kho'.tr,
              isDense: true,
            ),
          ),
        ),
        if (widget.allowedGroups != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ChoiceTray(child: FilterChip(
                label: Text(_showAll
                    ? 'Đang hiện tất cả'.tr
                    : 'Chỉ {0} · Hiện tất cả'.trf([widget.allowedGroups!.join(' + ')])),
                selected: _showAll,
                onSelected: (v) => setState(() => _showAll = v),
              )),
            ),
          ),
        Flexible(
          child: list.isEmpty
              ? EmptyHint('Không có mặt hàng phù hợp.'.tr)
              : ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final c = list[i];
                    return ListTile(
                      title: Text(c.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${c.kind.label} · ${c.group} · '
                        '${VnFormat.number(c.quantity)} ${c.unit}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(context).pop(c.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
