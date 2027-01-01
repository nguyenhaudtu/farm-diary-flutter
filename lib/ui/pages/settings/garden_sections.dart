import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/format/vn_format.dart';
import '../../../data/local/app_database.dart';
import '../../../data/repositories/garden_repository.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/stock_item.dart';
import '../../../state/item_groups.dart';
import '../../../domain/services/today_rules.dart';
import '../../../domain/services/plot_rows.dart';
import '../../../domain/services/tree_rules.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../../state/today_data.dart';
import '../../forms/export_dialog.dart';
import '../../forms/form_kit.dart';
import 'garden_forms.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';

Widget _sub(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );

Widget _empty(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(text,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );

/// Hàng danh sách có Sửa / Xóa (hỏi lại trước khi xóa).
class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    this.subtitle,
    this.onEdit,
    this.onDelete,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: subtitle == null || subtitle!.isEmpty
            ? null
            : Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: onEdit,
        trailing: onDelete == null
            ? null
            : IconButton(
                tooltip: 'Xóa'.tr,
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: onDelete,
              ),
      );
}

Future<void> _deleteConfirmed(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() action,
  String message,
) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await confirmDelete(context, 'Xóa mục này?'.tr)) return;
  await action();
  showToast(messenger, message);
}

// ================================================================== Lô

class PlotsSection extends ConsumerWidget {
  const PlotsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plots = ref.watch(plotsStreamProvider).value ?? const <PlotRow>[];
    final repo = ref.read(gardenRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(context, 'Chia vườn thành các lô để ghi ca làm theo từng khu.'.tr),
        if (plots.isEmpty) _empty(context, 'Chưa có lô nào.'.tr),
        for (final p in plots)
          _Row(
            title: p.name,
            subtitle: [
              if (p.areaHa != null) '${qtyText(p.areaHa)} ha',
              if (p.treeCount != null) '{0} cây'.trf([p.treeCount]),
              if (PlotRows.decode(p.treeRows) case final r when r.isNotEmpty)
                '{0} hàng'.trf([r.length]),
              if ((p.note ?? '').isNotEmpty) p.note!,
            ].join(' · '),
            onEdit: () => showPlotForm(context, plot: p),
            onDelete: () => _deleteConfirmed(context, ref,
                () => repo.deletePlot(p.id), 'Đã xóa lô "{0}"'.trf([p.name])),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => showPlotForm(context),
            icon: const Icon(Icons.add_rounded),
            label: Text('Thêm lô'.tr),
          ),
        ),
      ],
    );
  }
}

// ================================================================ Vị trí

class LocationSection extends ConsumerStatefulWidget {
  const LocationSection({super.key});

  @override
  ConsumerState<LocationSection> createState() => _LocationSectionState();
}

class _LocationSectionState extends ConsumerState<LocationSection> {
  final _lat = TextEditingController();
  final _lng = TextEditingController();
  final _place = TextEditingController();
  bool _loaded = false;
  String? _error;

  @override
  void dispose() {
    _lat.dispose();
    _lng.dispose();
    _place.dispose();
    super.dispose();
  }

  void _fill(GardenLocation l) {
    if (_loaded) return;
    _loaded = true;
    if (l.declared) {
      _lat.text = qtyText(l.lat);
      _lng.text = qtyText(l.lng);
      _place.text = (l.place == 'Tây Nguyên' || l.place == 'Tây Nguyên'.tr) ? '' : l.place;
    }
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final lat = parseQty(_lat.text);
    final lng = parseQty(_lng.text);
    try {
      await ref
          .read(gardenRepositoryProvider)
          .setLocation(lat: lat, lng: lng, place: _place.text);
      setState(() => _error = null);
      showToast(messenger, lat == null ? 'Đã xóa vị trí vườn'.tr : 'Đã lưu vị trí vườn'.tr);
    } on GardenException catch (e) {
      setState(() => _error = e.message);
    }
  }

  /// Có tọa độ → ghim đúng chỗ; chưa có → mở bản đồ (tìm theo tên nơi nếu có)
  /// để giữ tay lên vườn lấy tọa độ.
  Future<void> _openMaps() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(
        mapsUrl(parseQty(_lat.text), parseQty(_lng.text), _place.text),
        mode: LaunchMode.externalApplication);
    if (!ok) showToast(messenger, 'Không mở được Google Maps.'.tr);
  }

  @override
  Widget build(BuildContext context) {
    final loc = ref.watch(gardenLocationProvider).value;
    if (loc != null) _fill(loc);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(
            context,
            'Tọa độ dùng để lấy dự báo thời tiết, giờ nắng và mưa chính xác. Chỉ gửi tọa độ này tới Open-Meteo khi bạn đã nhập.'.tr),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _lat,
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                decoration: InputDecoration(
                    labelText: 'Vĩ độ'.tr, hintText: '12,667'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _lng,
                keyboardType: const TextInputType.numberWithOptions(
                    decimal: true, signed: true),
                decoration: InputDecoration(
                    labelText: 'Kinh độ'.tr, hintText: '108,05'),
              ),
            ),
          ],
        ),
        formGap,
        TextField(
          controller: _place,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
              labelText: 'Tên nơi (không bắt buộc)'.tr, hintText: 'Buôn Ma Thuột'.tr),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: _save, child: Text('Lưu vị trí'.tr)),
            // Xem tọa độ đang nhập trên bản đồ (hoặc tìm chỗ vườn để lấy tọa độ).
            OutlinedButton.icon(
              onPressed: _openMaps,
              icon: const Icon(Icons.map_outlined),
              label: Text('Mở Google Maps'.tr),
            ),
          ],
        ),
      ],
    );
  }
}

// ================================================================ Số cây

class TreesSection extends ConsumerStatefulWidget {
  const TreesSection({super.key});

  @override
  ConsumerState<TreesSection> createState() => _TreesSectionState();
}

class _TreesSectionState extends ConsumerState<TreesSection> {
  Future<void> _ageDialog(int current) async {
    final c = TextEditingController(text: '$current');
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(gardenRepositoryProvider);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tuổi cây kinh doanh'.tr),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
              labelText: 'Từ năm thứ'.tr, suffixText: 'sau khi trồng'.tr),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Hủy'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Lưu'.tr)),
        ],
      ),
    );
    final text = c.text;
    c.dispose();
    if (ok != true) return;
    try {
      await repo.setMatureAge(int.tryParse(text.trim()) ?? 0);
    } on GardenException catch (e) {
      showToast(messenger, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plots = ref.watch(plotsStreamProvider).value ?? const <PlotRow>[];
    final groups =
        ref.watch(treeGroupsStreamProvider).value ?? const <PlotTreeGroupRow>[];
    final age = ref.watch(matureAgeProvider).value ?? TreeRules.defaultMatureAge;
    final counts = ref.watch(treeCountsProvider);
    final repo = ref.read(gardenRepositoryProvider);
    final now = DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(
            context,
            'Cây kinh doanh (đủ tuổi cho trái) là mẫu số của chi phí bình quân / cây. Lô chưa khai báo theo năm trồng được coi là toàn bộ cây kinh doanh.'.tr),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${counts.mature}',
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      Text('Cây kinh doanh'.tr),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${counts.young}',
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      Text('Cây tơ'.tr),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Cây kinh doanh từ năm thứ {0}'.trf([age])),
          subtitle: Text('Bấm để đổi'.tr),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () => _ageDialog(age),
        ),
        if (plots.isEmpty) _empty(context, 'Thêm lô ở mục "Lô / khu vực" trước.'.tr),
        for (final p in plots) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(p.name,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
                // Lô có sơ đồ hàng: năm trồng sửa trong từng hàng của lô.
                if (PlotRows.decode(p.treeRows).isNotEmpty)
                  TextButton.icon(
                    onPressed: () => showPlotForm(context, plot: p),
                    icon: const Icon(Icons.view_week_outlined),
                    label: Text('Sửa sơ đồ hàng'.tr),
                  )
                else
                  TextButton.icon(
                    onPressed: () => showTreeGroupForm(context, plot: p),
                    icon: const Icon(Icons.add_rounded),
                    label: Text('Thêm nhóm'.tr),
                  ),
              ],
            ),
          ),
          if (PlotRows.decode(p.treeRows) case final rows when rows.isNotEmpty)
            for (final (y, n, trees) in PlotRows.byYear(rows))
              _Row(
                title: y == null
                    ? 'Chưa rõ năm trồng · {0} hàng · {1} cây'.trf([n, trees])
                    : 'Trồng {0} · {1} hàng · {2} cây'.trf([y, n, trees]),
                subtitle: y == null
                    ? 'Tính là cây kinh doanh'.tr
                    : TreeRules.age(y, now) >= age
                        ? 'Cây kinh doanh ({0} tuổi)'.trf([TreeRules.age(y, now)])
                        : 'Cây tơ ({0} tuổi)'.trf([TreeRules.age(y, now)]),
                onEdit: () => showPlotForm(context, plot: p),
              )
          else if (!groups.any((g) => g.plotId == p.id))
            _empty(
                context,
                p.treeCount == null
                    ? 'Chưa khai báo số cây.'.tr
                    : '{0} cây (tính là cây kinh doanh).'.trf([p.treeCount]))
          else
            for (final g in groups.where((g) => g.plotId == p.id))
            _Row(
              title: 'Trồng {0} · {1} cây{2}'.trf([g.plantedYear, g.treeCount, (g.variety ?? '').isEmpty ? '' : ' · ${g.variety}']),
              subtitle: TreeRules.age(g.plantedYear, now) >= age
                  ? 'Cây kinh doanh ({0} tuổi)'.trf([TreeRules.age(g.plantedYear, now)])
                  : 'Cây tơ ({0} tuổi)'.trf([TreeRules.age(g.plantedYear, now)]),
              onEdit: () => showTreeGroupForm(context, plot: p, group: g),
              onDelete: () => _deleteConfirmed(context, ref,
                  () => repo.deleteTreeGroup(g.id), 'Đã xóa nhóm cây'.tr),
            ),
        ],
      ],
    );
  }
}

// ======================================================= Chu kỳ ra hoa

class CyclesSection extends ConsumerWidget {
  const CyclesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cycles = ref.watch(cyclesStreamProvider).value ?? const <CycleRow>[];
    final plots = {
      for (final p in ref.watch(plotsStreamProvider).value ?? const <PlotRow>[])
        p.id: p.name,
    };
    final repo = ref.read(gardenRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(
            context,
            'Tuổi trái tính từ ngày xổ nhụy; thu hoạch dự kiến sau {0}–{1} ngày.'.trf([CycleRules.harvestFromDays, CycleRules.harvestToDays])),
        if (cycles.isEmpty) _empty(context, 'Chưa có chu kỳ ra hoa nào.'.tr),
        for (final c in cycles)
          _Row(
            title: plots[c.plotId] ?? 'Chu kỳ'.tr,
            subtitle: [
              if (c.bloomStartDate != null)
                'Làm bông {0}'.trf([VnFormat.date(c.bloomStartDate!)]),
              if (c.pollinationDate != null) ...[
                'Xổ nhụy {0}'.trf([VnFormat.date(c.pollinationDate!)]),
                'Thu hoạch {0}–{1}'.trf([VnFormat.dayMonth(c.pollinationDate!.add(const Duration(days: CycleRules.harvestFromDays))), VnFormat.dayMonth(c.pollinationDate!.add(const Duration(days: CycleRules.harvestToDays)))]),
              ],
            ].join(' · '),
            onEdit: () => showCycleForm(context, cycle: c),
            onDelete: () => _deleteConfirmed(context, ref,
                () => repo.deleteCycle(c.id), 'Đã xóa chu kỳ ra hoa'.tr),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: plots.isEmpty ? null : () => showCycleForm(context),
            icon: const Icon(Icons.add_rounded),
            label: Text(plots.isEmpty ? 'Cần thêm lô trước'.tr : 'Thêm chu kỳ'.tr),
          ),
        ),
      ],
    );
  }
}

// ================================================================ Nhắc tưới

class WaterSection extends ConsumerWidget {
  const WaterSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final set = ref.watch(waterSettingsProvider).value;
    if (set == null) return const SizedBox(height: 120);
    final repo = ref.read(gardenRepositoryProvider);
    final auto = ref.watch(currentStageProvider).value;
    final now = set.stage ?? auto;
    final theme = Theme.of(context);
    Widget head(String t) => SizedBox(
        width: _WaterRowState.fieldWidth,
        child: Text(t,
            textAlign: TextAlign.center, style: theme.textTheme.labelMedium));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Hiện dòng nhắc tưới'.tr),
          subtitle: Text('Ở đầu Ca dự kiến và trang Ca làm, từ trước hạn 1 ngày.'.tr),
          value: set.remind,
          onChanged: repo.setWaterRemind,
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<GrowthStage?>(
          key: ValueKey(set.stage),
          initialValue: set.stage,
          isExpanded: true,
          decoration: InputDecoration(labelText: 'Giai đoạn hiện tại'.tr),
          items: [
            DropdownMenuItem<GrowthStage?>(
              child: Text(
                  auto == null
                      ? 'Tự động'.tr
                      : 'Tự động ({0})'.trf([auto.label]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            for (final s in GrowthStage.values)
              DropdownMenuItem<GrowthStage?>(value: s, child: Text(s.label)),
          ],
          onChanged: (s) => repo.setWaterStage(s?.code),
        ),
        const SizedBox(height: 16),
        _sub(context,
            'Số ngày giữa hai lần tưới và số phút mỗi lần, theo từng giai đoạn. Để trống = dùng số gợi ý.'.tr),
        Row(children: [
          const Spacer(),
          head('Số ngày'.tr),
          const SizedBox(width: 8),
          head('Số phút'.tr),
        ]),
        for (final s in GrowthStage.values)
          _WaterRow(stage: s, current: s == now),
      ],
    );
  }
}

class _WaterRow extends ConsumerStatefulWidget {
  const _WaterRow({required this.stage, required this.current});
  final GrowthStage stage;

  /// Giai đoạn đang áp dụng: tên in đậm.
  final bool current;

  @override
  ConsumerState<_WaterRow> createState() => _WaterRowState();
}

class _WaterRowState extends ConsumerState<_WaterRow> {
  static const fieldWidth = 72.0;

  final _days = TextEditingController();
  final _minutes = TextEditingController();
  int? _savedDays, _savedMinutes;

  @override
  void initState() {
    super.initState();
    final set = ref.read(waterSettingsProvider).value;
    _savedDays = set?.days[widget.stage];
    _savedMinutes = set?.minutes[widget.stage];
    _days.text = _savedDays?.toString() ?? '';
    _minutes.text = _savedMinutes?.toString() ?? '';
  }

  @override
  void dispose() {
    _days.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(gardenRepositoryProvider);
    final code = widget.stage.code;
    final d = int.tryParse(_days.text.trim());
    final m = int.tryParse(_minutes.text.trim());
    if (d == _savedDays && m == _savedMinutes) return;
    try {
      if (d != _savedDays) {
        await repo.setWaterDays(code, d);
        _savedDays = d;
      }
      if (m != _savedMinutes) {
        await repo.setWaterMinutes(code, m);
        _savedMinutes = m;
      }
      showToast(
          messenger, 'Đã lưu nhắc tưới "{0}"'.trf([widget.stage.label]));
    } on GardenException catch (e) {
      showToast(messenger, e.message);
    }
  }

  Widget _field(TextEditingController c, int hint, String label) => SizedBox(
        width: fieldWidth,
        child: Semantics(
          label: '$label ${widget.stage.label}',
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            decoration: InputDecoration(isDense: true, hintText: '$hint'),
            onEditingComplete: () {
              FocusScope.of(context).unfocus();
              _save();
            },
            onTapOutside: (_) => _save(),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Máy khác vừa đổi (đồng bộ về): cập nhật ô nếu ở đây chưa sửa dở.
    ref.listen(waterSettingsProvider, (_, next) {
      final set = next.value;
      if (set == null) return;
      final d = set.days[widget.stage], m = set.minutes[widget.stage];
      if (d != _savedDays && _days.text == (_savedDays?.toString() ?? '')) {
        _savedDays = d;
        _days.text = d?.toString() ?? '';
      }
      if (m != _savedMinutes &&
          _minutes.text == (_savedMinutes?.toString() ?? '')) {
        _savedMinutes = m;
        _minutes.text = m?.toString() ?? '';
      }
    });
    final minutes = Watering.defaultMinutes(ref.watch(shiftsProvider));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.stage.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: widget.current
                  ? TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.primary)
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          _field(_days, Watering.defaultInterval(widget.stage), 'Số ngày'.tr),
          const SizedBox(width: 8),
          _field(_minutes, minutes, 'Số phút'.tr),
        ],
      ),
    );
  }
}

// ================================================================ Vụ mùa

class SeasonsSection extends ConsumerWidget {
  const SeasonsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seasons = ref.watch(seasonsStreamProvider).value ?? const <SeasonRow>[];
    final repo = ref.read(gardenRepositoryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(context, 'Vụ dùng để xem Nhật ký theo vụ và Tổng kết mùa.'.tr),
        if (seasons.isEmpty) _empty(context, 'Chưa có vụ nào.'.tr),
        for (final s in seasons)
          _Row(
            title: s.name,
            subtitle: [
              if (s.startDate != null) VnFormat.date(s.startDate!),
              if (s.endDate != null) '→ ${VnFormat.date(s.endDate!)}' else 'đang chạy'.tr,
            ].join(' '),
            onEdit: () => showSeasonForm(context, season: s),
            onDelete: () => _deleteConfirmed(context, ref,
                () => repo.deleteSeason(s.id), 'Đã xóa vụ "{0}"'.trf([s.name])),
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => showSeasonForm(context),
            icon: const Icon(Icons.add_rounded),
            label: Text('Tạo vụ mới'.tr),
          ),
        ),
      ],
    );
  }
}

// ============================================ Nhóm phân thuốc / vật tư

class ItemGroupsSection extends ConsumerStatefulWidget {
  const ItemGroupsSection({super.key, required this.kind});

  final StockKind kind;

  @override
  ConsumerState<ItemGroupsSection> createState() => _ItemGroupsSectionState();
}

class _ItemGroupsSectionState extends ConsumerState<ItemGroupsSection> {
  final _add = TextEditingController();

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } on GardenException catch (e) {
      showToast(messenger, e.message);
    }
  }

  Future<void> _addGroup() async {
    final name = _add.text;
    if (name.trim().isEmpty) return;
    await _run(() async {
      await ref.read(gardenRepositoryProvider).addItemGroup(widget.kind, name);
      _add.clear();
    });
  }

  Future<void> _rename(ItemGroupInfo g) async {
    final ctl = TextEditingController(text: g.name);
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sửa tên nhóm'.tr),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: 'Tên nhóm'.tr),
            ),
            if (g.count > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('{0} mặt hàng sẽ đổi theo.'.trf([g.count])),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Hủy'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Lưu'.tr)),
        ],
      ),
    );
    final name = ctl.text.trim();
    ctl.dispose();
    if (ok != true || name == g.name || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _run(() async {
      await ref
          .read(gardenRepositoryProvider)
          .renameItemGroup(widget.kind, g.name, name);
      showToast(messenger, 'Đã đổi tên nhóm'.tr);
    });
  }

  Future<void> _delete(ItemGroupInfo g) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xóa nhóm "{0}"?'.trf([g.name])),
        content: Text(g.count == 0
            ? 'Nhóm chưa có mặt hàng nào.'.tr
            : '{0} mặt hàng trong nhóm sẽ chuyển về nhóm "Khác" (không bị xóa). Không hoàn tác được.'.trf([g.count])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Hủy'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Xóa'.tr)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await _run(() async {
      await ref
          .read(gardenRepositoryProvider)
          .deleteItemGroup(widget.kind, g.name);
      showToast(messenger, 'Đã xóa nhóm "{0}"'.trf([g.name]));
    });
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(itemGroupsProvider(widget.kind));
    final label = widget.kind.label.toLowerCase();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(
            context,
            'Nhóm phân loại {0} hiện ở form Thêm / Sửa mặt hàng và bộ lọc Kho. Nhóm có khóa dùng để lọc theo loại việc nên không đổi tên hay xóa.'.trf([label])),
        if (groups.isEmpty) _empty(context, 'Chưa có nhóm nào.'.tr),
        for (final g in groups)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(g.system ? Icons.lock_outline_rounded : Icons.folder_outlined),
            title: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(g.system
                ? '{0} mặt hàng · dùng để lọc theo loại việc'.trf([g.count])
                : '{0} mặt hàng'.trf([g.count])),
            trailing: g.system
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Sửa tên'.tr,
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _rename(g),
                      ),
                      IconButton(
                        tooltip: 'Xóa'.tr,
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => _delete(g),
                      ),
                    ],
                  ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _add,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    isDense: true, hintText: 'Thêm nhóm {0} mới'.trf([label])),
                onSubmitted: (_) => _addGroup(),
              ),
            ),
            IconButton(
              tooltip: 'Thêm nhóm'.tr,
              icon: const Icon(Icons.add_rounded),
              onPressed: _addGroup,
            ),
          ],
        ),
      ],
    );
  }
}
// ==================================================================== Xuất dữ liệu

class ExportSettingsSection extends StatelessWidget {
  const ExportSettingsSection({super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sub(context,
              'Xuất từng mục (ca làm, phân thuốc, chi phí và công) của kỳ đã chọn ra file PDF kèm ảnh, để lưu hoặc đưa cho Gemini phân tích.'.tr),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: () => showExportDialog(context),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text('Chọn kỳ và xuất'.tr),
            ),
          ),
        ],
      );
}

/// Liên kết Google Maps: có tọa độ → ghim tọa độ; chưa có → tìm theo tên nơi
/// (trống thì mở bản đồ).
Uri mapsUrl(double? lat, double? lng, String place) {
  if (lat != null && lng != null) {
    return Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
    });
  }
  final q = place.trim();
  return q.isEmpty
      ? Uri.https('www.google.com', '/maps/')
      : Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': q});
}
