import 'package:flutter/services.dart';
import '../../widgets/seg_label.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../state/settings/settings_layout.dart';
import '../../../domain/models/stock_item.dart';
import '../../forms/form_kit.dart';
import '../../widgets/glass.dart';
import '../../shell/donate.dart';
import '../../shell/shell_tools.dart';
import 'app_sections.dart';
import 'connect_sections.dart';
import 'garden_sections.dart';
import '../../../core/i18n/i18n.dart';

/// Từ độ rộng này (vùng nội dung) trở lên: Master–Detail.
const double settingsSplitMinWidth = 640;

/// Các mục đang mở trên điện thoại (nhớ trong phiên làm việc).
class SettingsOpenNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) =>
      state = state.contains(id) ? ({...state}..remove(id)) : {...state, id};
}

final settingsOpenProvider =
    NotifierProvider<SettingsOpenNotifier, Set<String>>(SettingsOpenNotifier.new);

/// Nội dung của một mục cài đặt.
Widget settingsBody(String id) => switch (id) {
      'appearance' => const AppearanceSection(),
      'navBar' => const NavBarSection(),
      'navigation' => const NavigationSection(),
      'dayRemind' => const DayRemindSection(),
      'workTypes' => const WorkTypesSection(),
      'format' => const FormatSection(),
      'demo' => const DemoSection(),
      'guide' => const GuideSection(),
      'sheets' => const SheetsSection(),
      'devices' => const DevicesSection(),
      'weather' => const WeatherSection(),
      'images' => const ImagesSection(),
      'backup' => const BackupSection(),
      'update' => const UpdateSection(),
      'donate' => const DonateSection(),
      'plots' => const PlotsSection(),
      'location' => const LocationSection(),
      'trees' => const TreesSection(),
      'cycles' => const CyclesSection(),
      'water' => const WaterSection(),
      'seasons' => const SeasonsSection(),
      'pesticideGroups' => const ItemGroupsSection(kind: StockKind.pesticide),
      'supplyGroups' => const ItemGroupsSection(kind: StockKind.supply),
      'csv' => const CsvSettingsSection(),
      _ => const SizedBox.shrink(),
    };

/// Cài đặt: 3 tab (Ứng dụng, Kết nối, Vườn), tìm kiếm không dấu, ẩn / hiện
/// và đổi thứ tự mục. Điện thoại: thẻ thu gọn bấm mới xổ ra; màn rộng
/// (>= 900 px): danh mục bên trái, nội dung bên phải.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _search = TextEditingController();
  SettingsTab _tab = SettingsTab.app;
  String? _selected;
  final _collapsedInSearch = <String>{};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _searching => _search.text.trim().isNotEmpty;

  List<SettingsEntry> _entries(SettingsLayout layout) {
    if (!_searching) return layout.arrange(_tab);
    return SettingsSearch.filter([
      for (final t in SettingsTab.values) ...layout.arrange(t),
    ], _search.text);
  }

  void _onQuery(String _) => setState(_collapsedInSearch.clear);

  @override
  Widget build(BuildContext context) {
    final layout = ref.watch(settingsLayoutProvider);
    final entries = _entries(layout);
    return Scaffold(
      appBar: AppBar(
        title: Text('Cài đặt'.tr),
        actions: [
          IconButton(
            tooltip: 'Tùy chỉnh mục'.tr,
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => showFormSheet<void>(
              context,
              title: 'Tùy chỉnh mục cài đặt'.tr,
              builder: (_) => const _CustomizeBody(),
            ),
          ),
        ],
      ),
      body: Column(children: [
        if (ToolPopupScope.compactOf(context) &&
            ref.watch(settingsSearchOpenProvider))
          _searchRow(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth >= settingsSplitMinWidth
                ? _splitBody(context, entries)
                : _phoneBody(context, entries),
          ),
        ),
      ]),
    );
  }

  /// 3 tab (ẩn khi đang tìm kiếm).
  Widget _tabsBar() => _searching
      ? const SizedBox.shrink()
      : SegmentedButton<SettingsTab>(
          style: segStyle,
          segments: [
            for (final t in SettingsTab.values)
              ButtonSegment(value: t, label: segLabel(t.label)),
          ],
          selected: {_tab},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() {
            _tab = s.first;
            _selected = null;
          }),
        );

  /// Thanh dưới cùng: nút Home (về màn hình ứng dụng) + ô tìm kiếm, tầm với
  /// của ngón cái; tự nâng lên khi bàn phím mở.
  Widget _bottomBar() =>
      ToolPopupScope.compactOf(context) ? const SizedBox.shrink() : _fullBottomBar();

  /// Ô tìm kiếm nhỏ ở đầu trang (popup gọn: mở bằng nút kính lúp của popup).
  Widget _searchRow() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
        child: NavPillSurface(
          child: TextField(
            controller: _search,
            autofocus: true,
            onChanged: _onQuery,
            textInputAction: TextInputAction.search,
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 12),
              hintText: 'Tìm cài đặt (không cần gõ dấu)'.tr,
              prefixIcon: Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: 'Xóa tìm kiếm'.tr,
                icon: const Icon(Icons.close_rounded),
                onPressed: _clearSearch,
              ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
      );

  /// Xóa chữ đang tìm; ô đã trống thì thu bàn phím.
  void _clearSearch() {
    final wasEmpty = _search.text.isEmpty;
    setState(() {
      _search.clear();
      _collapsedInSearch.clear();
    });
    if (wasEmpty) FocusManager.instance.primaryFocus?.unfocus();
  }

  Widget _fullBottomBar() {
    // Bàn phím mở: thanh nằm sát bàn phím (bỏ đệm đáy, đệm trên gọn).
    final kb = MediaQuery.viewInsetsOf(context).bottom > 0 ||
        ToolPopupScope.keyboardOf(context);
    return GlassBar(
        topRadius: 20,
        child: SafeArea(
          top: false,
          bottom: !kb,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, kb ? 6 : 14, 12, kb ? 4 : 10),
            child: Center(
             heightFactor: 1,
             child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Row(
              children: [
                NavPillSurface(
                  child: SizedBox(
                    width: 52,
                    child: IconButton(
                      tooltip: 'Về màn hình ứng dụng'.tr,
                      icon: const Icon(Icons.home_rounded),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NavPillSurface(
                    child: TextField(
                      controller: _search,
                      onChanged: _onQuery,
                      textInputAction: TextInputAction.search,
                      textAlignVertical: TextAlignVertical.center,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(vertical: 14),
                        hintText: 'Tìm cài đặt (không cần gõ dấu)'.tr,
                        hintMaxLines: 1,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          tooltip: 'Xóa tìm kiếm'.tr,
                          icon: const Icon(Icons.close_rounded),
                          onPressed: _clearSearch,
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            ),
            ),
          ),
        ),
      );
  }

  // ------------------------------------------------------------ Điện thoại

  Widget _phoneBody(BuildContext context, List<SettingsEntry> entries) {
    final open = ref.watch(settingsOpenProvider);
    final empty = entries.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                _searching
                    ? 'Không có mục nào khớp "{0}".'.trf([_search.text.trim()])
                    : 'Tất cả mục của tab này đang ẩn (nút Tùy chỉnh ở góc trên).'.tr,
                textAlign: TextAlign.center,
              ),
            ),
          )
        : null;
    Widget card(SettingsEntry e) => _EntryCard(
          entry: e,
          showTab: _searching,
          open: _searching
              ? !_collapsedInSearch.contains(e.id)
              : open.contains(e.id),
          onToggle: () {
            if (_searching) {
              setState(() => _collapsedInSearch.contains(e.id)
                  ? _collapsedInSearch.remove(e.id)
                  : _collapsedInSearch.add(e.id));
            } else {
              ref.read(settingsOpenProvider.notifier).toggle(e.id);
            }
          },
        );
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_tabsBar(), const SizedBox(height: 12), if (empty != null) empty],
    );
    // Bấm giữ một thẻ rồi kéo để đổi vị trí (như trang Hôm nay); khi đang
    // tìm kiếm thì chỉ hiện danh sách kết quả.
    final Widget body = _searching
        ? ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [header, for (final e in entries) card(e)],
          )
        : ReorderableListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            header: header,
            buildDefaultDragHandles: false,
            onReorderStart: (_) => HapticFeedback.heavyImpact(),
            onReorderItem: (o, n) => ref
                .read(settingsLayoutProvider.notifier)
                .reorderVisible(_tab, o, n),
            children: [
              for (final (i, e) in entries.indexed)
                ReorderableDelayedDragStartListener(
                  key: ValueKey(e.id),
                  index: i,
                  child: card(e),
                ),
            ],
          );
    final list = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: body,
      ),
    );
    // Thanh tìm kiếm nổi (kính mờ) đè lên danh sách; danh sách chừa đệm đáy.
    return Stack(children: [
      Positioned.fill(child: list),
      Positioned(left: 0, right: 0, bottom: 0, child: _bottomBar()),
    ]);
  }
  // --------------------------------------------------------- Màn rộng

  Widget _splitBody(BuildContext context, List<SettingsEntry> entries) {
    final scheme = Theme.of(context).colorScheme;
    final selected = entries.where((e) => e.id == _selected).firstOrNull ??
        entries.firstOrNull;
    Widget tile(SettingsEntry e) => Card(
          margin: const EdgeInsets.only(top: 6),
          color: e.id == selected?.id ? scheme.primaryContainer : null,
          child: ListTile(
            leading: Icon(e.icon),
            title:
                Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: _searching ? Text(e.tab.label) : null,
            onTap: () => setState(() => _selected = e.id),
          ),
        );
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: MediaQuery.sizeOf(context).width >= 1000 ? 400 : 300,
          child: Column(
            children: [
              Expanded(
                child: _searching
                    ? ListView(
                        primary: false,
                        padding: const EdgeInsets.fromLTRB(24, 8, 14, 24),
                        children: [
                          _tabsBar(),
                          const SizedBox(height: 8),
                          if (entries.isEmpty)
                            Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('Không có mục nào.'.tr),
                            ),
                          for (final e in entries) tile(e),
                        ],
                      )
                    // Bấm giữ rồi kéo để đổi vị trí mục.
                    : ReorderableListView(
                        primary: false,
                        padding: const EdgeInsets.fromLTRB(24, 8, 14, 24),
                        buildDefaultDragHandles: false,
                        onReorderStart: (_) => HapticFeedback.heavyImpact(),
                        onReorderItem: (o, n) => ref
                            .read(settingsLayoutProvider.notifier)
                            .reorderVisible(_tab, o, n),
                        header: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _tabsBar(),
                            const SizedBox(height: 8),
                            if (entries.isEmpty)
                              Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('Không có mục nào.'.tr),
                              ),
                          ],
                        ),
                        children: [
                          for (final (i, e) in entries.indexed)
                            ReorderableDelayedDragStartListener(
                              key: ValueKey(e.id),
                              index: i,
                              child: tile(e),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: selected == null
              ? const SizedBox.shrink()
              : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Align(
                    key: ValueKey(selected.id),
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: ListView(
                        primary: false,
                        padding: const EdgeInsets.fromLTRB(20, 16, 24, 32),
                        children: [
                          Text(selected.title,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 12),
                          settingsBody(selected.id),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
    // Thanh Home + tìm kiếm nằm giữa, trải suốt bề ngang trang.
    return Column(children: [Expanded(child: row), _bottomBar()]);
  }
}

/// Thẻ thu gọn của một mục (điện thoại).
class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.open,
    required this.onToggle,
    this.showTab = false,
  });

  final SettingsEntry entry;
  final bool open;
  final bool showTab;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(entry.icon),
            title: Text(entry.title,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: showTab ? Text(entry.tab.label) : null,
            trailing: AnimatedRotation(
              turns: open ? 0.5 : 0,
              duration: const Duration(milliseconds: 160),
              child: const Icon(Icons.expand_more_rounded),
            ),
            onTap: onToggle,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: settingsBody(entry.id),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// Hộp "Tùy chỉnh mục": bật / tắt hiển thị và kéo để đổi thứ tự theo từng tab.
class _CustomizeBody extends ConsumerWidget {
  const _CustomizeBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(settingsLayoutProvider);
    final ctrl = ref.read(settingsLayoutProvider.notifier);
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                  child: Text(
                    'Bật / tắt để ẩn hoặc hiện mục; kéo biểu tượng bên phải để đổi thứ tự.'.tr,
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
                for (final tab in SettingsTab.values) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                    child: Text(tab.label, style: theme.textTheme.titleSmall),
                  ),
                  ReorderableListView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    onReorderItem: (o, n) => ctrl.move(tab, o, n),
                    children: [
                      for (final (i, e)
                          in layout.arrange(tab, includeHidden: true).indexed)
                        ListTile(
                          key: ValueKey(e.id),
                          dense: true,
                          leading: Switch(
                            value: !layout.hidden.contains(e.id),
                            onChanged: (_) => ctrl.toggle(e.id),
                          ),
                          title: Text(e.title,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: ReorderableDragStartListener(
                            index: i,
                            child: const Padding(
                              padding: EdgeInsets.all(8),
                              child: Icon(Icons.drag_handle_rounded),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                    onPressed: ctrl.reset, child: Text('Đặt lại'.tr)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Xong')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}





