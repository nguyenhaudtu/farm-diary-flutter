import 'package:flutter/services.dart';
import '../../widgets/app_backdrop.dart';
import '../../widgets/pill_segmented.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../state/settings/app_settings.dart';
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
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/glass_style.dart';

/// Từ độ rộng này (vùng nội dung) trở lên: Master–Detail.
const double settingsSplitMinWidth = 640;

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
      'handbook' => const ToolPageSection(ShellTool.guide,
          'Việc cần làm theo từng giai đoạn của cây, sửa theo kinh nghiệm vườn mình.'),
      'recipes' => const ToolPageSection(ShellTool.recipes,
          'Công thức pha phân thuốc dùng lại khi thêm ca.'),
      'plots' => const PlotsSection(),
      'location' => const LocationSection(),
      'trees' => const TreesSection(),
      'cycles' => const CyclesSection(),
      'water' => const WaterSection(),
      'seasons' => const SeasonsSection(),
      'pesticideGroups' => const ItemGroupsSection(kind: StockKind.pesticide),
      'supplyGroups' => const ItemGroupsSection(kind: StockKind.supply),
      'csv' => const ExportSettingsSection(),
      _ => const SizedBox.shrink(),
    };

/// Cài đặt: 3 tab (Ứng dụng, Kết nối, Vườn), tìm kiếm không dấu, ẩn / hiện
/// và đổi thứ tự mục. Điện thoại: bấm một mục mở trang riêng; màn rộng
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

  void _onQuery(String _) => setState(() {});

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
      : PillSegmented(
          blur: false,
          labels: [for (final t in SettingsTab.values) t.label],
          index: _tab.index,
          onChanged: (i) => setState(() {
            _tab = SettingsTab.values[i];
            _selected = null;
          }),
        );

  /// Thanh dưới cùng: ô tìm kiếm trong tầm với
  /// của ngón cái; tự nâng lên khi bàn phím mở.
  Widget _bottomBar() =>
      ToolPopupScope.compactOf(context) ? const SizedBox.shrink() : _fullBottomBar();

  /// Ô tìm kiếm gọn: chữ gợi ý sát lề trái, giữa theo chiều dọc, cao bằng thanh tab con của các trang.
  /// Có chữ thì hiện nút xóa ở cuối.
  Widget _searchField({bool autofocus = false}) => NavPillSurface(
        child: SizedBox(
          height: AppTheme.pillHeight,
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _search,
            builder: (context, v, _) => TextField(
              controller: _search,
              autofocus: autofocus,
              onChanged: _onQuery,
              textInputAction: TextInputAction.search,
              // Lấp đầy chiều cao ô để chữ nằm giữa theo chiều dọc; lề trái 16.
              expands: true,
              maxLines: null,
              minLines: null,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                hintText: 'Nhập để tìm'.tr,
                hintMaxLines: 1,
                suffixIcon: v.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa tìm kiếm'.tr,
                        icon: const Icon(Icons.close_rounded, size: 18),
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
      );

  /// Ô tìm kiếm nhỏ ở đầu trang (popup gọn: mở bằng nút kính lúp của popup).
  Widget _searchRow() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
        child: _searchField(autofocus: true),
      );

  /// Xóa chữ đang tìm; ô đã trống thì thu bàn phím.
  void _clearSearch() {
    final wasEmpty = _search.text.isEmpty;
    setState(_search.clear);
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
          padding: EdgeInsets.fromLTRB(12, kb ? 6 : 10, 12, kb ? 4 : 8),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: _searchField(),
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ Điện thoại

  Widget _phoneBody(BuildContext context, List<SettingsEntry> entries) {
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
          onTap: () => openSettingsEntry(context, e),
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
    final selected = entries.where((e) => e.id == _selected).firstOrNull ??
        entries.firstOrNull;
    Widget tile(SettingsEntry e) => _EntryFrame(
          margin: const EdgeInsets.only(top: 6),
          selected: e.id == selected?.id,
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
                              padding: const EdgeInsets.all(16),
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
                                padding: const EdgeInsets.all(16),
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

/// Mở một mục cài đặt thành trang riêng (điện thoại).
Future<void> openSettingsEntry(BuildContext context, SettingsEntry entry) {
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AppBackdrop(child: SettingsEntryPage(entry: entry))));
}

class SettingsEntryPage extends StatelessWidget {
  const SettingsEntryPage({super.key, required this.entry});

  final SettingsEntry entry;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(entry.title)),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: settingsBody(entry.id),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Thẻ của một mục (điện thoại): bấm mở trang riêng.
/// Khung một danh mục. Kính: chỉ chữ trên nền, mục đang chọn tô nhạt (không
/// viền, không bóng); Phẳng: thẻ như cũ.
class _EntryFrame extends StatelessWidget {
  const _EntryFrame({
    required this.margin,
    required this.child,
    this.selected = false,
  });

  final EdgeInsets margin;
  final Widget child;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!GlassStyle.of(context).on) {
      return ClippedCard(
        margin: margin,
        color: selected ? scheme.primaryContainer : null,
        child: child,
      );
    }
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Padding(
      padding: margin,
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ListTileTheme.merge(
          textColor: fg,
          iconColor: fg,
          titleTextStyle: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(fontWeight: FontWeight.w600, color: fg),
          child: child,
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.onTap,
    this.showTab = false,
  });

  final SettingsEntry entry;
  final bool showTab;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _EntryFrame(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(entry.icon),
          title:
              Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: showTab ? Text(entry.tab.label) : null,
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );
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






/// Mục Cẩm nang / Công thức trong Cài đặt › Vườn: mở trang và chọn có hiện nút
/// trên thanh công cụ hay không.
class ToolPageSection extends ConsumerWidget {
  const ToolPageSection(this.tool, this.hint, {super.key});

  final ShellTool tool;
  final String hint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = ref.watch(
        appSettingsProvider.select((s) => s.shownTools.contains(tool.name)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hint.tr,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Hiện trên thanh công cụ'.tr),
          value: shown,
          onChanged: (v) =>
              ref.read(appSettingsProvider.notifier).setToolShown(tool.name, v),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => openToolPage(context, tool),
            icon: Icon(tool.icon),
            label: Text('Mở {0}'.trf([tool.label])),
          ),
        ),
      ],
    );
  }
}
