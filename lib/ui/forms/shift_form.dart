import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/money_input_formatter.dart';
import '../../core/format/vn_format.dart';
import '../../data/local/app_database.dart' show RecipeRow;
import '../../data/repositories/recipe_repository.dart';
import '../../data/repositories/shift_repository.dart';
import '../../data/repositories/stock_repository.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/services/shift_weather.dart';
import '../../domain/services/work_type_config.dart';
import '../../state/work_type_config.dart';
import '../../domain/models/stock_item.dart';
import '../../domain/services/day.dart';
import '../../domain/services/shift_form_rules.dart';
import '../../domain/services/shift_naming.dart';
import '../../domain/services/shift_rules.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/nav_controller.dart';
import '../widgets/common.dart';
import '../../data/repositories/image_repository.dart';
import '../../domain/models/item_image.dart';
import 'form_images.dart';
import 'form_kit.dart';
import '../pages/settings/garden_forms.dart' show showPlotForm;
import 'recipe_form.dart' show pickStockItem;
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';
import '../widgets/choice.dart';

/// Form Thêm / Sửa ca làm. Trả về id ca đã lưu (ca đầu nếu là chuỗi), null nếu hủy.
///
/// - [shiftId] = sửa ca đó (nạp sẵn nội dung).
/// - [initial] = điền sẵn cho ca mới (nhân bản, ca mẫu).
/// - [date] = ngày gợi ý cho ca mới.
Future<String?> showShiftForm(
  BuildContext context, {
  String? shiftId,
  ShiftInput? initial,
  DateTime? date,
}) async {
  final container = ProviderScope.containerOf(context);
  final repo = container.read(shiftRepositoryProvider);
  ShiftInput? base = initial;
  if (shiftId != null) {
    try {
      base = await repo.inputOf(shiftId);
    } on ShiftRuleException {
      return null;
    }
  }
  if (!context.mounted) return null;
  return showFormSheet<String>(
    context,
    title: shiftId == null ? 'Thêm ca làm'.tr : 'Sửa ca làm'.tr,
    builder: (_) => ShiftForm(shiftId: shiftId, initial: base, date: date),
  );
}

/// Ngày đang chọn trên lịch Nhật ký — chỉ khi đang ở tab Nhật ký (docs/02 mục 1:
/// ngày mặc định của ca mới theo ngày đang xem).
DateTime? diaryDayHint(WidgetRef ref) =>
    ref.read(navControllerProvider).currentTab == AppTab.diary
        ? ref.read(diarySelectedDayProvider)
        : null;

/// Chọn một ca gần đây ([templates] = false) hoặc ca mẫu để nhân bản / điền sẵn.
Future<String?> pickShiftToCopy(BuildContext context,
        {required bool templates}) =>
    showFormSheet<String>(
      context,
      title: templates ? 'Chọn ca mẫu'.tr : 'Chọn ca gần đây'.tr,
      builder: (_) => _ShiftPicker(templates: templates),
    );

class _MatRow {
  _MatRow(this.itemId, double qty)
      : qty = TextEditingController(text: qtyText(qty == 0 ? null : qty)),
        open = qty == 0;
  final String itemId;
  final TextEditingController qty;

  /// Đang nhập số lượng; nhập xong thu còn một dòng.
  bool open;

  bool get valid => (parseQty(qty.text) ?? 0) > 0;
}

class _RecipeUse {
  _RecipeUse(this.recipeId, this.times);
  final String recipeId;
  int times;
}

class _LaborRow {
  _LaborRow({
    String worker = '',
    String task = '',
    this.kind = PayType.ngay,
    double units = 1,
    int price = 0,
    this.note,
  })  : worker = TextEditingController(text: worker),
        task = TextEditingController(text: task),
        units = TextEditingController(text: qtyText(units)),
        price = TextEditingController(
            text: price == 0 ? '' : VnFormat.number(price));
  final TextEditingController worker;
  final TextEditingController task;
  final TextEditingController units;
  final TextEditingController price;
  PayType kind;

  /// Ghi chú của dòng công: không sửa ở form, chỉ giữ lại khi lưu.
  final String? note;

  bool get isEmpty =>
      worker.text.trim().isEmpty && (VnFormat.parseMoney(price.text) ?? 0) == 0;

  void dispose() {
    worker.dispose();
    task.dispose();
    units.dispose();
    price.dispose();
  }
}

class ShiftForm extends ConsumerStatefulWidget {
  const ShiftForm({super.key, this.shiftId, this.initial, this.date});

  final String? shiftId;
  final ShiftInput? initial;
  final DateTime? date;

  @override
  ConsumerState<ShiftForm> createState() => _ShiftFormState();
}

class _ShiftFormState extends ConsumerState<ShiftForm> {
  bool get _editing => widget.shiftId != null;

  late DateTime _date;
  final _types = <WorkType>[];
  final _extra = <String>{};
  ShiftWeather? _weather;
  String? _weatherRaw;
  final _plotIds = <String>{};
  GrowthStage? _stage;
  GrowthStage? _stageHint;
  bool _stageTouched = false;
  final _title = TextEditingController();
  final _water = TextEditingController();
  final _note = TextEditingController();
  final _templateName = TextEditingController();
  final _days = TextEditingController(text: '2');
  bool _chain = false;
  bool _asTemplate = false;
  final _recipes = <_RecipeUse>[];
  String? _keepRecipeId;
  final _mats = <_MatRow>[];
  final _labor = <_LaborRow>[];
  bool _saving = false;
  String? _error;

  /// Ảnh của ca (sửa ca: ảnh cũ có thể bỏ; thêm: ảnh mới).
  late final FormImagesState _images = FormImagesState(
      existing: _editing
          ? ItemImage.listFrom(widget.initial?.images ?? const [])
          : const []);
  late final ImageRepository _imageRepo;

  @override
  void initState() {
    super.initState();
    _imageRepo = ref.read(imageRepositoryProvider);
    final repo = ref.read(shiftRepositoryProvider);
    final i = widget.initial;
    _date = Day.of(i != null && _editing
        ? i.date
        : widget.date ??
            repo.defaultNewShiftDate(diarySelectedDay: diaryDayHint(ref)));
    if (i != null) _apply(i, keepStage: true);
    if (i != null && _editing) {
      _weather = ShiftWeather.parse(i.weather);
      _weatherRaw = _weather == null ? i.weather : null;
      _stageTouched = i.stage != null;
      _asTemplate = (i.tplName ?? '').isNotEmpty;
      _templateName.text = i.tplName ?? '';
    }
    _refreshStageHint();
  }

  @override
  void dispose() {
    _images.discardUnsaved(_imageRepo);
    _title.dispose();
    _water.dispose();
    _note.dispose();
    _templateName.dispose();
    _days.dispose();
    for (final m in _mats) {
      m.qty.dispose();
    }
    for (final l in _labor) {
      l.dispose();
    }
    super.dispose();
  }

  /// Nạp nội dung một ca / ca mẫu vào form (không đổi ngày).
  void _apply(ShiftInput i, {bool keepStage = false}) {
    _types
      ..clear()
      ..addAll(i.workTypes);
    _extra
      ..clear()
      ..addAll(i.extraWorkCodes);
    _plotIds
      ..clear()
      ..addAll(i.plotIds);
    if (keepStage || i.stage != null) {
      _stage = i.stage;
      _stageTouched = i.stage != null;
    }
    _title.text = i.title ?? '';
    _water.text = qtyText(i.waterMin?.toDouble());
    _note.text = i.note ?? '';
    _keepRecipeId = i.recipeId;
    _recipes.clear();
    for (final m in _mats) {
      m.qty.dispose();
    }
    _mats
      ..clear()
      ..addAll([for (final m in i.materials) _MatRow(m.itemId, m.qty)]);
    for (final l in _labor) {
      l.dispose();
    }
    _labor
      ..clear()
      ..addAll([
        for (final l in i.labor)
          _LaborRow(
            worker: l.worker,
            task: l.task ?? '',
            kind: l.kind,
            units: l.units,
            price: l.unitPrice,
            note: l.note,
          ),
      ]);
  }

  Future<void> _refreshStageHint() async {
    final hint = await ref.read(shiftRepositoryProvider).suggestStage(_date,
        plotId: _plotIds.firstOrNull);
    if (!mounted) return;
    setState(() {
      _stageHint = hint;
      if (!_stageTouched) _stage = hint;
    });
  }

  Map<String, StockItem> get _items =>
      {for (final i in ref.read(stockItemsProvider)) i.id: i};

  /// Vật tư gộp của ca = công thức × số lần pha + dòng thêm tay.
  List<(String, double)> _merged() {
    final List<RecipeRow> all = ref.read(recipesStreamProvider).value ?? const [];
    final recipes = {for (final r in all) r.id: r};
    return RecipeMix.merge(
      recipes: [
        for (final u in _recipes)
          if (recipes[u.recipeId] case final r?)
            RecipeUseLines([
              for (final l in RecipeLine.listFrom(r.lines)) (l.itemId, l.qty),
            ], u.times),
      ],
      manual: [
        for (final m in _mats)
          if (parseQty(m.qty.text) case final q? when q > 0) (m.itemId, q),
      ],
    );
  }

  String _autoName() {
    final items = _items;
    return ShiftNaming.autoName(
      workTypes: _types,
      waterMin: int.tryParse(_water.text.trim()),
      extraLabels: [for (final c in _extra) WorkType.labelOf(c)],
      materialNames: [
        for (final (id, _) in _merged())
          if (items[id] != null) items[id]!.name,
      ],
    );
  }

  Set<String>? get _allowedGroups => WorkMaterials.allowedGroups(_types);

  Future<void> _addMaterial() async {
    final id = await pickStockItem(
      context,
      exclude: {for (final m in _mats) m.itemId},
      allowedGroups: _allowedGroups,
    );
    if (id == null) return;
    setState(() {
      for (final m in _mats) {
        if (m.valid) m.open = false;
      }
      _mats.add(_MatRow(id, 0));
    });
  }

  Future<void> _addPlot() async {
    final id = await showPlotForm(context);
    if (id == null || !mounted) return;
    setState(() => _plotIds.add(id));
    _refreshStageHint();
  }

  Future<void> _addRecipe() async {
    final id = await showFormSheet<String>(
      context,
      title: 'Chọn công thức'.tr,
      builder: (_) => _RecipePicker(exclude: {for (final u in _recipes) u.recipeId}),
    );
    if (id == null) return;
    setState(() => _recipes.add(_RecipeUse(id, 1)));
  }

  Future<void> _prefill({required bool templates}) async {
    final id = await pickShiftToCopy(context, templates: templates);
    if (id == null || !mounted) return;
    final i = await ref.read(shiftRepositoryProvider).inputOf(id);
    if (!mounted) return;
    setState(() => _apply(i));
    _refreshStageHint();
  }

  Future<bool?> _askApplyLater(int n) => showAppDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Áp dụng cho các ca phía sau?'.tr),
          content: Text(
              'Còn {0} ca Chưa làm phía sau trong chuỗi. Áp dụng loại việc, giai đoạn, công, ghi chú cho các ca đó? (Số lượng phân thuốc đã chỉnh riêng được giữ nguyên.)'.trf([n])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text('Hủy'.tr)),
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Chỉ ca này'.tr)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Áp dụng'.tr)),
          ],
        ),
      );

  Future<void> _save() async {
    if (_types.isEmpty) {
      setState(() => _error = 'Chọn ít nhất một loại công việc.'.tr);
      return;
    }
    final mats = <MaterialInput>[];
    for (final (id, q) in _merged()) {
      mats.add(MaterialInput(itemId: id, qty: q));
    }
    for (final m in _mats) {
      if (!m.valid) {
        setState(() {
          m.open = true;
          _error = 'Nhập liều lượng cho {0}.'
              .trf([_items[m.itemId]?.name ?? 'mặt hàng']);
        });
        return;
      }
    }
    final labor = <LaborInput>[];
    for (final l in _labor) {
      if (l.isEmpty) continue;
      final price = VnFormat.parseMoney(l.price.text) ?? 0;
      final units = parseQty(l.units.text) ?? 0;
      if (l.worker.text.trim().isEmpty || price <= 0 || units <= 0) {
        setState(() => _error = 'Công làm: nhập tên, số lượng và đơn giá.'.tr);
        return;
      }
      labor.add(LaborInput(
        worker: l.worker.text.trim(),
        task: l.task.text.trim().isEmpty ? null : l.task.text.trim(),
        kind: l.kind,
        units: units,
        unitPrice: price,
        note: l.note,
      ));
    }
    var days = 1;
    if (_chain && !_editing) {
      days = int.tryParse(_days.text.trim()) ?? 0;
      if (days < 2 || days > ShiftRules.maxSeriesDays) {
        setState(() => _error =
            'Số ngày của ca dài ngày từ 2 đến {0}.'.trf([ShiftRules.maxSeriesDays]));
        return;
      }
    }
    final tpl = _asTemplate ? _templateName.text.trim() : '';
    if (_asTemplate && tpl.isEmpty) {
      setState(() => _error = 'Nhập tên ca mẫu.'.tr);
      return;
    }

    final base = widget.initial;
    final input = ShiftInput(
      workTypes: List.of(_types),
      extraWorkCodes: _extra.toList(),
      date: _date,
      days: days,
      title: _title.text.trim().isEmpty ? null : _title.text.trim(),
      plotIds: _plotIds.toList(),
      stage: _stage,
      batchNo: base?.batchNo,
      startTime: base?.startTime,
      endTime: base?.endTime,
      cycleId: base?.cycleId,
      waterMin: _types.contains(WorkType.tuoi)
          ? int.tryParse(_water.text.trim())
          : null,
      recipeId: _recipes.firstOrNull?.recipeId ?? _keepRecipeId,
      remind: base?.remind ?? const {},
      tplName: tpl.isEmpty ? null : tpl,
      weather: _weather?.label ?? _weatherRaw,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      images: _images.changed
          ? [
              for (final im in _images.build(
                  _title.text.trim().isEmpty ? _autoName() : _title.text.trim(),
                  _date))
                im.toJson(),
            ]
          : (_editing ? (base?.images ?? const []) : const []),
      materials: mats,
      labor: labor,
    );

    final repo = ref.read(shiftRepositoryProvider);
    var applyLater = false;
    if (_editing) {
      final later = await repo.laterPending(widget.shiftId!);
      if (later.isNotEmpty) {
        if (!mounted) return;
        final r = await _askApplyLater(later.length);
        if (r == null) return;
        applyLater = r;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final String id;
      if (_editing) {
        await repo.update(widget.shiftId!, input, applyToLater: applyLater);
        id = widget.shiftId!;
      } else {
        id = await repo.create(input);
      }
      HapticFeedback.selectionClick();
      if (mounted) Navigator.of(context).pop(id);
    } on ShiftRuleException catch (e) {
      _fail(e.message);
    } on InsufficientStockException catch (e) {
      _fail(e.toString());
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final plots = ref.watch(plotsStreamProvider).value ?? const [];
    final items = {for (final i in ref.watch(stockItemsProvider)) i.id: i};
    final List<RecipeRow> allRecipes =
        ref.watch(recipesStreamProvider).value ?? const [];
    final recipes = {for (final r in allRecipes) r.id: r};
    final List<WorkerRate> rates =
        ref.watch(workerRatesProvider).value ?? const [];
    final merged = _merged();
    final future = Day.before(Day.of(DateTime.now()), _date);
    final autoName = _autoName();

    return FormBody(
      saving: _saving,
      error: _error,
      onSave: _save,
      saveLabel: _editing ? 'Lưu'.tr : 'Thêm ca'.tr,
      children: [
        // ---- Tên ca (ngay dưới tiêu đề bảng)
        TextField(
          controller: _title,
          onChanged: (_) => setState(() {}),
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
          decoration: InputDecoration(
            labelText: 'Tên ca làm'.tr,
            hintText: autoName,
            helperText: 'Để trống để tự đặt: {0}'.trf([autoName]),
            helperMaxLines: 2,
            suffixIcon: _weather != null && _weather!.isRain
                ? Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Chip(
                      label: Text(_weather!.label),
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.water_drop_outlined, size: 16),
                    ),
                  )
                : null,
          ),
        ),
        formGap,
        if (!_editing)
          ChipGroup(children: [
              ActionChip(
                avatar: const Icon(Icons.history_rounded, size: 18),
                label: Text('Từ ca gần đây'.tr),
                onPressed: () => _prefill(templates: false),
              ),
              ActionChip(
                avatar: const Icon(Icons.bookmark_outline_rounded, size: 18),
                label: Text('Từ ca mẫu'.tr),
                onPressed: () => _prefill(templates: true),
              ),
            ],
          ),

        // ---- Lô / khu vực
        _label('Lô / khu vực'.tr),
        ChipGroup(children: [
              for (final p in plots)
                FilterChip(
                  label: Text(p.name),
                  selected: _plotIds.contains(p.id),
                  onSelected: (v) {
                    setState(() => v ? _plotIds.add(p.id) : _plotIds.remove(p.id));
                    _refreshStageHint();
                  },
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 18),
                label: Text('Thêm lô'.tr),
                onPressed: _addPlot,
              ),
            ],
          ),

        // ---- Ngày
        formGap,
        DateField(
          label: 'Ngày làm'.tr,
          value: _date,
          onChanged: (d) {
            setState(() => _date = Day.of(d));
            _refreshStageHint();
          },
        ),
        if (future)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Ca ở tương lai luôn là Chưa làm — chưa trừ kho.'.tr,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),

        if (!_editing) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Ca dài ngày'.tr),
            subtitle: Text('Tạo sẵn mỗi ngày một ca liên tiếp.'.tr),
            value: _chain,
            onChanged: (v) => setState(() => _chain = v),
          ),
          if (_chain)
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Số ngày'.tr,
                helperText: 'Từ 2 đến {0} ngày. Ca thứ 2 trở đi chỉnh "Dùng phân thuốc còn lại / Pha thêm" ở trang chi tiết ca.'.trf([ShiftRules.maxSeriesDays]),
                helperMaxLines: 3,
              ),
            ),
        ],
        // ---- Giai đoạn
        formGap,
        DropdownButtonFormField<GrowthStage?>(
          key: ValueKey('stage-${_stage?.code}-${_stageHint?.code}'),
          initialValue: _stage,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Giai đoạn'.tr),
          items: [
            DropdownMenuItem<GrowthStage?>(
                value: null, child: Text('Không chọn'.tr)),
            for (final s in GrowthStage.values)
              DropdownMenuItem<GrowthStage?>(
                value: s,
                child: Text(
                  s == _stageHint ? '{0} · gợi ý'.trf([s.label]) : s.label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() {
            _stage = v;
            _stageTouched = true;
          }),
        ),

        // ---- Loại công việc
        _label('Loại công việc'.tr),
        _WorkTypeGrid(
          types: _types,
          extra: _extra,
          config: ref.watch(workTypeConfigProvider).value ??
              const WorkTypeConfig(),
          onChanged: () => setState(() {}),
        ),
        if (_types.contains(WorkType.tuoi)) ...[
          formGap,
          TextField(
            controller: _water,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
                labelText: 'Thời gian tưới'.tr, suffixText: 'phút'.tr),
          ),
        ],
        // ---- Phân thuốc / vật tư
        _label('Phân thuốc / vật tư'.tr),
        for (var i = 0; i < _recipes.length; i++)
          _RecipeUseTile(
            name: recipes[_recipes[i].recipeId]?.name ?? 'Công thức đã xóa'.tr,
            times: _recipes[i].times,
            onTimes: (v) => setState(() => _recipes[i].times = v),
            onRemove: () => setState(() => _recipes.removeAt(i)),
          ),
        // Bấm giữ một dòng để kéo: thứ tự dòng là thứ tự pha.
        if (_mats.isNotEmpty)
          ReorderableListView(
            shrinkWrap: true,
            primary: false,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderStart: (_) => HapticFeedback.mediumImpact(),
            onReorderItem: (o, n) =>
                setState(() => _mats.insert(n, _mats.removeAt(o))),
            proxyDecorator: (child, index, animation) => Material(
              color: scheme.surfaceContainerHighest,
              elevation: 6,
              borderRadius: BorderRadius.circular(12),
              child: child,
            ),
            children: [
              for (var i = 0; i < _mats.length; i++)
                ReorderableDelayedDragStartListener(
                  key: ObjectKey(_mats[i]),
                  index: i,
                  enabled: _mats.length > 1 && !_mats[i].open,
                  child: _MatTile(
                    row: _mats[i],
                    item: items[_mats[i].itemId],
                    onChanged: () => setState(() {}),
                    onRemove: () {
                      final row = _mats[i];
                      setState(() => _mats.removeAt(i));
                      // Hủy ô nhập sau khi dòng đã gỡ khỏi cây.
                      WidgetsBinding.instance
                          .addPostFrameCallback((_) => row.qty.dispose());
                    },
                  ),
                ),
            ],
          ),
        if (_mats.length > 1)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('Giữ một dòng và kéo để xếp thứ tự pha'.tr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addRecipe,
                icon: const Icon(Icons.science_outlined, size: 18),
                label: Text(
                  _recipes.isEmpty ? 'Dùng công thức'.tr : 'Phối thêm công thức'.tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addMaterial,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text('Phân thuốc / vật tư'.tr,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),        if (_recipes.isNotEmpty && merged.isNotEmpty) ...[
          formGap,
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tổng sẽ dùng'.tr,
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                for (final (id, q) in merged)
                  Text(
                    '${items[id]?.name ?? '?'}: ${VnFormat.number(q)} '
                    '${items[id]?.unit ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
        ],

        // ---- Công làm
        _label('Công làm'.tr),
        for (var i = 0; i < _labor.length; i++)
          _LaborTile(
            key: ObjectKey(_labor[i]),
            row: _labor[i],
            rates: rates,
            onChanged: () => setState(() {}),
            onRemove: () {
              final row = _labor[i];
              setState(() => _labor.removeAt(i));
              WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
            },
          ),
        OutlinedButton.icon(
          onPressed: () => setState(() => _labor.add(_LaborRow())),
          icon: const Icon(Icons.person_add_alt_1_outlined),
          label: Text('Thêm công'.tr),
        ),

        // ---- Ghi chú
        formGap,
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(labelText: 'Ghi chú'.tr),
        ),

        // ---- Hình ảnh
        _label('Hình ảnh'.tr),
        FormImages(
          state: _images,
          tagAt: (_) => ImageTag.other,
          onChanged: () => setState(() {}),
        ),

        // ---- Thông tin thêm
        _label('Thông tin thêm'.tr),
        DropdownButtonFormField<ShiftWeather?>(
          key: ValueKey('weather-${_weather?.code}'),
          initialValue: _weather,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Thời tiết'.tr,
            helperText:
                'Tự động: theo Open-Meteo (mưa >= 1 mm thì ghi Mưa). Không mưa thì chọn Nắng / Trời trong.'.tr,
            helperMaxLines: 2,
          ),
          items: [
            DropdownMenuItem<ShiftWeather?>(
                value: null, child: Text('Tự động (Open-Meteo)'.tr)),
            for (final w in ShiftWeather.values)
              DropdownMenuItem<ShiftWeather?>(
                value: w,
                child: Text(w.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            _weather = v;
            _weatherRaw = null;
          }),
        ),
        if (_weather != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_weather!.hint,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant)),
          ),
        formGap,
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Lưu làm ca mẫu'.tr),
          value: _asTemplate,
          onChanged: (v) => setState(() {
            _asTemplate = v;
            if (v && _templateName.text.isEmpty) {
              _templateName.text = _title.text.trim().isEmpty
                  ? autoName
                  : _title.text.trim();
            }
          }),
        ),
        if (_asTemplate)
          TextField(
            controller: _templateName,
            decoration: InputDecoration(labelText: 'Tên ca mẫu'.tr),
          ),
      ],
    );
  }
}

class _RecipeUseTile extends StatelessWidget {
  const _RecipeUseTile({
    required this.name,
    required this.times,
    required this.onTimes,
    required this.onRemove,
  });

  final String name;
  final int times;
  final ValueChanged<int> onTimes;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: scheme.secondaryContainer.withValues(alpha: 0.5),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        child: Row(
          children: [
            Icon(Icons.science_outlined, color: scheme.secondary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            IconButton(
              tooltip: 'Bớt 1 lần pha'.tr,
              onPressed: times > 1 ? () => onTimes(times - 1) : null,
              icon: const Icon(Icons.remove_circle_outline_rounded),
            ),
            Text('{0} lần'.trf([times])),
            IconButton(
              tooltip: 'Thêm 1 lần pha'.tr,
              onPressed: times < 99 ? () => onTimes(times + 1) : null,
              icon: const Icon(Icons.add_circle_outline_rounded),
            ),
            IconButton(
              tooltip: 'Bỏ công thức'.tr,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

/// Một dòng phân thuốc / vật tư. Đang nhập: ô số lượng, đơn vị đứng ngoài ô để
/// không che số. Nhập xong (Xong trên bàn phím hoặc chạm ra ngoài): thu còn một
/// dòng, chạm vào dòng để sửa.
class _MatTile extends StatefulWidget {
  const _MatTile({
    required this.row,
    required this.item,
    required this.onChanged,
    required this.onRemove,
  });

  final _MatRow row;
  final StockItem? item;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  State<_MatTile> createState() => _MatTileState();
}

class _MatTileState extends State<_MatTile> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _close();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _close() {
    final row = widget.row;
    if (!mounted || !row.open || !row.valid) return;
    row.open = false;
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final row = widget.row;
    final item = widget.item;
    final name = item?.name ?? 'Mặt hàng đã xóa'.tr;
    final unit = item?.unit ?? '';
    if (!row.open) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          row.open = true;
          widget.onChanged();
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.6))),
          ),
          child: LayoutBuilder(
            builder: (context, c) => Row(children: [
            Expanded(
              child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.5),
              child: Text('${row.qty.text} $unit',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
          ),
        ),
      );
    }
    // Chạm nút trong khung này không tính là chạm ra ngoài ô nhập.
    return TextFieldTapRegion(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.fromLTRB(12, 2, 4, 12),
        decoration: BoxDecoration(
          border: Border.all(color: scheme.primary.withValues(alpha: 0.6)),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              IconButton(
                tooltip: 'Bỏ dòng này'.tr,
                onPressed: widget.onRemove,
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
            Row(children: [
              SizedBox(
                width: 140,
                child: TextField(
                  controller: row.qty,
                  focusNode: _focus,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => widget.onChanged(),
                  onSubmitted: (_) => _close(),
                  onTapOutside: (_) => _focus.unfocus(),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                      isDense: true, labelText: 'Số lượng'.tr),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(unit,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (item != null)
                      Text(
                          'Tồn {0} {1}'
                              .trf([VnFormat.number(item.quantity), unit]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
            ]),
          ],
        ),
      ),
    );
  }
}

class _LaborTile extends StatelessWidget {
  const _LaborTile({
    super.key,
    required this.row,
    required this.rates,
    required this.onChanged,
    required this.onRemove,
  });

  final _LaborRow row;
  final List<WorkerRate> rates;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = row.worker.text.trim().toLowerCase();
    final suggestions = [
      for (final r in rates)
        if (r.worker.toLowerCase() != q &&
            (q.isEmpty || r.worker.toLowerCase().contains(q)))
          r,
    ].take(6).toList();
    final (unitsLabel, priceLabel) = switch (row.kind) {
      PayType.ngay => ('Số công'.tr, 'Đơn giá / công'.tr),
      PayType.gio => ('Số giờ'.tr, 'Đơn giá / giờ'.tr),
      PayType.khoan => ('Số lượng'.tr, 'Đơn giá'.tr),
    };
    final amount = ((parseQty(row.units.text) ?? 0) *
            (VnFormat.parseMoney(row.price.text) ?? 0))
        .round();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: row.worker,
                    onChanged: (_) => onChanged(),
                    decoration: InputDecoration(
                        isDense: true, labelText: 'Người làm'.tr),
                  ),
                ),
                IconButton(
                  tooltip: 'Bỏ dòng công'.tr,
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            if (suggestions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SuggestChips(
                  values: [for (final r in suggestions) r.worker],
                  onPick: (name) {
                    final r = rates.firstWhere((e) => e.worker == name);
                    row.worker.text = r.worker;
                    row.kind = r.kind;
                    row.price.text = VnFormat.number(r.unitPrice);
                    if ((row.task.text).isEmpty && r.task != null) {
                      row.task.text = r.task!;
                    }
                    onChanged();
                  },
                ),
              ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChipGroup(children: [
                  for (final k in PayType.values)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: row.kind == k,
                      onSelected: (_) {
                        row.kind = k;
                        onChanged();
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: row.units,
                      onChanged: (_) => onChanged(),
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: InputDecoration(
                          isDense: true, labelText: unitsLabel),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: row.price,
                      onChanged: (_) => onChanged(),
                      keyboardType: TextInputType.number,
                      inputFormatters: const [MoneyInputFormatter()],
                      decoration: InputDecoration(
                          isDense: true,
                          labelText: priceLabel,
                          suffixText: 'đ'.tr),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, right: 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Thành tiền {0}'.trf([VnFormat.money(amount)]),
                  style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chọn một công thức (chưa dùng trong ca).
class _RecipePicker extends ConsumerWidget {
  const _RecipePicker({required this.exclude});

  final Set<String> exclude;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<RecipeRow> all = ref.watch(recipesStreamProvider).value ?? const [];
    final list = [
      for (final r in all)
        if (!exclude.contains(r.id)) r,
    ];
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: EmptyHint('Chưa có công thức nào để chọn.'.tr,
            icon: Icons.science_outlined),
      );
    }
    final items = {for (final i in ref.watch(stockItemsProvider)) i.id: i};
    return ListView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      itemCount: list.length,
      itemBuilder: (context, i) {
        final r = list[i];
        final names = [
          for (final l in RecipeLine.listFrom(r.lines))
            items[l.itemId]?.name ?? '?',
        ];
        return ListTile(
          title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${r.kind.label} · ${names.join(' → ')}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => Navigator.of(context).pop(r.id),
        );
      },
    );
  }
}

/// Chọn ca gần đây hoặc ca mẫu để điền sẵn form. Trả về id ca.
class _ShiftPicker extends ConsumerWidget {
  const _ShiftPicker({required this.templates});

  final bool templates;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (templates) {
      final rows = ref.watch(shiftTemplatesProvider).value ?? const [];
      if (rows.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: EmptyHint(
              'Chưa có ca mẫu.\nMở một ca → "Lưu mẫu" để tạo.'.tr,
              icon: Icons.bookmark_outline_rounded),
        );
      }
      return ListView.builder(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        itemCount: rows.length,
        itemBuilder: (context, i) => ListTile(
          leading: const Icon(Icons.bookmark_outline_rounded),
          title: Text(rows[i].tplName!,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(rows[i].title,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => Navigator.of(context).pop(rows[i].id),
        ),
      );
    }
    // Ca gần đây: mỗi tên ca một dòng, mới nhất trước.
    final seen = <String>{};
    final shifts = [
      for (final s in ref.watch(shiftsProvider))
        if (seen.add(s.name)) s,
    ].take(30).toList();
    if (shifts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: EmptyHint('Chưa có ca nào.'.tr),
      );
    }
    return ListView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      itemCount: shifts.length,
      itemBuilder: (context, i) => ListTile(
        title: Text(shifts[i].name,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
            '${VnFormat.relativeDay(shifts[i].date)} · ${shifts[i].workType}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        trailing: StatusChip(
            label: shifts[i].status.label,
            color: shifts[i].status.color(context)),
        onTap: () => Navigator.of(context).pop(shifts[i].id),
      ),
    );
  }
}

/// Loại công việc: lưới 3 cột, chữ nhỏ; gồm loại có sẵn (chưa ẩn) và loại tự
/// thêm. Chỉ hiện [RecentWork.limit] loại dùng gần đây nhất và các loại đang
/// chọn; "Xem thêm" mở hết.
class _WorkTypeGrid extends ConsumerStatefulWidget {
  const _WorkTypeGrid({
    required this.types,
    required this.extra,
    required this.config,
    required this.onChanged,
  });

  final List<WorkType> types;
  final Set<String> extra;
  final WorkTypeConfig config;
  final VoidCallback onChanged;

  @override
  ConsumerState<_WorkTypeGrid> createState() => _WorkTypeGridState();
}

class _WorkTypeGridState extends ConsumerState<_WorkTypeGrid> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final _WorkTypeGrid(:types, :extra, :config, :onChanged) = widget;
    final every = <(String, String, bool)>[
      for (final t in WorkType.values)
        if (!config.hidden.contains(t.code) || types.contains(t))
          (t.code, t.display, types.contains(t)),
      for (final e in config.custom.entries)
        if (!config.hidden.contains(e.key) || extra.contains(e.key))
          (e.key, e.value, extra.contains(e.key)),
      // Mã lạ đang có trong ca (đã xóa khỏi danh sách) vẫn hiện để bỏ chọn.
      for (final c in extra)
        if (!config.custom.containsKey(c)) (c, WorkType.labelOf(c), true),
    ];
    final recent = RecentWork.codes(
      [for (final s in ref.watch(shiftsProvider)) (s.date, s.workCodes)],
      [for (final e in every) e.$1],
    );
    final byCode = {for (final e in every) e.$1: e};
    final entries = _all
        ? every
        : [
            for (final c in recent) byCode[c]!,
            for (final e in every)
              if (e.$3 && !recent.contains(e.$1)) e,
          ];
    final hidden = every.length - entries.length;
    final gap = ChoiceStyle.of(context).gap;
    final grid = ChoiceTray(child: LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (code, label, selected) in entries)
              SizedBox(
                width: w,
                child: FilterChip(
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  labelPadding: EdgeInsets.zero,
                  label: SizedBox(
                    width: double.infinity,
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12.5)),
                  ),
                  selected: selected,
                  onSelected: (v) {
                    final built = WorkType.tryCode(code);
                    if (built != null) {
                      v ? types.add(built) : types.remove(built);
                    } else {
                      v ? extra.add(code) : extra.remove(code);
                    }
                    onChanged();
                  },
                ),
              ),
          ],
        );
      },
    ));
    if (!_all && hidden == 0) return grid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        grid,
        TextButton.icon(
          onPressed: () => setState(() => _all = !_all),
          icon: Icon(_all ? Icons.expand_less_rounded : Icons.expand_more_rounded),
          label: Text(_all ? 'Thu gọn'.tr : 'Xem thêm {0} loại'.trf([hidden])),
        ),
      ],
    );
  }
}
