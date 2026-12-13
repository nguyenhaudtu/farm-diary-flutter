import 'package:material_ui/material_ui.dart';
import '../widgets/seg_label.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/money_input_formatter.dart';
import '../../core/format/vn_format.dart';
import '../../core/format/vn_text.dart';
import '../../data/local/app_database.dart';
import '../../data/repositories/stock_repository.dart';
import '../../domain/models/stock_item.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/item_groups.dart';
import '../../data/repositories/image_repository.dart';
import '../../domain/models/item_image.dart';
import '../details/item_images.dart' show suggestNames;
import 'form_images.dart';
import 'form_kit.dart';
import '../../core/i18n/i18n.dart';

/// Kết quả form mặt hàng: id đã lưu, hoặc id mặt hàng có sẵn người dùng
/// chọn mở thay vì tạo trùng.
sealed class ItemFormResult {
  const ItemFormResult(this.itemId);
  final String itemId;
}

class ItemSaved extends ItemFormResult {
  const ItemSaved(super.itemId);
}

class OpenExisting extends ItemFormResult {
  const OpenExisting(super.itemId);
}

class MergeInto extends ItemFormResult {
  const MergeInto(super.itemId);
}

/// Thêm mặt hàng mới ([kind]) hoặc sửa ([itemId]).
Future<ItemFormResult?> showItemForm(
  BuildContext context, {
  StockKind kind = StockKind.pesticide,
  String? itemId,
}) {
  return showFormSheet<ItemFormResult>(
    context,
    title: itemId == null ? 'Thêm mặt hàng'.tr : 'Sửa mặt hàng'.tr,
    builder: (_) => _ItemForm(kind: kind, itemId: itemId),
  );
}

class _ItemForm extends ConsumerStatefulWidget {
  const _ItemForm({required this.kind, this.itemId});

  final StockKind kind;
  final String? itemId;

  @override
  ConsumerState<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends ConsumerState<_ItemForm> {
  late StockKind _kind = widget.kind;
  final _name = TextEditingController();
  final _group = TextEditingController();
  final _unit = TextEditingController();
  final _min = TextEditingController();
  final _composition = TextEditingController();
  final _usage = TextEditingController();
  final _phi = TextEditingController();
  final _dose = TextEditingController();
  final _doseUnit = TextEditingController();
  final _water = TextEditingController();
  final _note = TextEditingController();
  final _qty = TextEditingController();
  final _price = TextEditingController();
  DateTime _date = DateTime.now();

  /// Ảnh mới chọn trong form (sửa: chỉ thêm ảnh; ảnh cũ quản lý ở trang chi tiết).
  final _images = FormImagesState();
  late final ImageRepository _imageRepo;

  bool _loaded = false;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.itemId != null;

  @override
  void initState() {
    super.initState();
    _imageRepo = ref.read(imageRepositoryProvider);
    _name.addListener(() => setState(() {}));
    if (_editing) {
      ref.read(stockRepositoryProvider).item(widget.itemId!).then(_fill);
    } else {
      _loaded = true;
    }
  }

  void _fill(ItemRow r) {
    if (!mounted) return;
    setState(() {
      _kind = r.kind;
      _name.text = r.name;
      _group.text = r.groupName ?? '';
      _unit.text = r.unit;
      _min.text = qtyText(r.minStock == 0 ? null : r.minStock);
      _composition.text = r.composition ?? '';
      _usage.text = r.usage ?? '';
      _phi.text = r.phiDays?.toString() ?? '';
      _dose.text = qtyText(r.doseQty);
      _doseUnit.text = r.doseUnit ?? '';
      _water.text = qtyText(r.waterL);
      _note.text = r.note ?? '';
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _images.discardUnsaved(_imageRepo);
    for (final c in [
      _name, _group, _unit, _min, _composition, _usage, _phi, _dose,
      _doseUnit, _water, _note, _qty, _price,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final unit = _unit.text.trim();
    if (name.isEmpty || unit.isEmpty) {
      setState(() => _error = 'Cần nhập Tên và Đơn vị.'.tr);
      return;
    }
    final fields = ItemFields(
      name: name,
      unit: unit,
      groupName: _group.text,
      minStock: parseQty(_min.text) ?? 0,
      composition: _composition.text,
      usage: _usage.text,
      phiDays: int.tryParse(_phi.text.trim()),
      doseQty: parseQty(_dose.text),
      doseUnit: _doseUnit.text,
      waterL: parseQty(_water.text),
      note: _note.text,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(stockRepositoryProvider);
    final nav = Navigator.of(context);
    try {
      final String id;
      if (_editing) {
        id = widget.itemId!;
        await repo.updateItem(id, fields);
        if (_images.pending.isNotEmpty) {
          final cur = await repo.item(id);
          final existing = ItemImage.listFrom(cur.images).map((e) => e.name);
          final names = suggestNames(
              fields.name, DateTime.now(), _images.pending, existing);
          final list = _images.build(fields.name, DateTime.now());
          await repo.addImages(id, [
            for (var i = 0; i < list.length; i++) list[i].copyWith(name: names[i]),
          ]);
        }
      } else {
        final price = VnFormat.parseMoney(_price.text);
        id = await repo.createItem(
          kind: _kind,
          name: fields.name,
          unit: fields.unit,
          groupName: fields.groupName?.trim().isEmpty ?? true
              ? null
              : fields.groupName!.trim(),
          minStock: fields.minStock,
          composition: _blank(fields.composition),
          usage: _blank(fields.usage),
          phiDays: fields.phiDays,
          doseQty: fields.doseQty,
          doseUnit: _blank(fields.doseUnit),
          waterL: fields.waterL,
          note: _blank(fields.note),
          initialQty: parseQty(_qty.text),
          initialPrice: price?.toDouble(),
          initialDate: _date,
          images: [
            for (final i in _images.build(fields.name, DateTime.now()))
              i.toJson(),
          ],
        );
      }
      nav.pop(ItemSaved(id));
    } catch (e) {
      setState(() {
        _saving = false;
        _error = '$e';
      });
    }
  }

  static String? _blank(String? s) =>
      s == null || s.trim().isEmpty ? null : s.trim();

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final all = ref.watch(stockItemsProvider);
    final sameKind = all.where((i) => i.kind == _kind).toList();
    List<String> distinct(Iterable<String> v, String current) {
      final seen = <String>{};
      final out = <String>[];
      for (final s in v) {
        final t = s.trim();
        if (t.isEmpty || t == current.trim()) continue;
        if (seen.add(VnText.fold(t))) out.add(t);
      }
      out.sort(VnText.compare);
      return out;
    }

    final groups = distinct([
      ...sameKind.map((i) => i.group).where((g) => g != 'Khác'),
      for (final g in ref.watch(itemGroupsProvider(_kind)).map((g) => g.name)) g,
    ], _group.text);
    final units = distinct(sameKind.map((i) => i.unit), _unit.text);
    final similar = _name.text.trim().length < 2
        ? const <StockItem>[]
        : [
            for (final i in all)
              if (i.id != widget.itemId && VnText.similar(i.name, _name.text))
                i,
          ];
    final pesticide = _kind == StockKind.pesticide;

    return FormBody(
      saving: _saving,
      error: _error,
      onSave: _save,
      children: [
        // Ảnh: 2 nút Chọn ảnh / Chụp ảnh ở đầu form.
        FormImages(state: _images, onChanged: () => setState(() {})),
        formGap,
        if (!_editing) ...[
          SegmentedButton<StockKind>(
            style: segStyle,
            segments: [
              for (final k in StockKind.values)
                ButtonSegment(value: k, label: segLabel(k.label)),
            ],
            selected: {_kind},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          formGap,
        ],
        TextField(
          controller: _name,
          autofocus: !_editing,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'Tên *'.tr),
        ),
        if (similar.isNotEmpty)
          _SimilarCard(
            items: similar,
            editing: _editing,
            kind: _kind,
            onOpen: (id) => Navigator.of(context).pop(OpenExisting(id)),
            onMerge: (id) => Navigator.of(context).pop(MergeInto(id)),
          ),
        formGap,
        TextField(
          controller: _group,
          decoration: InputDecoration(labelText: 'Nhóm'.tr),
        ),
        SuggestChips(
          values: groups,
          onPick: (v) => setState(() => _group.text = v),
        ),
        formGap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _unit,
                    decoration: InputDecoration(
                        labelText: 'Đơn vị *'.tr, hintText: 'Chai 500ml, bao…'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _min,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText: 'Tối thiểu'.tr, helperText: 'Dưới mức này: Sắp hết'.tr),
              ),
            ),
          ],
        ),
        SuggestChips(
          values: units,
          onPick: (v) => setState(() => _unit.text = v),
        ),
        if (!_editing) ...[
          formGap,
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _qty,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration:
                      InputDecoration(labelText: 'Số lượng nhập'.tr),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [MoneyInputFormatter()],
                  decoration: InputDecoration(
                      labelText: 'Giá nhập / đơn vị'.tr, suffixText: 'đ'.tr),
                ),
              ),
            ],
          ),
          formGap,
          DateField(
            label: 'Ngày nhập'.tr,
            value: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
        ],
        formGap,
        TextField(
          controller: _composition,
          maxLines: null,
          decoration: InputDecoration(labelText: 'Thành phần'.tr),
        ),
        formGap,
        TextField(
          controller: _usage,
          maxLines: null,
          decoration: InputDecoration(labelText: 'Công dụng'.tr),
        ),
        if (pesticide) ...[
          formGap,
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _dose,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Liều lượng'.tr),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _doseUnit,
                  decoration: InputDecoration(
                      labelText: 'Đơn vị sử dụng'.tr, hintText: 'ml, g…'),
                ),
              ),
            ],
          ),
          formGap,
          // Bỏ ô Cách ly (PHI): giá trị cũ (nếu có) vẫn giữ nguyên khi lưu.
          TextField(
            controller: _water,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                labelText: 'Nước pha'.tr, suffixText: 'lít'.tr),
          ),
        ],
        formGap,
        TextField(
          controller: _note,
          maxLines: null,
          decoration: InputDecoration(labelText: 'Ghi chú'.tr),
        ),
      ],
    );
  }
}

/// "Có thể trùng với …": mở mặt hàng có sẵn, hoặc (khi sửa) gộp vào đó.
class _SimilarCard extends StatelessWidget {
  const _SimilarCard({
    required this.items,
    required this.editing,
    required this.kind,
    required this.onOpen,
    required this.onMerge,
  });

  final List<StockItem> items;
  final bool editing;
  final StockKind kind;
  final ValueChanged<String> onOpen;
  final ValueChanged<String> onMerge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 18, color: scheme.onTertiaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Có thể trùng với mặt hàng đã có'.tr,
                  style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onTertiaryContainer,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          for (final i in items.take(3))
            Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 26),
                    child: Text(
                      '${i.name} · ${i.kind.label} · '
                      '${VnFormat.number(i.quantity)} ${i.unit}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => onOpen(i.id),
                  child: Text('Mở'.tr),
                ),
                // Chỉ gộp được cùng loại (Phân thuốc ↔ Phân thuốc).
                if (editing && i.kind == kind)
                  TextButton(
                    onPressed: () => onMerge(i.id),
                    child: Text('Gộp'.tr),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
