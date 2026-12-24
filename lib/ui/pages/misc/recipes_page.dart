import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../core/format/vn_text.dart';
import '../../../data/local/app_database.dart';
import '../../../data/repositories/recipe_repository.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/models/stock_item.dart';
import '../../../state/data_providers.dart';
import '../../../state/db_providers.dart';
import '../../details/detail_parts.dart';
import '../../forms/form_kit.dart';
import '../../forms/recipe_actions.dart';
import '../../forms/recipe_form.dart';
import '../../widgets/common.dart';
import '../../shell/shell_tools.dart' show ToolPopupScope;
import '../../widgets/glass.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';
import '../../widgets/app_backdrop.dart';

/// Công thức pha: danh sách theo loại + gợi ý từ lịch sử ca + chi tiết.
/// Màn rộng (≥ 900 px): danh sách bên trái, chi tiết bên phải.
class RecipesPage extends ConsumerStatefulWidget {
  const RecipesPage({super.key});

  @override
  ConsumerState<RecipesPage> createState() => _RecipesPageState();
}

class _RecipesPageState extends ConsumerState<RecipesPage> {
  String _q = '';
  String? _selected;

  Future<void> _add() async {
    final id = await addRecipe(context, ref);
    if (id != null && mounted) _open(id);
  }

  void _open(String id, {bool wide = false}) {
    if (wide) {
      setState(() => _selected = id);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => AppBackdrop(child: _RecipeDetailPage(recipeId: id)),
    ));
  }

  /// Thanh dưới giữa màn hình: Home + ô tìm kiếm (giống Cài đặt).
  Widget _searchBar(BuildContext context) {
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
                child: Row(children: [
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
                        onChanged: (v) => setState(() => _q = v),
                        textAlignVertical: TextAlignVertical.center,
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 14),
                          hintText: 'Tìm công thức, phân thuốc…'.tr,
                          prefixIcon: const Icon(Icons.search_rounded),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final recipes = ref.watch(recipesStreamProvider).value ?? const [];
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final selected =
        recipes.where((r) => r.id == _selected).firstOrNull;
    final list = _RecipeList(
      recipes: recipes,
      query: _q,
      selectedId: wide ? selected?.id : null,
      onQuery: (v) => setState(() => _q = v),
      showSearch: false,
      onOpen: (id) => _open(id, wide: wide),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text('Công thức pha'.tr),
        actions: [
          IconButton(
            tooltip: 'Thêm công thức'.tr,
            onPressed: _add,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: wide
          ? Column(children: [
              Expanded(child: Row(
              children: [
                SizedBox(
                    width: MediaQuery.sizeOf(context).width >= 1000 ? 400 : 300,
                    child: list),
                const VerticalDivider(width: 1),
                Expanded(
                  child: selected == null
                      ? EmptyHint('Chọn một công thức để xem chi tiết.'.tr,
                          icon: Icons.science_outlined)
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 16, 24, 96),
                          child: RecipeDetail(
                            key: ValueKey(selected.id),
                            recipeId: selected.id,
                            onClose: () => setState(() => _selected = null),
                          ),
                        ),
                ),
              ],
            )),
              _searchBar(context),
            ])
          : Column(children: [
              Expanded(child: list),
              _searchBar(context),
            ]),
    );
  }
}

class _RecipeList extends ConsumerWidget {
  const _RecipeList({
    required this.recipes,
    required this.query,
    required this.selectedId,
    required this.onQuery,
    required this.onOpen,
    required this.showSearch,
  });

  final bool showSearch;

  final List<RecipeRow> recipes;
  final String query;
  final String? selectedId;
  final ValueChanged<String> onQuery;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(recipeSuggestionsProvider).value ?? const [];
    final items = {for (final i in ref.watch(stockItemsProvider)) i.id: i};
    bool match(RecipeRow r) {
      if (query.trim().isEmpty) return true;
      final names = [
        for (final l in RecipeLine.listFrom(r.lines)) items[l.itemId]?.name,
      ].whereType<String>().join(' ');
      return VnText.contains('${r.name} $names ${r.kind.label}', query);
    }

    final shown = recipes.where(match).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 14, 96),
      children: [
        if (showSearch)
          TextField(
            onChanged: onQuery,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Tìm công thức, phân thuốc…'.tr,
              isDense: true,
            ),
          ),
        if (suggestions.isNotEmpty && query.trim().isEmpty) ...[
          GroupHeader('Gợi ý từ lịch sử ca'.tr),
          for (final s in suggestions)
            _SuggestionCard(suggestion: s, items: items, onSaved: onOpen),
        ],
        if (recipes.isEmpty && suggestions.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: EmptyHint(
              'Chưa có công thức.\nBấm + để thêm, hoặc dùng cùng một tổ hợp phân thuốc từ 2 ca để được gợi ý.'.tr,
              icon: Icons.science_outlined,
            ),
          )
        else if (shown.isEmpty && recipes.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: EmptyHint('Không có công thức phù hợp.'.tr),
          ),
        for (final k in RecipeKind.values) ...[
          if (shown.any((r) => r.kind == k)) ...[
            GroupHeader(k.label),
            for (final r in shown.where((r) => r.kind == k))
              _RecipeTile(
                recipe: r,
                items: items,
                selected: r.id == selectedId,
                onTap: () => onOpen(r.id),
              ),
          ],
        ],
      ],
    );
  }
}

class _RecipeTile extends StatelessWidget {
  const _RecipeTile({
    required this.recipe,
    required this.items,
    required this.selected,
    required this.onTap,
  });

  final RecipeRow recipe;
  final Map<String, StockItem> items;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lines = RecipeLine.listFrom(recipe.lines);
    final names = [for (final l in lines) items[l.itemId]?.name ?? '?'];
    final sub = [
      names.take(3).join(' → ') + (names.length > 3 ? ' …' : ''),
      if (recipe.stage != null) recipe.stage!.label,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      margin: const EdgeInsets.only(top: 6),
      color: selected ? Theme.of(context).colorScheme.primaryContainer : null,
      child: ListTile(
        title: Text(recipe.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Text('{0} loại'.trf([lines.length])),
        onTap: onTap,
      ),
    );
  }
}

class _SuggestionCard extends ConsumerWidget {
  const _SuggestionCard({
    required this.suggestion,
    required this.items,
    required this.onSaved,
  });

  final RecipeSuggestion suggestion;
  final Map<String, StockItem> items;

  /// Lưu xong thì mở luôn chi tiết công thức vừa tạo.
  final ValueChanged<String> onSaved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final names = [
      for (final i in suggestion.items) items[i.itemId]?.name ?? '?',
    ];
    return Card(
      margin: const EdgeInsets.only(top: 6),
      color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.5),
      child: ListTile(
        leading: Icon(Icons.lightbulb_outline_rounded,
            color: theme.colorScheme.tertiary),
        title: Text(suggestion.name,
            maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'Dùng {0} ca · {1}'.trf([suggestion.count, names.join(' → ')]),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: FilledButton.tonal(
          onPressed: () async {
            final id = await saveSuggestionAsRecipe(context, ref, suggestion);
            if (id != null) onSaved(id);
          },
          child: Text('Lưu'.tr),
        ),
      ),
    );
  }
}

class _RecipeDetailPage extends StatelessWidget {
  const _RecipeDetailPage({required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Công thức'.tr)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: RecipeDetail(
          recipeId: recipeId,
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}

/// Chi tiết công thức: các bước pha theo thứ tự + thao tác.
class RecipeDetail extends ConsumerWidget {
  const RecipeDetail({super.key, required this.recipeId, required this.onClose});

  final String recipeId;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref
        .watch(recipesStreamProvider)
        .value
        ?.where((x) => x.id == recipeId)
        .firstOrNull;
    if (r == null) return DetailMissing('Công thức này đã bị xóa.'.tr);
    final theme = Theme.of(context);
    final items = {for (final i in ref.watch(stockItemsProvider)) i.id: i};
    final lines = RecipeLine.listFrom(r.lines);
    var cost = 0.0;
    var unknownCost = false;
    for (final l in lines) {
      final it = items[l.itemId];
      if (it == null || it.avgPrice <= 0) {
        unknownCost = true;
      } else {
        cost += l.qty * it.avgPrice;
      }
    }
    final repo = ref.read(recipeRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                r.name,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 8),
            StatusChip(label: r.kind.label, color: theme.colorScheme.primary),
          ],
        ),
        if (r.stage != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Giai đoạn: {0}'.trf([r.stage!.label]),
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 12),
        DetailStats([
          ('Số loại'.tr, '${lines.length}', null),
          ('Nước'.tr, r.waterL == null ? '—' : '{0} lít'.trf([qtyText(r.waterL)]), null),
          (
            'Giá vốn'.tr,
            lines.isEmpty
                ? '—'
                : '${unknownCost ? '≥ ' : ''}${VnFormat.moneyCompact(cost.round())}',
            null
          ),
        ]),
        DetailHeader('Thứ tự pha'.tr),
        if (lines.isEmpty)
          DetailNote('Công thức chưa có phân thuốc.'.tr)
        else
          for (var i = 0; i < lines.length; i++)
            DetailRow(
              title: '${i + 1}. ${items[lines[i].itemId]?.name ?? 'Mặt hàng đã xóa'}',
              subtitle: items[lines[i].itemId] == null
                  ? 'Không còn trong kho'.tr
                  : 'Còn {0} {1}'.trf([VnFormat.number(items[lines[i].itemId]!.quantity), items[lines[i].itemId]!.unit]),
              trailing:
                  '${qtyText(lines[i].qty)} ${items[lines[i].itemId]?.unit ?? ''}'
                      .trim(),
            ),
        if (r.method != null) ...[
          DetailHeader('Cách pha'.tr),
          DetailNote(r.method!),
        ],
        if (r.note != null) ...[
          DetailHeader('Ghi chú'.tr),
          DetailNote(r.note!),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                final id = await showRecipeForm(
                  context,
                  recipeId: r.id,
                  initial: RecipeFields.fromRow(r),
                );
                if (id != null) {
                  showToast(messenger, 'Đã lưu "{0}"'.trf([r.name]));
                }
              },
              icon: const Icon(Icons.edit_outlined),
              label: Text('Sửa'.tr),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                await repo.duplicate(r.id);
                showToast(messenger, 'Đã nhân bản "{0}"'.trf([r.name]));
              },
              icon: const Icon(Icons.copy_all_rounded),
              label: Text('Nhân bản'.tr),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error),
              onPressed: () async {
                final ok = await showAppDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('Xóa "{0}"?'.trf([r.name])),
                    content: Text(
                        'Các ca đã dùng công thức này không bị ảnh hưởng. Không hoàn tác được.'.tr),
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
                await repo.delete(r.id);
                onClose();
                showToast(messenger, 'Đã xóa "{0}"'.trf([r.name]));
              },
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text('Xóa'.tr),
            ),
          ],
        ),
      ],
    );
  }
}


