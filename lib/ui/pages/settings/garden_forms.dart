import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../data/local/app_database.dart';
import '../../../data/repositories/garden_repository.dart';
import '../../../state/db_providers.dart';
import '../../forms/form_kit.dart';
import '../../../core/i18n/i18n.dart';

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
        final picked = await showDatePicker(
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

Future<void> showPlotForm(BuildContext context, {PlotRow? plot}) =>
    showFormSheet<void>(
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
    final undo = ref.read(undoRepositoryProvider);
    try {
      await ref.read(gardenRepositoryProvider).savePlot(
            id: widget.plot?.id,
            name: _name.text,
            areaHa: parseQty(_area.text),
            treeCount: int.tryParse(_trees.text.trim()),
            note: _note.text,
          );
      nav.pop();
      showUndoToast(messenger, undo,
          widget.plot == null ? 'Đã thêm lô'.tr : 'Đã lưu lô'.tr);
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
                child: TextField(
                  controller: _trees,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: 'Số cây'.tr, suffixText: 'cây'.tr),
                ),
              ),
            ],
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
      title: group == null ? 'Thêm nhóm cây · {0}'.trf([plot.name]) : 'Sửa nhóm cây'.tr,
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
    final undo = ref.read(undoRepositoryProvider);
    try {
      await ref.read(gardenRepositoryProvider).saveSeason(
            id: widget.season?.id,
            name: _name.text,
            start: _start,
            end: _end,
            note: _note.text,
          );
      nav.pop();
      showUndoToast(messenger, undo,
          widget.season == null ? 'Đã thêm vụ'.tr : 'Đã lưu vụ'.tr);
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
    final undo = ref.read(undoRepositoryProvider);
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
      showUndoToast(messenger, undo, 'Đã lưu chu kỳ ra hoa'.tr);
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
    final seasons = ref.watch(seasonsStreamProvider).value ?? const <SeasonRow>[];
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
          initialValue: seasons.any((s) => s.id == _seasonId) ? _seasonId : null,
          decoration: InputDecoration(labelText: 'Vụ (không bắt buộc)'.tr),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text('Không chọn'.tr)),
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
