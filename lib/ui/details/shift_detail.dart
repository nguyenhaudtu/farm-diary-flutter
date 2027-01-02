import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/local/app_database.dart' show OldAppWriteException;
import '../../core/layout/breakpoints.dart';
import '../../state/settings/app_settings.dart';

import '../../core/format/vn_format.dart';
import '../../data/repositories/shift_repository.dart';
import '../../data/repositories/stock_repository.dart';
import '../../domain/models/details.dart';
import '../../domain/models/shift.dart';
import '../../domain/models/stock_item.dart';
import '../../domain/services/day.dart';
import '../../domain/services/shift_rules.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/navigation/app_tab.dart';
import '../../state/navigation/detail_state.dart';
import '../../state/navigation/nav_controller.dart';
import '../forms/form_kit.dart';
import '../forms/recipe_actions.dart';
import '../forms/shift_actions.dart';
import '../pages/misc/recipes_page.dart' show RecipeDetail;
import '../pages/library/photo_viewer.dart' show ShiftPhotoStrip;
import '../shell/route_depth.dart';
import '../widgets/common.dart';
import 'detail_parts.dart';
import 'master_detail.dart' show DetailPaneTab;
import 'shift_cost.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';
import '../widgets/app_date_picker.dart';

/// Chi tiết ca. Đổi trạng thái / kiểu dùng phân thuốc / số lượng chỉ là bản
/// nháp: bấm **Lưu** mới ghi và vẫn ở lại trang; **Đóng**
/// thoát không lưu. Ba nút tròn (Lưu, Đóng, Menu) nổi ở góc dưới màn hình.
/// Dùng chung cho khung phải và bảng trượt lên.
class ShiftDetail extends ConsumerStatefulWidget {
  const ShiftDetail({
    super.key,
    required this.shiftId,
    required this.inSheet,
    required this.onClose,
  });

  final String shiftId;

  /// Trong bảng trượt lên (đóng = đóng bảng).
  final bool inSheet;
  final VoidCallback onClose;

  @override
  ConsumerState<ShiftDetail> createState() => _ShiftDetailState();
}

class _ShiftDetailState extends ConsumerState<ShiftDetail> {
  // ---- bản nháp
  ShiftStatus? _status;
  bool? _useLeft;
  bool? _more;
  bool _slip = false;
  final _qty = <String, TextEditingController>{};
  bool _saving = false;

  // ---- ảnh chụp dữ liệu hiện tại (cho nút nổi)
  Shift? _shift;
  ShiftLines? _lines;

  /// Loại đã có trong ca làm tiếp ngay sau (xem [_watchNextKinds]).
  Set<StockKind>? _nextKinds;

  OverlayEntry? _bar;
  bool _menuOpen = false;
  bool _covered = false;
  int _baseDepth = 0;

  @override
  void initState() {
    super.initState();
    // Có trang / hộp thoại khác phủ lên (vd. form Sửa) thì ẩn ba nút nổi.
    _baseDepth = RouteDepthObserver.depth.value;
    RouteDepthObserver.depth.addListener(_onDepth);
    _nav = ref.read(navControllerProvider);
    _nav.currentIndex.addListener(_onTab);
  }

  /// Khung phải thuộc một trang: sang trang khác thì ẩn các nút nổi.
  late final NavController _nav;
  AppTab? _ownTab;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ownTab = DetailPaneTab.maybeOf(context);
  }

  void _onTab() {
    _menuOpen = false;
    _bar?.markNeedsBuild();
  }

  void _onDepth() {
    final covered = RouteDepthObserver.depth.value > _baseDepth;
    if (covered == _covered) return;
    _covered = covered;
    _bar?.markNeedsBuild();
  }
  @override
  void dispose() {
    RouteDepthObserver.depth.removeListener(_onDepth);
    _nav.currentIndex.removeListener(_onTab);
    _bar?.remove();
    _bar?.dispose();
    for (final c in _qty.values) {
      c.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ bản nháp

  double? _parsed(ShiftMaterialLine m) {
    final c = _qty[m.itemId];
    return c == null ? null : parseQty(c.text);
  }

  bool get _qtyChanged {
    final lines = _lines;
    if (lines == null) return false;
    for (final m in lines.materials) {
      final v = _parsed(m);
      if (v != null && (v - m.qty).abs() > 1e-9) return true;
    }
    return false;
  }

  bool get _optionsChanged {
    final s = _shift?.series;
    if (s == null) return false;
    return (_useLeft != null && _useLeft != s.useLeft) ||
        (_more != null && _more != s.more);
  }

  bool get _dirty {
    final s = _shift;
    if (s == null) return false;
    return _slip ||
        (_status != null && _status != s.status) ||
        _optionsChanged ||
        _qtyChanged;
  }

  void _touch(VoidCallback f) {
    setState(f);
    _bar?.markNeedsBuild();
  }

  void _discard() {
    _status = null;
    _useLeft = null;
    _more = null;
    _slip = false;
    for (final c in _qty.values) {
      c.dispose();
    }
    _qty.clear();
  }

  Future<void> _save() async {
    final shift = _shift;
    if (shift == null || !_dirty || _saving) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(shiftRepositoryProvider);
    final lines = _lines;
    _touch(() => _saving = true);
    try {
      // Mọi thay đổi ghi trong MỘT giao dịch.
      await ref.read(dbWritesProvider).run((w) async {
        if (_optionsChanged) {
          await repo.setSeriesOptions(shift.id,
              useLeft: _useLeft, more: _more);
        }
        if (_qtyChanged && lines != null) {
          final input = await repo.inputOf(shift.id);
          final byItem = {
            for (final m in lines.materials)
              m.itemId: _parsed(m) ?? m.qty,
          };
          await repo.update(
            shift.id,
            ShiftInput(
              workTypes: input.workTypes,
              extraWorkCodes: input.extraWorkCodes,
              date: input.date,
              status: input.status,
              title: input.title,
              plotIds: input.plotIds,
              stage: input.stage,
              batchNo: input.batchNo,
              startTime: input.startTime,
              endTime: input.endTime,
              cycleId: input.cycleId,
              waterMin: input.waterMin,
              recipeId: input.recipeId,
              remind: input.remind,
              tplName: input.tplName,
              weather: input.weather,
              note: input.note,
              images: input.images,
              labor: input.labor,
              materials: [
                for (final m in input.materials)
                  MaterialInput(
                      itemId: m.itemId, qty: byItem[m.itemId] ?? m.qty),
              ],
            ),
          );
        }
        if (_slip) {
          await repo.slip(shift.id);
        } else if (_status != null && _status != shift.status) {
          await repo.setStatus(shift.id, _status!);
        }
      });
      HapticFeedback.selectionClick();
      if (!mounted) return;
      _discard();
      _touch(() => _saving = false);
      showToast(messenger, 'Đã lưu ca "{0}"'.trf([shift.name]));
    } on ShiftRuleException catch (e) {
      _fail(messenger, e.message);
    } on InsufficientStockException catch (e) {
      _fail(messenger, e.toString());
    } on OldAppWriteException {
      // UpdateHost đã nhắc cập nhật kèm nút bấm.
      if (mounted) _touch(() => _saving = false);
    }
  }

  void _fail(ScaffoldMessengerState m, String text) {
    if (mounted) _touch(() => _saving = false);
    showToast(m, text);
  }

  // ------------------------------------------------------------ nút nổi

  /// Gắn / cập nhật ba nút tròn nổi ở góc dưới màn hình (lớp phủ gốc).
  void _syncBar() {
    if (!mounted) return;
    if (_bar == null) {
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      if (overlay == null) return;
      _bar = OverlayEntry(builder: _buildBar);
      overlay.insert(_bar!);
    } else {
      _bar!.markNeedsBuild();
    }
  }

  Widget _buildBar(BuildContext overlayContext) {
    final scheme = Theme.of(overlayContext).colorScheme;
    final pad = MediaQuery.paddingOf(overlayContext);
    // Cụm điều hướng nằm bên phải: nhường chỗ để không che nút +.
    final railInset = Breakpoints.railInsets(MediaQuery.sizeOf(overlayContext),
            navLeft: Breakpoints.navOnLeft(MediaQuery.sizeOf(overlayContext),
                ref.read(appSettingsProvider).navSide == NavSide.left))
        .$2;
    final shift = _shift;
    Widget round({
      required Widget child,
      required Color color,
      String? tooltip,
    }) =>
        Material(
          color: color,
          elevation: 6,
          shadowColor: Colors.black54,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(width: 52, height: 52, child: Center(child: child)),
        );

    if (_covered ||
        (_ownTab != null && _ownTab != _nav.currentTab) ||
        MediaQuery.viewInsetsOf(overlayContext).bottom > 0) {
      return const SizedBox.shrink();
    }
    final menuItems = <(String, IconData, String, Color?)>[
      ('recipe', Icons.science_outlined, 'Công thức'.tr, null),
      for (final k in _leftKinds)
        ('left_${k.code}', Icons.redo_rounded, _leftLabel(k), null),
      ('copy', Icons.content_copy_rounded, 'Nhân bản'.tr, null),
      ('template', Icons.bookmark_outline_rounded, 'Lưu mẫu'.tr, null),
      ('edit', Icons.edit_outlined, 'Sửa'.tr, null),
      ('delete', Icons.delete_outline_rounded, 'Xóa'.tr, scheme.error),
    ];
    final bar = Positioned(
      right: 16 + pad.right + railInset,
      bottom: 16 + pad.bottom,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_menuOpen) ...[
              for (final (v, icon, label, _) in menuItems)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    // Sửa: xanh; Xóa: đỏ; còn lại: nền trung tính. Cùng cỡ.
                    color: v == 'edit'
                        ? scheme.primary
                        : v == 'delete'
                            ? scheme.error
                            : scheme.surfaceContainerHighest,
                    elevation: 4,
                    shadowColor: Colors.black54,
                    borderRadius: BorderRadius.circular(24),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: shift == null
                          ? null
                          : () {
                              _menuOpen = false;
                              _bar?.markNeedsBuild();
                              _menu(v);
                            },
                      child: SizedBox(
                        width: 160,
                        height: 44,
                        child: Row(
                          children: [
                            const SizedBox(width: 18),
                            Icon(icon,
                                size: 20,
                                color: v == 'edit'
                                    ? scheme.onPrimary
                                    : v == 'delete'
                                        ? scheme.onError
                                        : scheme.onSurface),
                            const SizedBox(width: 12),
                            Expanded(child: Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: v == 'edit'
                                        ? scheme.onPrimary
                                        : v == 'delete'
                                            ? scheme.onError
                                            : scheme.onSurface))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 2),
            ],            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                round(
                  color: scheme.secondaryContainer,
                  child: IconButton(
                    tooltip: 'Menu',
                    icon: Icon(
                        _menuOpen
                            ? Icons.close_rounded
                            : Icons.more_horiz_rounded,
                        color: scheme.onSecondaryContainer),
                    onPressed: shift == null
                        ? null
                        : () {
                            _menuOpen = !_menuOpen;
                            _bar?.markNeedsBuild();
                          },
                  ),
                ),
                const SizedBox(width: 10),
                round(
                  color: scheme.surfaceContainerHighest,
                  child: IconButton(
                    tooltip: 'Đóng (không lưu)'.tr,
                    icon: Icon(Icons.close_rounded, color: scheme.onSurface),
                    onPressed: widget.onClose,
                  ),
                ),
                // Nút Xác nhận chỉ hiện khi có thay đổi chưa lưu.
                if (_dirty || _saving) ...[
                  const SizedBox(width: 10),
                  round(
                    color: scheme.primary,
                    child: IconButton(
                      tooltip: 'Lưu'.tr,
                      icon: Icon(Icons.check_rounded, color: scheme.onPrimary),
                      onPressed: _saving ? null : _save,
                    ),
                  ),
                ],              ],
            ),
          ],
        ),
      ),
    );
    // Menu mở: nền phía sau tối đi, chạm vào nền để đóng.
    return Stack(children: [
      if (_menuOpen)
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _menuOpen = false;
              _bar?.markNeedsBuild();
            },
            child: const ColoredBox(color: Color(0x99000000)),
          ),
        ),
      bar,
    ]);
  }
  Future<void> _menu(String v) async {
    final shift = _shift;
    if (shift == null) return;
    final repo = ref.read(shiftRepositoryProvider);
    final row = ref.read(shiftRowProvider(shift.id)).value;
    switch (v) {
      case 'recipe':
        final recipeId = row?.recipeId;
        if (recipeId != null) {
          await showAppSheet<void>(
            context: context,
            isScrollControlled: true,
            showDragHandle: true,
            useSafeArea: true,
            builder: (ctx) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: RecipeDetail(
                recipeId: recipeId,
                onClose: () => Navigator.of(ctx).pop(),
              ),
            ),
          );
        } else {
          await saveShiftAsRecipe(context, ref, shift.id);
        }
      case 'left_phan_thuoc':
        await _continueLeftover(StockKind.pesticide);
      case 'left_vat_tu':
        await _continueLeftover(StockKind.supply);
      case 'copy':
        await duplicateShiftForm(context, ref, shift.id);
      case 'template':
        await saveShiftTemplate(
          context,
          ref,
          shiftId: shift.id,
          suggestedName: shift.name,
          currentName: row?.tplName,
        );
      case 'edit':
        await editShift(context, ref, shift.id);
      case 'delete':
        final messenger = ScaffoldMessenger.of(context);
        final ok = await showAppDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Xóa ca này?'.tr),
            content: Text(
                'Phân thuốc/vật tư đã trừ sẽ được hoàn lại kho. Không hoàn tác được.'.tr),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Hủy'.tr),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Xóa'.tr),
              ),
            ],
          ),
        );
        if (ok != true) return;
        widget.onClose();
        try {
          await repo.delete(shift.id);
        } on ShiftRuleException catch (e) {
          showToast(messenger, e.message);
        } on InsufficientStockException catch (e) {
          showToast(messenger, e.toString());
        }
    }
  }

  /// Các loại (phân thuốc, vật tư) có trong ca.
  Set<StockKind> get _kinds =>
      {for (final m in _lines?.materials ?? const <ShiftMaterialLine>[]) m.kind};

  /// Loại còn mang phần dư sang ca sau được: ca 1 ngày / ca cuối của chuỗi thì
  /// mọi loại trong ca; đã có ca làm tiếp (Chưa làm) thì loại ca đó chưa có.
  List<StockKind> get _leftKinds {
    final ser = _shift?.series;
    final last = ser == null || ser.isLast;
    final next = _nextKinds;
    if (!last && next == null) return const [];
    return [
      for (final k in StockKind.values)
        if (_kinds.contains(k) && (last || !next!.contains(k))) k,
    ];
  }

  /// Ca chỉ có phân thuốc: "Dư thuốc"; có cả hai loại thì gọi đủ tên.
  String _leftLabel(StockKind k) => switch (k) {
        StockKind.supply => 'Dư vật tư'.tr,
        StockKind.pesticide =>
          _kinds.length > 1 ? 'Dư phân thuốc'.tr : 'Dư thuốc'.tr,
      };

  /// Còn dư [kind]: chọn ngày → thêm ca làm tiếp (dùng phần còn lại, không
  /// trừ kho thêm). Đã có ca làm tiếp cho loại kia thì thêm vào chính ca đó.
  /// Muốn pha thêm thì mở ca mới bật "Pha thêm".
  Future<void> _continueLeftover(StockKind kind) async {
    final shift = _shift;
    if (shift == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(shiftRepositoryProvider);
    final label = _leftLabel(kind);
    if (_nextKinds != null) {
      try {
        final d = await repo.addLeftover(shift.id, kind);
        showToast(messenger,
            'Đã thêm vào ca làm tiếp {0}: {1}'.trf([VnFormat.date(d), label]));
      } on ShiftRuleException catch (e) {
        showToast(messenger, e.message.tr);
      }
      return;
    }
    final from = Day.add(Day.of(shift.date), 1);
    final picked = await showAppDatePicker(
      context: context,
      helpText: 'Làm tiếp vào ngày'.tr,
      initialDate: from,
      firstDate: from,
      lastDate: Day.add(from, 90),
    );
    if (picked == null) return;
    try {
      await repo.continueLeftover(shift.id, date: picked, kind: kind);
      showToast(messenger,
          'Đã thêm ca làm tiếp {0}: {1}'.trf([VnFormat.date(picked), label]));
    } on ShiftRuleException catch (e) {
      showToast(messenger, e.message.tr);
    }
  }

  /// Loại đã có trong ca làm tiếp ngay sau (ca Chưa làm, chỉ dùng phần còn lại);
  /// null = không có ca như vậy.
  Set<StockKind>? _watchNextKinds(Shift shift) {
    final ser = shift.series;
    if (ser == null || ser.isLast) return null;
    final later = [
      for (final s in ref.watch(shiftsProvider))
        if (s.series case final x? when x.id == ser.id && x.i > ser.i) s,
    ]..sort((a, b) => a.series!.i.compareTo(b.series!.i));
    final next = later.firstOrNull;
    if (next == null ||
        next.status != ShiftStatus.planned ||
        next.series!.deductsStock) {
      return null;
    }
    final lines = ref.watch(shiftLinesProvider(next.id)).value;
    return lines == null ? null : {for (final m in lines.materials) m.kind};
  }

  // ------------------------------------------------------------- giao diện

  @override
  Widget build(BuildContext context) {
    final shift = ref
        .watch(shiftsProvider)
        .where((s) => s.id == widget.shiftId)
        .firstOrNull;
    if (shift == null) {
      return DetailMissing('Ca này đã bị xóa.'.tr);
    }
    final row = ref.watch(shiftRowProvider(widget.shiftId)).value;
    final lines = ref.watch(shiftLinesProvider(widget.shiftId)).value;
    _shift = shift;
    _lines = lines;
    _nextKinds = _watchNextKinds(shift);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncBar());

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = Day.of(DateTime.now());
    final date = Day.of(shift.date);
    final ser = shift.series;
    final future = Day.before(today, date);
    final open = shift.status.isPending;
    final canEndEarly = open && ser != null && ser.isChain && !ser.isLast;
    final note = row?.note?.trim() ?? '';
    final status = _slip ? ShiftStatus.planned : (_status ?? shift.status);
    final useLeft = _useLeft ?? ser?.useLeft ?? false;
    final more = _more ?? ser?.more ?? true;
    final inChainLater = ser != null && ser.i > 1 && open;
    // Pha thêm: sửa được số lượng; dùng phần còn lại thì ẩn cả danh sách.
    final editQty = inChainLater && useLeft && more;
    final showMaterials = !(inChainLater && useLeft && !more);
    final useLeftText = switch ((
      _kinds.contains(StockKind.pesticide),
      _kinds.contains(StockKind.supply)
    )) {
      (true, true) => 'Dùng phân thuốc, vật tư còn lại của ca trước'.tr,
      (false, true) => 'Dùng vật tư còn lại của ca trước'.tr,
      _ => 'Dùng phân thuốc còn lại của ca trước'.tr,
    };

    Widget statusButton(ShiftStatus st, {required bool enabled}) {
      final selected = status == st && !_slip || (_slip && st == ShiftStatus.planned);
      final color = st.color(context);
      final label = Text(st.label, maxLines: 1, overflow: TextOverflow.ellipsis);
      return selected
          ? FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor:
                    ThemeData.estimateBrightnessForColor(color) ==
                            Brightness.dark
                        ? Colors.white
                        : Colors.black,
              ),
              onPressed: null,
              child: label,
            )
          : OutlinedButton(
              style: OutlinedButton.styleFrom(
                  side: BorderSide(color: color.withValues(alpha: 0.6)),
                  foregroundColor: color),
              onPressed: enabled
                  ? () => _touch(() {
                        _slip = false;
                        _status = st;
                      })
                  : null,
              child: label,
            );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ShiftPhotoStrip(shiftId: shift.id),
        if (note.isNotEmpty) ...[
          _NoteStrip(note),
          const SizedBox(height: 8),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    shift.displayName,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  ShiftRainTag(shift),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(label: status.label, color: status.color(context)),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          [
            VnFormat.fullDate(date),
            if (shift.plot.isNotEmpty) shift.plot,
            shift.workType,
            if (row?.stage != null) row!.stage!.label,
          ].join(' · '),
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        if (row?.tplName != null && row!.tplName!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Icon(Icons.bookmark_rounded, size: 16, color: scheme.primary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text('Ca mẫu: {0}'.trf([row.tplName]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.primary)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        ShiftCostStats(shift: shift, lines: lines),

        // ---- Dùng phân thuốc còn lại / Pha thêm (ca thứ 2 trở đi)
        if (inChainLater) ...[
          DetailHeader('Phân thuốc / vật tư'.tr),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(useLeftText),
            value: useLeft,
            onChanged: (v) => _touch(() {
              _useLeft = v;
              // Bật dùng phần còn lại thì Pha thêm mặc định tắt.
              if (v) _more = false;
            }),
          ),
          if (useLeft)
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('Pha thêm'.tr),
              subtitle: more
                  ? Text('Sửa số lượng bên dưới rồi bấm Lưu.'.tr)
                  : null,
              value: more,
              onChanged: (v) => _touch(() => _more = v),
            ),
          if (useLeft && !more)
            DetailNote(useLeftText),
        ] else if (lines != null && lines.materials.isNotEmpty)
          DetailHeader('Phân thuốc / vật tư'.tr),
        if (showMaterials && lines != null && lines.materials.isNotEmpty)
          for (final m in lines.materials)
            editQty
                ? _QtyRow(
                    line: m,
                    controller: _qty.putIfAbsent(m.itemId,
                        () => TextEditingController(text: qtyText(m.qty))),
                    onChanged: () => _touch(() {}),
                  )
                : DetailRow(
                    title: m.itemName,
                    subtitle: '${VnFormat.number(m.qty)} ${m.unit}',
                    trailing: VnFormat.moneyCompact(m.amount),
                  ),
        if (_leftKinds.isNotEmpty && !_dirty)
          Wrap(
            spacing: 8,
            children: [
              for (final k in _leftKinds)
                Tooltip(
                  message: 'Còn dư: làm tiếp ngày sau, không trừ kho thêm'.tr,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact),
                    onPressed: () => _continueLeftover(k),
                    icon: const Icon(Icons.redo_rounded, size: 18),
                    label: Text(_leftLabel(k)),
                  ),
                ),
            ],
          ),
        if (inChainLater && useLeft && more)
          DetailNote(ser.deductsStock
              ? 'Khi Đang làm / Đã làm: trừ kho theo số lượng trong ca.'.tr
              : 'Chỉ dùng phần còn lại: không trừ thêm kho.'.tr),

        if (lines != null && lines.labor.isNotEmpty) ...[
          DetailHeader('Nhân công'.tr),
          for (final l in lines.labor)
            DetailRow(
              title: l.worker,
              subtitle: [
                if (l.task != null && l.task!.isNotEmpty) l.task!,
                l.paid ? 'Đã trả'.tr : 'Chưa trả'.tr
              ].join(' · '),
              trailing: VnFormat.moneyCompact(l.amount),
            ),
        ],

        // ---- Trạng thái (bản nháp)
        DetailHeader('Trạng thái'.tr),
        if (future)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: DetailNote(
                'Ca ở tương lai luôn là Chưa làm — kho chưa bị trừ.'.tr),
          ),
        _Grid(
          columns: 2,
          children: [
            statusButton(ShiftStatus.planned, enabled: true),
            statusButton(ShiftStatus.inProgress, enabled: !future),
            statusButton(ShiftStatus.done, enabled: !future),
            statusButton(ShiftStatus.endedEarly, enabled: canEndEarly && !future),
          ],
        ),
        if (canEndEarly && !future)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: DetailNote(
                'Kết thúc sớm: bỏ các ca Chưa làm phía sau trong chuỗi.'.tr),
          ),
        if (open) ...[
          const SizedBox(height: 6),
          _slip
              ? FilledButton.tonalIcon(
                  onPressed: () => _touch(() => _slip = false),
                  icon: const Icon(Icons.event_repeat_rounded, size: 20),
                  label: Text(
                    ser != null && ser.isChain
                        ? 'Sẽ dời cả chuỗi phía sau 1 ngày (bấm để bỏ)'.tr
                        : 'Sẽ dời lịch 1 ngày (bấm để bỏ)'.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                )
              : OutlinedButton.icon(
                  onPressed: () => _touch(() {
                    _slip = true;
                    _status = null;
                  }),
                  icon: const Icon(Icons.event_repeat_rounded, size: 20),
                  label: Text(
                    ser != null && ser.isChain
                        ? 'Chưa làm · dời cả chuỗi phía sau 1 ngày'.tr
                        : 'Chưa làm · dời lịch 1 ngày'.tr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
        ],
        // Chừa chỗ cho ba nút nổi.
        const SizedBox(height: 76),
      ],
    );
  }
}

/// Dòng phân thuốc có ô sửa số lượng (Pha thêm).
class _QtyRow extends StatelessWidget {
  const _QtyRow({
    required this.line,
    required this.controller,
    required this.onChanged,
  });

  final ShiftMaterialLine line;
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(line.itemName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 88,
            child: TextField(
              controller: controller,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.end,
              textInputAction: TextInputAction.done,
              scrollPadding: const EdgeInsets.only(bottom: 140),
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(isDense: true),
            ),
          ),
          // Đơn vị đứng ngoài ô: tên dài không che mất số.
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 90),
            child: Text(line.unit,
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}

/// Dải ghi chú nổi bật màu vàng ở đầu chi tiết ca.
class _NoteStrip extends StatelessWidget {
  const _NoteStrip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF4A3F10) : const Color(0xFFFFF3C4);
    final fg = dark ? const Color(0xFFFFE08A) : const Color(0xFF5B4A00);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.sticky_note_2_outlined, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(color: fg))),
        ],
      ),
    );
  }
}

/// Lưới nút chia đều [columns] cột (nút cuối hàng lẻ vẫn bằng độ rộng cột).
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    const gap = 6.0;
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final b in children) SizedBox(width: w, child: b)],
      );
    });
  }
}



