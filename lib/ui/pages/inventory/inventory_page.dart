import 'dart:math' as math;

import '../../widgets/seg_label.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../widgets/fab_side.dart';
import '../../widgets/float_button.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/layout/breakpoints.dart';
import '../../../domain/models/stock_item.dart';
import '../../../state/data_providers.dart';
import '../../../state/inventory/stock_view.dart';
import '../../../state/layout/dash_layout.dart';
import '../../../state/navigation/app_tab.dart';
import '../../../state/navigation/back_handlers.dart';
import '../../../state/navigation/detail_state.dart';
import '../../../state/settings/app_settings.dart';
import '../../../state/settings/view_memory.dart';
import '../../details/master_detail.dart';
import '../../widgets/animated_indexed_stack.dart';
import '../../widgets/common.dart';
import '../../widgets/dash_grid.dart';
import '../../widgets/auto_hide_bar.dart';
import '../../widgets/function_strip.dart' show StripAction;
import '../../widgets/pill_segmented.dart';
import '../../widgets/remembered_sub_tab.dart';
import '../library/library_page.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';
import '../../widgets/glass.dart';

/// Ô tổng hợp của Kho (dùng chung bố cục cho Phân thuốc và Vật tư).
/// Mặc định ẩn cả lưới (giống bản cũ); bật lại trong menu Xem.
const stockLayout = DashPageSpec('stock', [
  TileConf('value', 1, 1),
  TileConf('low', 1, 1),
  TileConf('out', 1, 1),
  TileConf('planned', 1, 1),
  TileConf('ok', 1, 1, hidden: true),
]);

/// Kho: Phân thuốc / Vật tư — thẻ theo nhóm (chấm trạng thái) hoặc bảng,
/// lọc Còn/Sắp hết/Đã hết, xếp, tìm kiếm.
class InventoryPage extends ConsumerStatefulWidget {
  const InventoryPage({super.key});

  @override
  ConsumerState<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends ConsumerState<InventoryPage>
    with RememberedSubTab {
  @override
  String get subTabKey => ViewMemory.stockKind;
  @override
  int get subTabCount => StockKind.values.length + 1; // + Thư viện
  @override
  AppTab get subTabOwner => AppTab.inventory;

  VoidCallback? _unregisterSearch;

  @override
  void initState() {
    super.initState();
    // Back / Esc: đóng ô tìm kiếm trước.
    _unregisterSearch = ref.read(backHandlersProvider).add(
          AppTab.inventory,
          BackLevel.overlay,
          () => ref.read(stockViewProvider.notifier).closeSearch(),
        );
  }

  @override
  void dispose() {
    _unregisterSearch?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MasterDetail(
      tab: AppTab.inventory,
      emptyText: _library
          ? 'Chọn một ảnh để xem lớn.'.tr
          : 'Chọn một mặt hàng để xem tồn kho và lịch sử phiếu.'.tr,
      emptyIcon: _library ? Icons.photo_outlined : Icons.inventory_2_outlined,
      master: _master(),
    );
  }

  /// Tab con thứ 3: Thư viện ảnh.
  bool get _library => subTab >= StockKind.values.length;

  Widget _master() {
    final searchOpen = !_library &&
        ref.watch(stockViewProvider.select((v) => v.searchOpen));
    // Thanh chức năng ở dưới → ô tìm kiếm cũng ở dưới (nằm trên bàn phím khi gõ).
    final searchAtBottom = ref.watch(appSettingsProvider.select((s) => s.tabBarPos)) ==
            TabBarPos.bottom;
    final search = AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: searchAtBottom ? Alignment.bottomCenter : Alignment.topCenter,
      child: searchOpen
          ? const _SearchField()
          : const SizedBox(width: double.infinity),
    );
    // Ô tìm kiếm mở ở đáy đã chiếm chỗ các thanh → danh sách không chừa đệm thêm.
    final list = Expanded(
      child: MediaQuery.removePadding(
        context: context,
        removeBottom: searchAtBottom && searchOpen,
        child: AnimatedIndexedStack(
          index: subTab,
          children: [
            for (final k in StockKind.values) _StockList(kind: k),
            const LibraryView(),
          ],
        ),
      ),
    );
    // Màn hình lớn (cột icon): mức tồn, kiểu xem... thành icon, không popup.
    final view = ref.watch(stockViewProvider);
    final vctrl = ref.read(stockViewProvider.notifier);
    final cards = view.mode == StockViewMode.cards;
    // Màn lớn đặt ngang: đổi kiểu xem, lọc ảnh… là nút nổi ở góc dưới.
    final float = context.floatTools;
    return FunctionBarLayout(
      filterActions: _library
          ? (float ? null : libraryStripActions(context, ref))
          : [
        // Bật Ô tổng hợp: lọc bằng cách chạm ô, bỏ các nút mức tồn.
        if (!view.showTiles) ...[
        StripAction(Icons.filter_alt_off_outlined, 'Tất cả'.tr,
            () => vctrl.setFilter(null),
            on: view.filter == null),
        for (final (l, icon) in [
          (StockLevel.ok, Icons.check_circle_outline_rounded),
          (StockLevel.low, Icons.warning_amber_rounded),
          (StockLevel.out, Icons.remove_shopping_cart_outlined),
        ])
          StripAction(icon, l.label, () => vctrl.setFilter(l),
              on: view.filter == l),
        ],
        if (!float) ...[
          if (!view.showTiles) const StripAction.divider(),
          StripAction(
              cards ? Icons.table_rows_outlined : Icons.grid_view_rounded,
              cards ? 'Xem dạng bảng'.tr : 'Xem dạng thẻ'.tr,
              () => vctrl
                  .setMode(cards ? StockViewMode.table : StockViewMode.cards)),
          StripAction(Icons.tune_rounded, 'Xem & xếp'.tr,
              () => _showViewSheet(context)),
        ],
      ],
      barActions: [
        for (final (i, k) in StockKind.values.indexed)
          StripAction(
            const [Icons.science_outlined, Icons.view_in_ar_outlined][i],
            k.label,
            () => setSubTab(i),
            on: i == subTab,
          ),
        StripAction(Icons.photo_library_outlined, 'Thư viện'.tr,
            () => setSubTab(StockKind.values.length),
            on: _library),
      ],
      filter: _library
          ? (float ? null : const LibraryFilterBars())
          : float && view.showTiles
              ? null
              : _FilterRow(kind: StockKind.values[subTab]),
      bar: PillSegmented(
        labels: [for (final k in StockKind.values) k.label, 'Thư viện'.tr],
        icons: const [
          Icons.science_outlined,
          Icons.view_in_ar_outlined,
          Icons.photo_library_outlined,
        ],
        index: subTab,
        onChanged: setSubTab,
      ),
      child: FloatArea(
        bar: searchOpen
            ? null
            : _library
                ? (float ? const LibraryFloatBar() : null)
                : const _StockFloatBar(),
        // Builder: lấy đệm đáy đã cộng các thanh nổi.
        child: Builder(
          builder: (context) => Column(
            children: searchAtBottom
                ? [
                    list,
                    Padding(
                      padding: EdgeInsets.only(
                          bottom: searchOpen
                              ? MediaQuery.paddingOf(context).bottom
                              : 0),
                      child: search,
                    ),
                  ]
                : [search, list],
          ),
        ),
      ),
    );
  }
}
/// Nút nổi của Kho: Tìm kiếm ở sát mép; màn lớn đặt ngang có thêm đổi Thẻ / Bảng và Xem & xếp.
class _StockFloatBar extends ConsumerWidget {
  const _StockFloatBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(stockViewProvider.select((v) => v.mode)) ==
        StockViewMode.cards;
    final ctrl = ref.read(stockViewProvider.notifier);
    final buttons = [
      FloatButton(
          icon: Icons.search_rounded,
          tooltip: 'Tìm mặt hàng'.tr,
          onTap: ctrl.openSearch),
      if (context.floatTools) ...[
      FloatButton(
          icon: cards ? Icons.table_rows_outlined : Icons.grid_view_rounded,
          tooltip: cards ? 'Xem dạng bảng'.tr : 'Xem dạng thẻ'.tr,
          onTap: () => ctrl
              .setMode(cards ? StockViewMode.table : StockViewMode.cards)),
      FloatButton(
          icon: Icons.tune_rounded,
          tooltip: 'Xem & xếp'.tr,
          onTap: () => _showViewSheet(context)),
      ],
    ];
    return FloatRow(
        children: fabOnLeft(context, ref)
            ? buttons
            : buttons.reversed.toList());
  }
}

class _SearchField extends ConsumerStatefulWidget {
  const _SearchField();

  @override
  ConsumerState<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends ConsumerState<_SearchField> {
  late final TextEditingController _c =
      TextEditingController(text: ref.read(stockViewProvider).query);
  final FocusNode _focus = FocusNode(debugLabel: 'stock-search');

  @override
  void initState() {
    super.initState();
    // Mở ô là gõ được ngay (autofocus không chắc ăn khi ô vừa giãn ra).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = ref.read(stockViewProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: TextField(
        controller: _c,
        focusNode: _focus,
        textInputAction: TextInputAction.search,
        onChanged: ctrl.setQuery,
        decoration: InputDecoration(
          hintText: 'Tìm theo tên, nhóm, đơn vị (gõ không dấu được)'.tr,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: IconButton(
            tooltip: 'Đóng tìm kiếm'.tr,
            icon: const Icon(Icons.close_rounded),
            onPressed: ctrl.closeSearch,
          ),
          isDense: true,
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(99),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _StockList extends ConsumerWidget {
  const _StockList({required this.kind});

  final StockKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref
        .watch(stockItemsProvider)
        .where((i) => i.kind == kind)
        .toList();
    final view = ref.watch(stockViewProvider);
    final ctrl = ref.read(stockViewProvider.notifier);
    final items = view.apply(all);
    final totalValue = all.fold<int>(0, (s, i) => s + i.stockValue);
    final Widget content;
    if (all.isEmpty) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: EmptyHint('Chưa có mặt hàng nào.'.tr,
            icon: Icons.inventory_2_outlined),
      );
    } else if (items.isEmpty) {
      content = SliverFillRemaining(
        hasScrollBody: false,
        child: EmptyHint('Không có mặt hàng phù hợp.'.tr,
            icon: Icons.search_off_rounded),
      );
    } else {
      content = SliverPadding(
        // Chừa chỗ cho nút tìm kiếm nổi.
        padding: EdgeInsets.fromLTRB(16, 4, 16, 8 + MediaQuery.paddingOf(context).bottom),
        sliver: SliverToBoxAdapter(
          child: view.mode == StockViewMode.cards
              ? _GroupMasonry(groups: StockView.groups(items))
              : _StockTable(items: items, view: view),
        ),
      );
    }

    return CustomScrollView(
      primary: false,
      slivers: [
        SliverToBoxAdapter(
          child: _SummaryLine(
            kind: kind,
            count: all.length,
            totalValue: totalValue,
          ),
        ),
        if (view.showTiles)
          SliverToBoxAdapter(
            child: _StockTiles(
              all: all,
              totalValue: totalValue,
              onFilter: ctrl.setFilter,
              filter: view.filter,
            ),
          ),
        content,
      ],
    );
  }
}

/// Thanh lọc Kho gọn: [Mức tồn ▾] [Dạng thẻ/bảng] [Xem & xếp], dàn đều.
class _FilterRow extends ConsumerWidget {
  const _FilterRow({required this.kind});

  final StockKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref
        .watch(stockItemsProvider)
        .where((i) => i.kind == kind)
        .toList();
    final view = ref.watch(stockViewProvider);
    final ctrl = ref.read(stockViewProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    int count(StockLevel l) => all.where((i) => i.level == l).length;
    final cards = view.mode == StockViewMode.cards;
    final current = view.filter;

    Widget slot(Widget child) => Expanded(child: child);
    Widget button(IconData icon, String label, VoidCallback onTap) => GlassPill(
          blur: false,
          halo: false,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 18, color: scheme.primary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    // Giá trị null bị PopupMenuButton coi là hủy → dùng 'all' cho mục Tất cả.
    final levelButton = PopupMenuButton<Object>(
      tooltip: 'Lọc theo mức tồn'.tr,
      position: PopupMenuPosition.under,
      onSelected: (l) => ctrl.setFilter(l is StockLevel ? l : null),
      itemBuilder: (context) => [
        CheckedPopupMenuItem<Object>(
          value: 'all',
          checked: current == null,
          child: Text('Tất cả {0}'.trf([all.length])),
        ),
        for (final l in StockLevel.values)
          CheckedPopupMenuItem<Object>(
            value: l,
            checked: current == l,
            child: Row(
              children: [
                _Dot(color: l.color(context)),
                const SizedBox(width: 8),
                Text('${l.label} ${count(l)}'),
              ],
            ),
          ),
      ],
      child: GlassPill(
        blur: false,
        halo: false,
        color: current == null ? null : scheme.primaryContainer,
        child: Container(
          height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (current != null) ...[
                _Dot(color: current.color(context)),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  current == null
                      ? 'Tất cả {0}'.trf([all.length])
                      : '${current.label} ${count(current)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.arrow_drop_down_rounded, size: 20),
            ],
          ),
        ),
      ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        children: [
          slot(levelButton),
          const SizedBox(width: 8),
          slot(Tooltip(
            message: cards ? 'Xem dạng bảng'.tr : 'Xem dạng thẻ'.tr,
            child: button(
                cards ? Icons.table_rows_outlined : Icons.grid_view_rounded,
                cards ? 'Thẻ'.tr : 'Bảng'.tr,
                () => ctrl.setMode(
                    cards ? StockViewMode.table : StockViewMode.cards)),
          )),
          const SizedBox(width: 8),
          slot(Tooltip(
            message: 'Xem & xếp'.tr,
            child: button(Icons.tune_rounded, 'Xem & xếp'.tr,
                () => _showViewSheet(context)),
          )),
        ],
      ),
    );
  }
}

/// Bảng "Xem & xếp": kiểu xem, xếp theo (chạm lại để đảo chiều), ô tổng hợp.
void _showViewSheet(BuildContext context) {
  showAppSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const _ViewSheet(),
  );
}

class _ViewSheet extends ConsumerWidget {
  const _ViewSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(stockViewProvider);
    final ctrl = ref.read(stockViewProvider.notifier);
    final theme = Theme.of(context);
    Widget title(String s) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(s,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
        );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 8 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title('Kiểu xem'.tr),
          SegmentedButton<StockViewMode>(
            style: segStyle,
            segments: [
              for (final m in StockViewMode.values)
                ButtonSegment(
                  value: m,
                  label: segLabel(m.label),
                  icon: segNarrow(context)
                      ? null
                      : Icon(m == StockViewMode.cards
                          ? Icons.grid_view_rounded
                          : Icons.table_rows_outlined),
                ),
            ],
            selected: {view.mode},
            showSelectedIcon: false,
            onSelectionChanged: (s) => ctrl.setMode(s.first),
          ),
          title('Xếp theo (chạm lại để đảo chiều)'.tr),
          _SortRow(sort: view.sort, desc: view.desc, onTap: (s) => ctrl.setSort(s, toggle: true)),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Ô tổng hợp'.tr),
            subtitle: Text('Giá trị tồn, sắp hết, đã hết… phía trên danh sách.'.tr),
            value: view.showTiles,
            onChanged: ctrl.setShowTiles,
          ),
        ],
      ),
    );
  }
}
/// Các nút xếp cùng một hàng, cao bằng nhau; nút đang chọn chỉ khác màu.
class _SortRow extends StatelessWidget {
  const _SortRow({required this.sort, required this.desc, required this.onTap});

  static const double _height = 40;

  final StockSort sort;
  final bool desc;
  final ValueChanged<StockSort> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget button(StockSort s) {
      final on = s == sort;
      final fg = on ? scheme.onPrimary : scheme.onSurface;
      return Semantics(
        button: true,
        selected: on,
        child: Material(
          color: on ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(99),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onTap(s),
            child: Container(
              height: _height,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(s.label,
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
                if (on) ...[
                  const SizedBox(width: 2),
                  Icon(
                      desc
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      size: 14,
                      color: fg),
                ],
              ]),
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
          for (final s in StockSort.values) button(s),
        ]),
      ),
    );
  }
}

/// "Kho phân thuốc · 16 mặt hàng · Tồn kho 6,2tr đ".
class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.kind,
    required this.count,
    required this.totalValue,
  });

  final StockKind kind;
  final int count;
  final int totalValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 16, 10),
      child: Text.rich(
        TextSpan(
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          children: [
            TextSpan(
              text: 'Kho {0}'.trf([kind.label.toLowerCase()]),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: ' · {0} mặt hàng · Tồn kho '.trf([count])),
            TextSpan(
              text: VnFormat.moneyCompact(totalValue),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, this.size = 10});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Lưới ô tổng hợp (nhấn giữ để chỉnh) — bật trong menu Xem.
class _StockTiles extends StatelessWidget {
  const _StockTiles({
    required this.all,
    required this.totalValue,
    required this.onFilter,
    this.filter,
  });

  /// Mức tồn đang lọc.
  final StockLevel? filter;

  final List<StockItem> all;
  final int totalValue;
  final ValueChanged<StockLevel?> onFilter;

  @override
  Widget build(BuildContext context) {
    int count(StockLevel l) => all.where((i) => i.level == l).length;
    final spent = all.fold<int>(0, (s, i) => s + i.purchased);
    DashTileDef level(String id, StockLevel l, IconData icon) => DashTileDef(
          id: id,
          label: l.label,
          icon: icon,
          builder: (context, w, h) => DashStat(
            title: l.label,
            value: '${count(l)}',
            caption: filter == l ? 'Đang lọc · chạm để bỏ'.tr : 'Chạm để lọc'.tr,
            color: l.color(context),
            onTap: () => onFilter(filter == l ? null : l),
          ),
        );
    return DashGrid(
      page: stockLayout,
      scrollable: false,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      tiles: [
        DashTileDef(
          id: 'value',
          label: 'Giá trị tồn kho'.tr,
          icon: Icons.account_balance_wallet_outlined,
          builder: (context, w, h) => DashStat(
            title: 'Giá trị tồn'.tr,
            value: VnFormat.moneyCompact(totalValue),
            caption: '{0} mặt hàng · chạm xem còn'.trf([all.length]),
            onTap: () => onFilter(StockLevel.ok),
          ),
        ),
        level('low', StockLevel.low, Icons.warning_amber_rounded),
        level('out', StockLevel.out, Icons.remove_shopping_cart_outlined),
        DashTileDef(
          id: 'planned',
          label: 'Tổng kết chi phí'.tr,
          icon: Icons.payments_outlined,
          builder: (context, w, h) => DashStat(
            title: 'Tổng chi phí'.tr,
            value: VnFormat.moneyCompact(spent),
            caption: 'đã chi mua từ đầu · chạm xem tất cả'.tr,
            onTap: () => onFilter(null),
          ),
        ),
        level('ok', StockLevel.ok, Icons.check_circle_outline_rounded),
      ],
    );
  }
}

// ---------------------------------------------------------------- Dạng thẻ

/// Thẻ nhóm xếp nhiều cột (nhóm vào cột đang thấp nhất); thẻ cuối mỗi cột
/// giãn xuống → các cột bằng đáy.
class _GroupMasonry extends StatelessWidget {
  const _GroupMasonry({required this.groups});

  final List<(String, List<StockItem>)> groups;

  static const double _gap = 12;
  static const double _minCardWidth = 170;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Tối đa 3 cột, không nhiều hơn số nhóm → các cột luôn trải kín bề ngang.
      final cols = math.max(
          1,
          math.min(
              math.min(3, groups.length),
              ((c.maxWidth + _gap) / (_minCardWidth + _gap)).floor()));
      // Ước lượng chiều cao: tiêu đề + mỗi dòng mặt hàng.
      final heights = List<double>.filled(cols, 0);
      final columns = List.generate(cols, (_) => <int>[]);
      for (var g = 0; g < groups.length; g++) {
        var best = 0;
        for (var k = 1; k < cols; k++) {
          if (heights[k] < heights[best] - 0.5) best = k;
        }
        columns[best].add(g);
        heights[best] += 48 + 58.0 * groups[g].$2.length + _gap;
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var k = 0; k < cols; k++) ...[
              if (k > 0) const SizedBox(width: _gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = 0; j < columns[k].length; j++) ...[
                      if (j > 0) const SizedBox(height: _gap),
                      if (j == columns[k].length - 1)
                        Expanded(child: _GroupCard(group: groups[columns[k][j]]))
                      else
                        _GroupCard(group: groups[columns[k][j]]),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    });
  }
}

class _GroupCard extends StatelessWidget {
  const _GroupCard({required this.group});

  final (String, List<StockItem>) group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (name, items) = group;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                    text: name.tr,
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: ' (${items.length})',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ]),
                style: theme.textTheme.titleSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final i in items) ...[
              Divider(
                height: 1,
                indent: 8,
                endIndent: 8,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
              _ItemRow(item: i),
            ],
          ],
        ),
      ),
    );
  }
}

/// Một mặt hàng: chấm trạng thái + tên; "tồn đơn vị · ngày nhập cuối".
class _ItemRow extends ConsumerWidget {
  const _ItemRow({required this.item});

  final StockItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final detail = DetailRef.stockItem(item.id);
    final selected = isDetailSelected(context, ref, detail);
    final sub = [
      '${VnFormat.number(item.quantity)} ${item.unit}',
      if (item.lastInDate != null) VnFormat.dayMonth(item.lastInDate!),
    ].join(' · ');
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => openDetail(context, ref, detail),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Dot(color: item.level.color(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- Dạng bảng

class _Col {
  const _Col(this.label, this.flex, {this.sort, this.end = true});
  final String label;
  final int flex;
  final StockSort? sort;
  final bool end;
}

/// Bảng mặt hàng; bấm tiêu đề cột để xếp (bấm lại → đảo chiều).
/// Hẹp (< 560 px): Tên (kèm đơn vị · ngày nhập) | Tồn | Giá trị.
class _StockTable extends ConsumerWidget {
  const _StockTable({required this.items, required this.view});

  final List<StockItem> items;
  final StockView view;

  static const _wide = [
    _Col('Tên', 4, sort: StockSort.name, end: false),
    _Col('Tồn', 2, sort: StockSort.qty),
    _Col('Đơn vị', 2, end: false),
    _Col('Giá BQ', 2, sort: StockSort.price),
    _Col('Giá trị', 2, sort: StockSort.value),
    _Col('Nhập cuối', 2, sort: StockSort.lastIn),
  ];
  static const _narrow = [
    _Col('Tên', 5, sort: StockSort.name, end: false),
    _Col('Tồn', 2, sort: StockSort.qty),
    _Col('Giá trị', 3, sort: StockSort.value),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ctrl = ref.read(stockViewProvider.notifier);
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 560;
      final cols = wide ? _wide : _narrow;
      final divider = Divider(
          height: 1,
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6));
      return ClippedCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Tiêu đề cột.
            Container(
              color: theme.colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  for (final col in cols)
                    Expanded(
                      flex: col.flex,
                      child: _HeaderCell(
                        col: col,
                        active: col.sort != null && col.sort == view.sort,
                        desc: view.desc,
                        onTap: col.sort == null
                            ? null
                            : () => ctrl.setSort(col.sort!, toggle: true),
                      ),
                    ),
                ],
              ),
            ),
            for (var r = 0; r < items.length; r++) ...[
              if (r > 0) divider,
              _TableRow(item: items[r], cols: cols, wide: wide),
            ],
          ],
        ),
      );
    });
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.col,
    required this.active,
    required this.desc,
    required this.onTap,
  });

  final _Col col;
  final bool active;
  final bool desc;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        active ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant;
    final text = Flexible(
      child: Text(
        col.label.tr,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelMedium
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
    final arrow = Icon(
      desc ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
      size: 14,
      color: color,
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          mainAxisAlignment:
              col.end ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            if (active && col.end) arrow,
            text,
            if (active && !col.end) arrow,
          ],
        ),
      ),
    );
  }
}

class _TableRow extends ConsumerWidget {
  const _TableRow({required this.item, required this.cols, required this.wide});

  final StockItem item;
  final List<_Col> cols;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final detail = DetailRef.stockItem(item.id);
    final selected = isDetailSelected(context, ref, detail);
    final last =
        item.lastInDate == null ? '—' : VnFormat.dayMonth(item.lastInDate!);

    Widget cell(String text, {bool end = true, TextStyle? style}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: end ? TextAlign.end : TextAlign.start,
            style: style,
          ),
        );

    final name = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          _Dot(color: item.level.color(context), size: 9),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                if (!wide)
                  Text('${item.unit} · $last',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted),
              ],
            ),
          ),
        ],
      ),
    );

    final cells = <String, Widget>{
      'Tên': name,
      'Tồn': cell(VnFormat.number(item.quantity),
          style: const TextStyle(fontWeight: FontWeight.w600)),
      'Đơn vị': cell(item.unit, end: false, style: muted),
      'Giá BQ': cell(VnFormat.moneyCompact(item.avgPrice)),
      'Giá trị': cell(VnFormat.moneyCompact(item.stockValue)),
      'Nhập cuối': cell(last, style: muted),
    };

    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      child: InkWell(
        onTap: () => openDetail(context, ref, detail),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: wide ? 12 : 8),
          child: Row(
            children: [
              for (final col in cols)
                Expanded(flex: col.flex, child: cells[col.label]!),
            ],
          ),
        ),
      ),
    );
  }
}



