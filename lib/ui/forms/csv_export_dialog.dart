import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/services/csv_export.dart';
import '../../domain/services/day.dart';
import '../../domain/services/money_rules.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/money_period.dart';
import '../../state/recap_state.dart';
import '../../state/settings/app_settings.dart';
import 'form_kit.dart';
import '../../core/i18n/i18n.dart';

/// Nơi nhận tệp CSV đã dựng (mặc định: chia sẻ qua hệ điều hành).
/// Test override bằng hàm ghi nhớ nội dung.
typedef CsvSink = Future<void> Function(String fileName, String content);

final csvSinkProvider = Provider<CsvSink>((ref) => _shareCsv);

Future<void> _shareCsv(String fileName, String content) async {
  final bytes = utf8.encode(content);
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'text/csv', name: fileName)],
    fileNameOverrides: [fileName],
    subject: fileName,
  ));
}

const _prefKey = 'ui.csv.sections';

/// Chọn các mục cần xuất (nhớ lần chọn cuối) rồi xuất / chia sẻ CSV.
Future<void> showCsvExportDialog(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final picked = await showFormSheet<Set<CsvSection>>(
    context,
    title: 'Xuất thống kê (CSV)'.tr,
    builder: (_) => const _CsvPicker(),
  );
  if (picked == null || picked.isEmpty) return;
  try {
    final n = await exportCsv(ref, picked);
    showToast(messenger, 'Đã xuất {0} tệp CSV'.trf([n]));
  } on Object catch (e) {
    showToast(messenger, 'Không xuất được: {0}'.trf([e]));
  }
}

/// Dựng và gửi từng mục; trả về số tệp.
Future<int> exportCsv(WidgetRef ref, Set<CsvSection> sections) async {
  final sink = ref.read(csvSinkProvider);
  final now = DateTime.now();
  var n = 0;
  for (final s in CsvSection.values) {
    if (!sections.contains(s)) continue;
    final content = switch (s) {
      CsvSection.totals => _totals(ref, now),
      CsvSection.season => _season(ref, now),
      CsvSection.shifts => Csv.shiftsAndLabor(
          shifts: ref.read(shiftsProvider), labor: ref.read(laborProvider)),
      CsvSection.stock => Csv.stock(ref.read(stockItemsProvider)),
    };
    await sink(Csv.fileName(s, now), content);
    n++;
  }
  return n;
}

String _totals(WidgetRef ref, DateTime now) {
  final span = ref.read(moneySpanProvider);
  final facts = ref.read(costFactsProvider);
  final expenses = ref.read(expensesProvider);
  return Csv.totals(
    span: span,
    cost: CostStats.of(facts: facts, expenses: expenses, span: span),
    months: CostStats.last12(facts: facts, expenses: expenses, now: now),
    trees: ref.read(totalTreesProvider).value ?? 0,
  );
}

String _season(WidgetRef ref, DateTime now) {
  final seasons = ref.read(moneySeasonsProvider);
  // Kỳ đang là Vụ: vụ đó; không thì vụ mới nhất.
  final season = ref.read(moneySeasonPickedProvider) ?? seasons.firstOrNull;
  final span = season == null
      ? DateSpan(DateTime(2000), Day.add(now, 3650), 'Tất cả'.tr)
      : DateSpan(season.start, season.end ?? Day.add(now, 3650), season.name);
  final batches = [
    for (final b in ref.read(harvestProvider))
      if (b.seasonId == season?.id) b,
  ]..sort((a, b) => a.batchNo.compareTo(b.batchNo));
  final cost = CostStats.of(
    facts: ref.read(costFactsProvider),
    expenses: ref.read(expensesProvider),
    span: span,
  );
  return Csv.season(
    name: season?.name ?? 'Chưa có vụ'.tr,
    summary: SeasonSummary.of(batches, cost),
  );
}

class _CsvPicker extends ConsumerStatefulWidget {
  const _CsvPicker();

  @override
  ConsumerState<_CsvPicker> createState() => _CsvPickerState();
}

class _CsvPickerState extends ConsumerState<_CsvPicker> {
  late final Set<CsvSection> _on;

  @override
  void initState() {
    super.initState();
    final saved =
        ref.read(sharedPreferencesProvider).getStringList(_prefKey);
    _on = saved == null
        ? {CsvSection.totals}
        : {
            for (final s in CsvSection.values)
              if (saved.contains(s.name)) s,
          };
  }

  @override
  Widget build(BuildContext context) {
    return FormBody(
      saveLabel: 'Xuất'.tr,
      onSave: _on.isEmpty
          ? null
          : () async {
              await ref
                  .read(sharedPreferencesProvider)
                  .setStringList(_prefKey, [for (final s in _on) s.name]);
              if (context.mounted) Navigator.of(context).pop({..._on});
            },
      children: [
        for (final s in CsvSection.values)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _on.contains(s),
            title: Text(s.label),
            onChanged: (v) => setState(() {
              v == true ? _on.add(s) : _on.remove(s);
            }),
          ),
      ],
    );
  }
}
