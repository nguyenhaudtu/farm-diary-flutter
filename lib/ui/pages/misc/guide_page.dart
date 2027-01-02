import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repositories/guide_repository.dart';
import '../../../domain/models/farm_enums.dart';
import '../../../domain/services/guide_rules.dart';
import '../../../domain/services/today_rules.dart';
import '../../../state/app_lock.dart';
import '../../../state/db_providers.dart';
import '../../../state/sync_state.dart';
import '../../../state/today_data.dart';
import '../../forms/form_kit.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/glass.dart';
import '../../widgets/choice.dart';

/// Cẩm nang theo giai đoạn: việc nên làm từng giai đoạn / từng mốc ngày sau
/// làm bông hoặc xổ nhụy. Nạp mẫu lần đầu; mọi mục sửa / xóa / thêm được.
class GuidePage extends ConsumerStatefulWidget {
  const GuidePage({super.key});

  @override
  ConsumerState<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends ConsumerState<GuidePage> {
  GrowthStage? _picked;
  @override
  void initState() {
    super.initState();
    unawaited(_seed());
  }

  /// Đã kết nối Sheet: tải về trước, Sheet đã có cẩm nang thì không nạp mẫu.
  Future<void> _seed() async {
    if (ref.read(appLockProvider).locked) return;
    final guides = ref.read(guideRepositoryProvider);
    final sync = ref.read(syncServiceProvider.notifier);
    if (await guides.isEmpty() && (await sync.config()).ready) {
      if (!(await sync.syncNow()).ok) return;
    }
    await guides.seedIfEmpty();
  }

  Future<void> _edit({GuideEntry? entry, GrowthStage? stage}) async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showFormSheet<bool>(
      context,
      title: entry == null ? 'Thêm mục cẩm nang'.tr : 'Sửa mục cẩm nang'.tr,
      builder: (_) => _GuideForm(entry: entry, stage: stage),
    );
    if (saved == true) showToast(messenger, 'Đã lưu mục cẩm nang'.tr);
  }

  Future<void> _delete(GuideEntry e) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirmDelete(context, 'Xóa "{0}"?'.trf([e.task]))) return;
    await ref.read(guideRepositoryProvider).delete(e.id, e.task);
    showToast(messenger, 'Đã xóa mục cẩm nang'.tr);
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(guideStreamProvider).value ?? const [];
    final cycle = ref.watch(cycleStatusProvider).value;
    final current = ref.watch(currentStageProvider).value;
    final theme = Theme.of(context);
    final due = [
      for (final e in entries)
        if (GuideRules.dueSoon(e, cycle)) e,
    ]..sort(GuideRules.compare);

    return Scaffold(
      appBar: AppBar(
        title: Text('Cẩm nang'.tr),
        actions: [
          IconButton(
            tooltip: 'Thêm mục'.tr,
            onPressed: () => _edit(stage: current),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: LayoutBuilder(builder: (context, c) {
        final now = _NowCard(
          stage: current,
          cycle: cycle,
          due: due,
          cycleDay: (e) => GuideRules.activeNow(e, cycle),
        );
        _StageCard card(GrowthStage s) => _StageCard(
              stage: s,
              isCurrent: s == current,
              entries: [
                for (final e in entries)
                  if (e.stage == s) e,
              ]..sort(GuideRules.compare),
              cycle: cycle,
              onAdd: () => _edit(stage: s),
              onEdit: (e) => _edit(entry: e),
              onDelete: _delete,
            );
        final note = Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            'Nội dung mẫu mang tính gợi ý chung; hãy sửa theo kinh nghiệm và chương trình chăm sóc của vườn.'.tr,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        );
        // Màn rộng: trái = Hôm nay + danh sách giai đoạn, phải = chi tiết giai đoạn.
        if (c.maxWidth >= 640) {
          final sel = _picked ?? current ?? GrowthStage.values.first;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: c.maxWidth >= 1000 ? 400 : 300,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 14, 24),
                  children: [
                    now,
                    const SizedBox(height: 8),
                    for (final s in GrowthStage.values)
                      Card(
                        margin: const EdgeInsets.only(top: 6),
                        color:
                            s == sel ? theme.colorScheme.primaryContainer : null,
                        child: ListTile(
                          title: Text(s.label),
                          subtitle: Text(
                              '{0} mục{1}'.trf([entries.where((e) => e.stage == s).length, s == current ? ' · đang diễn ra' : ''])),
                          onTap: () => setState(() => _picked = s),
                        ),
                      ),
                    note,
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 24, 32),
                  children: [card(sel)],
                ),
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            now,
            const SizedBox(height: 4),
            for (final s in GrowthStage.values) card(s),
            note,
          ],
        );
      }),
    );
  }
}
/// Khối "Hôm nay": giai đoạn + mốc ngày + việc đang / sắp đến hạn trong 7 ngày.
class _NowCard extends StatelessWidget {
  const _NowCard({
    required this.stage,
    required this.cycle,
    required this.due,
    required this.cycleDay,
  });

  final GrowthStage? stage;
  final CycleStatus? cycle;
  final List<GuideEntry> due;
  final bool Function(GuideEntry) cycleDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final parts = <String>[
      if (stage != null) stage!.label,
      if (cycle?.daysSinceBloom != null) 'Làm bông ngày {0}'.trf([cycle!.daysSinceBloom]),
      if (cycle?.fruitAge != null) 'tuổi trái {0} ngày'.trf([cycle!.fruitAge]),
    ];
    return Card(
      margin: const EdgeInsets.only(top: 8),
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hôm nay'.tr,
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: scheme.onPrimaryContainer)),
            const SizedBox(height: 4),
            Text(
              parts.isEmpty ? 'Chưa có chu kỳ ra hoa'.tr : parts.join(' · '),
              style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 8),
            if (due.isEmpty)
              Text(
                cycle == null
                    ? 'Khai báo ngày làm bông / xổ nhụy ở Cài đặt › Cài đặt vườn để nhận việc theo ngày.'.tr
                    : 'Chưa có việc nào đến hạn trong 7 ngày tới.'.tr,
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onPrimaryContainer),
              )
            else
              for (final e in due)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        cycleDay(e)
                            ? Icons.play_circle_outline_rounded
                            : Icons.schedule_rounded,
                        size: 18,
                        color: scheme.onPrimaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${e.task} · ${cycleDay(e) ? 'đang diễn ra' : 'sắp tới'}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.stage,
    required this.isCurrent,
    required this.entries,
    required this.cycle,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final GrowthStage stage;
  final bool isCurrent;
  final List<GuideEntry> entries;
  final CycleStatus? cycle;
  final VoidCallback onAdd;
  final ValueChanged<GuideEntry> onEdit;
  final ValueChanged<GuideEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ClippedCard(
      margin: const EdgeInsets.only(top: 12),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey('guide-${stage.code}'),
          initiallyExpanded: isCurrent,
          title: Row(
            children: [
              Flexible(
                child: Text('${stage.label} (${entries.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              if (isCurrent) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text('Hiện tại'.tr,
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: scheme.onPrimary)),
                ),
              ],
            ],
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Chưa có mục nào.'.tr,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant)),
              ),
            for (final e in entries)
              _EntryTile(
                entry: e,
                active: GuideRules.activeNow(e, cycle),
                onEdit: () => onEdit(e),
                onDelete: () => onDelete(e),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: Text('Thêm mục'.tr),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({
    required this.entry,
    required this.active,
    required this.onEdit,
    required this.onDelete,
  });

  final GuideEntry entry;
  final bool active;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.task,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    GuideRules.windowLabel(entry) + (active ? ' · đang diễn ra'.tr : ''),
                    style: theme.textTheme.labelMedium?.copyWith(
                        color: active ? scheme.primary : scheme.onSurfaceVariant,
                        fontWeight: active ? FontWeight.w700 : null),
                  ),
                  if (entry.suggestion.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(entry.suggestion, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Xóa'.tr,
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideForm extends ConsumerStatefulWidget {
  const _GuideForm({this.entry, this.stage});

  final GuideEntry? entry;
  final GrowthStage? stage;

  @override
  ConsumerState<_GuideForm> createState() => _GuideFormState();
}

class _GuideFormState extends ConsumerState<_GuideForm> {
  late GrowthStage _stage =
      widget.entry?.stage ?? widget.stage ?? GrowthStage.phucHoi;
  late GuideAnchor? _anchor = widget.entry?.anchor;
  late final _task = TextEditingController(text: widget.entry?.task);
  late final _hint = TextEditingController(text: widget.entry?.suggestion);
  late final _from =
      TextEditingController(text: widget.entry?.fromDay?.toString() ?? '');
  late final _to =
      TextEditingController(text: widget.entry?.toDay?.toString() ?? '');
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _task.dispose();
    _hint.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final task = _task.text.trim();
    if (task.isEmpty) {
      setState(() => _error = 'Nhập tên việc.'.tr);
      return;
    }
    final from = int.tryParse(_from.text.trim());
    final to = int.tryParse(_to.text.trim());
    if (_anchor != null && from == null && to == null) {
      setState(() => _error = 'Nhập ngày bắt đầu hoặc kết thúc (hoặc chọn "Cả giai đoạn").'.tr);
      return;
    }
    if (from != null && to != null && to < from) {
      setState(() => _error = 'Ngày kết thúc phải từ ngày bắt đầu trở đi.'.tr);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final f = GuideFields(
      stage: _stage,
      anchor: _anchor,
      fromDay: from,
      toDay: to,
      task: task,
      suggestion: _hint.text,
    );
    final repo = ref.read(guideRepositoryProvider);
    if (widget.entry == null) {
      await repo.create(f);
    } else {
      await repo.update(widget.entry!.id, f);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return FormBody(
      onSave: _save,
      saving: _saving,
      error: _error,
      children: [
        Text('Giai đoạn'.tr),
        const SizedBox(height: 6),
        ChipGroup(children: [
            for (final s in GrowthStage.values)
              ChoiceChip(
                label: Text(s.label),
                selected: _stage == s,
                onSelected: (_) => setState(() => _stage = s),
              ),
          ],
        ),
        formGap,
        TextField(
          controller: _task,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'Việc cần làm'.tr),
        ),
        formGap,
        Text('Tính ngày từ'.tr),
        const SizedBox(height: 6),
        ChipGroup(children: [
            ChoiceChip(
              label: Text('Cả giai đoạn'.tr),
              selected: _anchor == null,
              onSelected: (_) => setState(() => _anchor = null),
            ),
            for (final a in GuideAnchor.values)
              ChoiceChip(
                label: Text(a.label),
                selected: _anchor == a,
                onSelected: (_) => setState(() => _anchor = a),
              ),
          ],
        ),
        if (_anchor != null) ...[
          formGap,
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _from,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'Từ ngày'.tr),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _to,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'Đến ngày'.tr),
                ),
              ),
            ],
          ),
        ],
        formGap,
        TextField(
          controller: _hint,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'Gợi ý / ghi chú'.tr),
        ),
      ],
    );
  }
}


