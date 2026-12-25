import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../data/local/app_database.dart';
import '../../../data/repositories/garden_repository.dart';
import '../../../state/db_providers.dart';
import '../../../domain/services/plot_rows.dart';
import '../../forms/form_kit.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';
import '../../widgets/app_date_picker.dart';

/// Ô chọn ngày có thể để trống (kèm nút xóa ngày).
class OptionalDateField extends StatelessWidget {
  const OptionalDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await showAppDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(2015),
          lastDate: DateTime.now().add(const Duration(days: 730)),
        );
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: value == null
              ? const Icon(Icons.calendar_today_outlined)
              : IconButton(
                  tooltip: 'Xóa ngày'.tr,
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => onChanged(null),
                ),
        ),
        child: Text(
          value == null ? 'Chưa chọn'.tr : VnFormat.date(value!),
          style: value == null
              ? TextStyle(color: theme.colorScheme.onSurfaceVariant)
              : null,
        ),
      ),
    );
  }
}

String? _num(double? v) => v == null ? null : qtyText(v);

// ================================================================== Lô

/// Trả về id lô đã lưu, null nếu hủy.
Future<String?> showPlotForm(BuildContext context, {PlotRow? plot}) =>
    showFormSheet<String>(
      context,
      title: plot == null ? 'Thêm lô'.tr : 'Sửa lô'.tr,
      builder: (_) => _PlotForm(plot: plot),
    );

class _PlotForm extends ConsumerStatefulWidget {
  const _PlotForm({this.plot});
  final PlotRow? plot;

  @override
  ConsumerState<_PlotForm> createState() => _PlotFormState();
}

class _PlotFormState extends ConsumerState<_PlotForm> {
  late final _name = TextEditingController(text: widget.plot?.name);
  late final _area = TextEditingController(text: _num(widget.plot?.areaHa));
  late final _trees =
      TextEditingController(text: widget.plot?.treeCount?.toString());
  late final _note = TextEditingController(text: widget.plot?.note);
  late List<PlotRowSpec> _rows = PlotRows.decode(widget.plot?.treeRows);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    _trees.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final id = await ref.read(gardenRepositoryProvider).savePlot(
            id: widget.plot?.id,
            name: _name.text,
            areaHa: parseQty(_area.text),
            treeCount: int.tryParse(_trees.text.trim()),
            note: _note.text,
            rows: _rows,
          );
      nav.pop(id);
      showToast(
          messenger, widget.plot == null ? 'Đã thêm lô'.tr : 'Đã lưu lô'.tr);
    } on GardenException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FormBody(
        saving: _saving,
        error: _error,
        onSave: _save,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.plot == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Tên lô'.tr),
          ),
          formGap,
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _area,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: 'Diện tích'.tr, suffixText: 'ha'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                // Có sơ đồ hàng: số cây = tổng các hàng (không nhập tay).
                child: _rows.isEmpty
                    ? TextField(
                        controller: _trees,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: 'Số cây'.tr, suffixText: 'cây'.tr),
                      )
                    : InputDecorator(
                        decoration: InputDecoration(
                            labelText: 'Số cây'.tr,
                            suffixText: 'cây'.tr,
                            helperText: 'Theo sơ đồ hàng'.tr),
                        child: Text('${PlotRows.total(_rows)}'),
                      ),
              ),
            ],
          ),
          formGap,
          PlotRowsEditor(
            rows: _rows,
            onChanged: (r) => setState(() => _rows = r),
          ),
          formGap,
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(labelText: 'Ghi chú'.tr),
          ),
        ],
      );
}

// ============================================================ Cây theo tuổi

Future<void> showTreeGroupForm(
  BuildContext context, {
  required PlotRow plot,
  PlotTreeGroupRow? group,
}) =>
    showFormSheet<void>(
      context,
      title: group == null
          ? 'Thêm nhóm cây · {0}'.trf([plot.name])
          : 'Sửa nhóm cây'.tr,
      builder: (_) => _TreeGroupForm(plot: plot, group: group),
    );

class _TreeGroupForm extends ConsumerStatefulWidget {
  const _TreeGroupForm({required this.plot, this.group});
  final PlotRow plot;
  final PlotTreeGroupRow? group;

  @override
  ConsumerState<_TreeGroupForm> createState() => _TreeGroupFormState();
}

class _TreeGroupFormState extends ConsumerState<_TreeGroupForm> {
  late final _year = TextEditingController(
      text: '${widget.group?.plantedYear ?? DateTime.now().year - 3}');
  late final _count =
      TextEditingController(text: widget.group?.treeCount.toString());
  late final _variety = TextEditingController(text: widget.group?.variety);
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _year.dispose();
    _count.dispose();
    _variety.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await ref.read(gardenRepositoryProvider).saveTreeGroup(
            id: widget.group?.id,
            plotId: widget.plot.id,
            plantedYear: int.tryParse(_year.text.trim()) ?? 0,
            treeCount: int.tryParse(_count.text.trim()) ?? 0,
            variety: _variety.text,
          );
      nav.pop();
    } on GardenException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FormBody(
        saving: _saving,
        error: _error,
        onSave: _save,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _year,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'Năm trồng'.tr),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _count,
                  autofocus: widget.group == null,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: 'Số cây'.tr, suffixText: 'cây'.tr),
                ),
              ),
            ],
          ),
          formGap,
          TextField(
            controller: _variety,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
                labelText: 'Giống (không bắt buộc)'.tr, hintText: 'Dona, Ri6…'),
          ),
        ],
      );
}

// ================================================================== Vụ mùa

Future<void> showSeasonForm(BuildContext context, {SeasonRow? season}) =>
    showFormSheet<void>(
      context,
      title: season == null ? 'Thêm vụ'.tr : 'Sửa vụ'.tr,
      builder: (_) => _SeasonForm(season: season),
    );

class _SeasonForm extends ConsumerStatefulWidget {
  const _SeasonForm({this.season});
  final SeasonRow? season;

  @override
  ConsumerState<_SeasonForm> createState() => _SeasonFormState();
}

class _SeasonFormState extends ConsumerState<_SeasonForm> {
  late final _name = TextEditingController(
      text: widget.season?.name ?? 'Vụ {0}'.trf([DateTime.now().year]));
  late final _note = TextEditingController(text: widget.season?.note);
  late DateTime? _start = widget.season?.startDate;
  late DateTime? _end = widget.season?.endDate;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      await ref.read(gardenRepositoryProvider).saveSeason(
            id: widget.season?.id,
            name: _name.text,
            start: _start,
            end: _end,
            note: _note.text,
          );
      nav.pop();
      showToast(
          messenger, widget.season == null ? 'Đã thêm vụ'.tr : 'Đã lưu vụ'.tr);
    } on GardenException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => FormBody(
        saving: _saving,
        error: _error,
        onSave: _save,
        children: [
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: 'Tên vụ'.tr),
          ),
          formGap,
          OptionalDateField(
              label: 'Bắt đầu'.tr,
              value: _start,
              onChanged: (d) => setState(() => _start = d)),
          formGap,
          OptionalDateField(
              label: 'Kết thúc (để trống nếu vụ đang chạy)'.tr,
              value: _end,
              onChanged: (d) => setState(() => _end = d)),
          formGap,
          TextField(
            controller: _note,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(labelText: 'Ghi chú'.tr),
          ),
        ],
      );
}

// ======================================================= Chu kỳ ra hoa

Future<void> showCycleForm(BuildContext context, {CycleRow? cycle}) =>
    showFormSheet<void>(
      context,
      title: cycle == null ? 'Thêm chu kỳ ra hoa'.tr : 'Sửa chu kỳ ra hoa'.tr,
      builder: (_) => _CycleForm(cycle: cycle),
    );

class _CycleForm extends ConsumerStatefulWidget {
  const _CycleForm({this.cycle});
  final CycleRow? cycle;

  @override
  ConsumerState<_CycleForm> createState() => _CycleFormState();
}

class _CycleFormState extends ConsumerState<_CycleForm> {
  late final _note = TextEditingController(text: widget.cycle?.note);
  late String? _plotId = widget.cycle?.plotId;
  late String? _seasonId = widget.cycle?.seasonId;
  late DateTime? _bloom = widget.cycle?.bloomStartDate;
  late DateTime? _pollination = widget.cycle?.pollinationDate;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_plotId == null) {
      setState(() => _error = 'Chọn lô.'.tr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      await ref.read(gardenRepositoryProvider).saveCycle(
            id: widget.cycle?.id,
            plotId: _plotId!,
            seasonId: _seasonId,
            bloomStart: _bloom,
            pollination: _pollination,
            note: _note.text,
          );
      nav.pop();
      showToast(messenger, 'Đã lưu chu kỳ ra hoa'.tr);
    } on GardenException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plots = ref.watch(plotsStreamProvider).value ?? const <PlotRow>[];
    final seasons =
        ref.watch(seasonsStreamProvider).value ?? const <SeasonRow>[];
    return FormBody(
      saving: _saving,
      error: _error,
      onSave: _save,
      children: [
        DropdownButtonFormField<String>(
          initialValue: plots.any((p) => p.id == _plotId) ? _plotId : null,
          decoration: InputDecoration(labelText: 'Lô'.tr),
          items: [
            for (final p in plots)
              DropdownMenuItem(value: p.id, child: Text(p.name)),
          ],
          onChanged: (v) => setState(() => _plotId = v),
        ),
        formGap,
        DropdownButtonFormField<String?>(
          initialValue:
              seasons.any((s) => s.id == _seasonId) ? _seasonId : null,
          decoration: InputDecoration(labelText: 'Vụ (không bắt buộc)'.tr),
          items: [
            DropdownMenuItem<String?>(
                value: null, child: Text('Không chọn'.tr)),
            for (final s in seasons)
              DropdownMenuItem<String?>(value: s.id, child: Text(s.name)),
          ],
          onChanged: (v) => setState(() => _seasonId = v),
        ),
        formGap,
        OptionalDateField(
            label: 'Ngày làm bông'.tr,
            value: _bloom,
            onChanged: (d) => setState(() => _bloom = d)),
        formGap,
        OptionalDateField(
            label: 'Ngày xổ nhụy (tính tuổi trái)'.tr,
            value: _pollination,
            onChanged: (d) => setState(() => _pollination = d)),
        formGap,
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(labelText: 'Ghi chú'.tr),
        ),
      ],
    );
  }
}

// ======================================================== Sơ đồ hàng

/// Sơ đồ hàng của lô: tạo nhanh "số hàng × cây mỗi hàng" (cùng năm trồng),
/// rồi sửa từng hàng (số cây, năm trồng). Số cây theo tuổi tính từ đây.
class PlotRowsEditor extends StatefulWidget {
  const PlotRowsEditor(
      {super.key, required this.rows, required this.onChanged});

  final List<PlotRowSpec> rows;
  final ValueChanged<List<PlotRowSpec>> onChanged;

  @override
  State<PlotRowsEditor> createState() => _PlotRowsEditorState();
}

class _PlotRowsEditorState extends State<PlotRowsEditor> {
  final _count = TextEditingController();
  final _perRow = TextEditingController();
  final _year = TextEditingController();
  bool _open = false;

  @override
  void dispose() {
    _count.dispose();
    _perRow.dispose();
    _year.dispose();
    super.dispose();
  }

  void _add() {
    final n = int.tryParse(_count.text.trim()) ?? 0;
    final per = int.tryParse(_perRow.text.trim()) ?? 0;
    if (n <= 0 || per <= 0) return;
    final y = int.tryParse(_year.text.trim());
    final room = PlotRows.maxRows - widget.rows.length;
    widget.onChanged(
        [...widget.rows, ...PlotRows.grid(n.clamp(0, room), per, y)]);
    _count.clear();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _edit(int i) async {
    final r = widget.rows[i];
    final count = TextEditingController(text: '${r.count}');
    final year = TextEditingController(text: r.year?.toString() ?? '');
    final res = await showAppDialog<PlotRowSpec>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hàng {0}'.trf([i + 1])),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: count,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration:
                InputDecoration(labelText: 'Số cây'.tr, suffixText: 'cây'.tr),
          ),
          formGap,
          TextField(
            controller: year,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
                labelText: 'Năm trồng'.tr, hintText: 'Để trống nếu chưa rõ'.tr),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text('Hủy'.tr)),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(count.text.trim()) ?? 0;
              if (n <= 0) return;
              Navigator.pop(
                  ctx, PlotRowSpec(n, int.tryParse(year.text.trim())));
            },
            child: Text('Lưu'.tr),
          ),
        ],
      ),
    );
    count.dispose();
    year.dispose();
    if (res == null) return;
    widget.onChanged([...widget.rows]..[i] = res);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = widget.rows;
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final summary = rows.isEmpty
        ? 'Chưa chia hàng — nhập Số cây ở trên.'.tr
        : [
            '{0} hàng · {1} cây'.trf([rows.length, PlotRows.total(rows)]),
            for (final (y, n, _) in PlotRows.byYear(rows))
              y == null
                  ? '{0} hàng chưa rõ năm'.trf([n])
                  : 'trồng {0}: {1} hàng'.trf([y, n]),
          ].join(' · ');
    Widget num(TextEditingController c, String label, {String? hint}) =>
        Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
                labelText: label, hintText: hint, isDense: true),
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.view_week_outlined),
          title: Text('Sơ đồ hàng'.tr),
          subtitle: Text(summary, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: AnimatedRotation(
            turns: _open ? 0.5 : 0,
            duration: const Duration(milliseconds: 200),
            child: const Icon(Icons.expand_more_rounded),
          ),
          onTap: () => setState(() => _open = !_open),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      num(_count, 'Số hàng'.tr),
                      const SizedBox(width: 8),
                      num(_perRow, 'Cây/hàng'.tr),
                      const SizedBox(width: 8),
                      num(_year, 'Năm trồng'.tr,
                          hint: '${DateTime.now().year}'),
                    ]),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      FilledButton.tonalIcon(
                        onPressed: _add,
                        icon: const Icon(Icons.add_rounded),
                        label: Text('Thêm hàng'.tr),
                      ),
                      if (rows.isNotEmpty)
                        TextButton.icon(
                          onPressed: () => widget.onChanged(const []),
                          icon: const Icon(Icons.clear_all_rounded),
                          label: Text('Bỏ sơ đồ hàng'.tr),
                        ),
                    ]),
                    for (final (i, r) in rows.indexed)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('Hàng {0} · {1} cây'.trf([i + 1, r.count]),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                            r.year == null
                                ? 'Chưa rõ năm trồng'.tr
                                : 'Trồng {0}'.trf([r.year]),
                            style: muted),
                        onTap: () => _edit(i),
                        trailing: IconButton(
                          tooltip: 'Xóa hàng'.tr,
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () =>
                              widget.onChanged([...rows]..removeAt(i)),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
