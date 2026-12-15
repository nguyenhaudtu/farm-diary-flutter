import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/money_input_formatter.dart';
import '../../core/format/vn_format.dart';
import '../../core/theme/app_colors.dart';
import '../../data/repositories/money_repository.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/models/money_entry.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import 'form_kit.dart';
import '../../core/i18n/i18n.dart';

// ======================================================= Chi phí khác

/// Thêm / sửa một khoản chi phí khác. Trả về true nếu đã lưu hoặc xóa.
Future<bool> showExpenseForm(
  BuildContext context,
  WidgetRef ref, {
  ExpenseEntry? entry,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final r = await showFormSheet<String>(
    context,
    title: entry == null ? 'Thêm chi phí'.tr : 'Sửa chi phí'.tr,
    builder: (_) => _ExpenseForm(entry: entry),
  );
  if (r == null) return false;
  showToast(messenger, r);
  return true;
}

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm({this.entry});

  final ExpenseEntry? entry;

  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm> {
  late ExpenseCategory _cat;
  late DateTime _date;
  late final TextEditingController _amount;
  late final TextEditingController _name;
  late final TextEditingController _note;
  String? _error;
  bool _saving = false;

  static final _cats = [
    for (final c in ExpenseCategory.values)
      if (c != ExpenseCategory.xangDauCu) c,
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.entry;
    _cat = e == null
        ? ExpenseCategory.dien
        : byCode(ExpenseCategory.values, e.categoryCode);
    _date = e?.date ?? DateTime.now();
    _amount = TextEditingController(
        text: e == null ? '' : VnFormat.number(e.amount));
    _name = TextEditingController(text: e?.name ?? '');
    _note = TextEditingController(text: e?.note ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  ExpenseInput _input() => ExpenseInput(
        date: _date,
        category: _cat,
        amount: VnFormat.parseMoney(_amount.text) ?? 0,
        name: _name.text,
        note: _note.text,
      );

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(moneyRepositoryProvider);
    try {
      if (widget.entry == null) {
        await repo.addExpense(_input());
      } else {
        await repo.updateExpense(widget.entry!.id, _input());
      }
      if (mounted) {
        Navigator.of(context)
            .pop(widget.entry == null ? 'Đã thêm chi phí'.tr : 'Đã lưu chi phí'.tr);
      }
    } on MoneyException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  Future<void> _delete() async {
    if (!await confirmDelete(context, 'Xóa khoản chi này?'.tr)) return;
    await ref.read(moneyRepositoryProvider).deleteExpense(widget.entry!.id);
    if (mounted) Navigator.of(context).pop('Đã xóa chi phí'.tr);
  }

  @override
  Widget build(BuildContext context) {
    // Gợi ý tên từ các khoản trước cùng loại.
    final names = {
      for (final e in ref.watch(expensesProvider))
        if (e.categoryCode == _cat.code && e.name.isNotEmpty) e.name,
    }.take(6).toList();
    return FormBody(
      saving: _saving,
      error: _error,
      onSave: _save,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final c in _cats)
              ChoiceChip(
                label: Text(c.label),
                selected: _cat == c,
                onSelected: (_) => setState(() => _cat = c),
              ),
          ],
        ),
        formGap,
        TextField(
          controller: _amount,
          autofocus: widget.entry == null,
          keyboardType: TextInputType.number,
          inputFormatters: const [MoneyInputFormatter()],
          decoration: InputDecoration(labelText: 'Số tiền'.tr, suffixText: 'đ'.tr),
        ),
        formGap,
        DateField(
          label: 'Ngày'.tr,
          value: _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        formGap,
        TextField(
          controller: _name,
          decoration: InputDecoration(labelText: 'Nội dung (tùy chọn)'.tr),
        ),
        SuggestChips(values: names, onPick: (v) => setState(() => _name.text = v)),
        formGap,
        TextField(
          controller: _note,
          decoration: InputDecoration(labelText: 'Ghi chú'.tr),
        ),
        if (widget.entry != null) ...[
          formGap,
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text('Xóa khoản này'.tr),
              style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ],
    );
  }
}

// ============================================================ Trả công

/// Trả công cho [worker] (null = chọn trong form), hoặc sửa phiếu [payment].
Future<bool> showPayForm(
  BuildContext context,
  WidgetRef ref, {
  String? worker,
  PaymentEntry? payment,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final r = await showFormSheet<String>(
    context,
    title: payment == null ? 'Trả tiền công'.tr : 'Sửa phiếu trả'.tr,
    builder: (_) => _PayForm(worker: worker ?? payment?.worker, payment: payment),
  );
  if (r == null) return false;
  showToast(messenger, r);
  return true;
}

class _PayForm extends ConsumerStatefulWidget {
  const _PayForm({this.worker, this.payment});

  final String? worker;
  final PaymentEntry? payment;

  @override
  ConsumerState<_PayForm> createState() => _PayFormState();
}

class _PayFormState extends ConsumerState<_PayForm> {
  String? _worker;
  final Set<String> _picked = {};
  late DateTime _date;
  late final TextEditingController _debt;
  late final TextEditingController _note;
  bool _init = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.payment;
    _worker = widget.worker;
    _date = p?.date ?? DateTime.now();
    _debt = TextEditingController(
        text: p == null || p.debt == 0 ? '' : VnFormat.number(p.debt));
    _note = TextEditingController(text: p?.note ?? '');
    if (p != null) {
      _picked.addAll(p.laborIds);
      _init = true;
    }
  }

  @override
  void dispose() {
    _debt.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Công có thể tích: chưa trả (+ đang thuộc phiếu này khi sửa).
  List<LaborEntry> _available(List<LaborEntry> all) => [
        for (final l in all)
          if (l.worker == _worker &&
              (l.paidBy == null || l.paidBy == widget.payment?.id))
            l,
      ]..sort((a, b) => a.date.compareTo(b.date));

  int get _debtValue => VnFormat.parseMoney(_debt.text) ?? 0;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(moneyRepositoryProvider);
    try {
      if (widget.payment == null) {
        await repo.pay(
          worker: _worker!,
          date: _date,
          laborIds: _picked.toList(),
          debt: _debtValue,
          note: _note.text,
        );
      } else {
        await repo.updatePayment(
          widget.payment!.id,
          date: _date,
          laborIds: _picked.toList(),
          debt: _debtValue,
          note: _note.text,
        );
      }
      if (mounted) {
        Navigator.of(context).pop(
            widget.payment == null ? 'Đã trả công {0}'.trf([_worker]) : 'Đã lưu phiếu trả'.tr);
      }
    } on MoneyException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  Future<void> _delete() async {
    if (!await confirmDelete(context, 'Xóa phiếu trả công này?'.tr,
        body: 'Các công đã trả sẽ trở lại chưa trả. Không hoàn tác được.'.tr)) {
      return;
    }
    await ref.read(moneyRepositoryProvider).deletePayment(widget.payment!.id);
    if (mounted) Navigator.of(context).pop('Đã xóa phiếu trả'.tr);
  }

  @override
  Widget build(BuildContext context) {
    final labor = ref.watch(laborProvider);
    final theme = Theme.of(context);
    final workers = ({for (final l in labor) l.worker}.toList()..sort());
    final list = _worker == null ? <LaborEntry>[] : _available(labor);
    final sum = list
        .where((l) => _picked.contains(l.id))
        .fold<int>(0, (s, l) => s + l.amount);
    final total = sum + _debtValue;
    // Lần đầu mở không chọn sẵn gì; "Chọn tất cả" do người dùng bấm.
    if (!_init) _init = true;

    return FormBody(
      saving: _saving,
      error: _error,
      saveLabel: total > 0 ? 'Trả {0}'.trf([VnFormat.moneyCompact(total)]) : 'Trả'.tr,
      onSave: _worker == null ? null : _save,
      children: [
        if (widget.payment == null && widget.worker == null) ...[
          Text('Người nhận'.tr, style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          if (workers.isEmpty)
            Text('Chưa có người làm nào có công.'.tr)
          else
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final w in workers)
                  ChoiceChip(
                    label: Text(w),
                    selected: _worker == w,
                    onSelected: (_) => setState(() {
                      _worker = w;
                      _picked.clear();
                    }),
                  ),
              ],
            ),
          formGap,
        ] else ...[
          Text(_worker ?? '',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          formGap,
        ],
        if (_worker != null) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  list.isEmpty
                      ? 'Không còn ngày công chưa trả'.tr
                      : 'Ngày công chưa trả ({0})'.trf([list.length]),
                  style: theme.textTheme.labelLarge,
                ),
              ),
              if (list.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    if (_picked.length == list.length) {
                      _picked.clear();
                    } else {
                      _picked
                        ..clear()
                        ..addAll(list.map((l) => l.id));
                    }
                  }),
                  child: Text(_picked.length == list.length
                      ? 'Bỏ chọn tất cả'.tr
                      : 'Chọn tất cả'.tr),
                ),
            ],
          ),
          for (final l in list)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _picked.contains(l.id),
              onChanged: (v) => setState(() {
                v == true ? _picked.add(l.id) : _picked.remove(l.id);
              }),
              title: Text(
                '${VnFormat.date(l.date)} · ${l.work}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              secondary: Text(VnFormat.moneyCompact(l.amount),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          formGap,
          TextField(
            controller: _debt,
            keyboardType: TextInputType.number,
            inputFormatters: const [MoneyInputFormatter()],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Trả nợ riêng (tùy chọn)'.tr,
              suffixText: 'đ'.tr,
              helperText: 'Không trừ vào công phát sinh trong kỳ'.tr,
            ),
          ),
          formGap,
          DateField(
            label: 'Ngày trả'.tr,
            value: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
          formGap,
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: 'Ghi chú'.tr),
          ),
          formGap,
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(child: Text('Tổng trả'.tr)),
                Text(VnFormat.money(total),
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: context.appColors.moneyOut)),
              ],
            ),
          ),
        ],
        if (widget.payment != null) ...[
          formGap,
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text('Xóa phiếu (công mở lại thành chưa trả)'.tr),
              style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error),
            ),
          ),
        ],
      ],
    );
  }
}

// ========================================================== Thu hoạch

/// Ghi nhận / sửa một đợt thu hoạch của vụ [seasonId].
Future<bool> showHarvestForm(
  BuildContext context,
  WidgetRef ref, {
  required String? seasonId,
  HarvestBatchView? batch,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final r = await showFormSheet<String>(
    context,
    title: batch == null ? 'Ghi nhận đợt thu hoạch'.tr : 'Sửa đợt {0}'.trf([batch.batchNo]),
    builder: (_) => _HarvestForm(seasonId: seasonId, batch: batch),
  );
  if (r == null) return false;
  showToast(messenger, r);
  return true;
}

class _HarvestForm extends ConsumerStatefulWidget {
  const _HarvestForm({required this.seasonId, this.batch});

  final String? seasonId;
  final HarvestBatchView? batch;

  @override
  ConsumerState<_HarvestForm> createState() => _HarvestFormState();
}

class _HarvestFormState extends ConsumerState<_HarvestForm> {
  late DateTime _date;
  String? _cycleId;
  late final TextEditingController _note;
  final Map<HarvestGrade, TextEditingController> _kg = {};
  final Map<HarvestGrade, TextEditingController> _price = {};
  int _no = 1;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final b = widget.batch;
    _date = b?.date ?? DateTime.now();
    _cycleId = b?.cycleId;
    _note = TextEditingController(text: b?.note ?? '');
    // Đơn giá nhớ từ đợt gần nhất có hạng đó.
    final last = <HarvestGrade, int>{};
    for (final x in ref.read(harvestProvider).reversed) {
      for (final g in x.grades) {
        last[g.grade] = g.pricePerKg;
      }
    }
    for (final g in HarvestGrade.values) {
      final line = b?.grades.where((l) => l.grade == g).firstOrNull;
      _kg[g] = TextEditingController(text: line == null ? '' : qtyText(line.kg));
      final p = line?.pricePerKg ?? last[g];
      _price[g] = TextEditingController(
          text: p == null || p == 0 ? '' : VnFormat.number(p));
    }
    _no = b?.batchNo ?? 1;
    if (b == null) {
      ref
          .read(moneyRepositoryProvider)
          .nextBatchNo(widget.seasonId)
          .then((n) {
        if (mounted) setState(() => _no = n);
      });
    }
  }

  @override
  void dispose() {
    _note.dispose();
    for (final c in [..._kg.values, ..._price.values]) {
      c.dispose();
    }
    super.dispose();
  }

  HarvestInput _input() => HarvestInput(
        seasonId: widget.seasonId,
        date: _date,
        cycleId: _cycleId,
        note: _note.text,
        grades: [
          for (final g in HarvestGrade.values)
            GradeInput(g, parseQty(_kg[g]!.text) ?? 0,
                VnFormat.parseMoney(_price[g]!.text) ?? 0),
        ],
      );

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(moneyRepositoryProvider);
    try {
      if (widget.batch == null) {
        await repo.addHarvest(_input());
      } else {
        await repo.updateHarvest(widget.batch!.id, _input());
      }
      if (mounted) {
        Navigator.of(context).pop(widget.batch == null
            ? 'Đã ghi đợt thu hoạch {0}'.trf([_no])
            : 'Đã lưu đợt {0}'.trf([_no]));
      }
    } on MoneyException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _saving = false;
        });
      }
    }
  }

  Future<void> _delete() async {
    if (!await confirmDelete(context, 'Xóa đợt thu hoạch {0}?'.trf([_no]))) return;
    await ref.read(moneyRepositoryProvider).deleteHarvest(widget.batch!.id);
    if (mounted) Navigator.of(context).pop('Đã xóa đợt {0}'.trf([_no]));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cycles = ref.watch(cycleOptionsProvider).value ?? const [];
    var kgSum = 0.0;
    var rev = 0;
    for (final g in HarvestGrade.values) {
      final kg = parseQty(_kg[g]!.text) ?? 0;
      kgSum += kg;
      rev += (kg * (VnFormat.parseMoney(_price[g]!.text) ?? 0)).round();
    }
    return FormBody(
      saving: _saving,
      error: _error,
      onSave: _save,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Đợt {0}'.trf([_no]),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ),
            Text('Tự đánh số'.tr,
                style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
        formGap,
        DateField(
          label: 'Ngày cắt'.tr,
          value: _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        if (cycles.isNotEmpty) ...[
          formGap,
          DropdownButtonFormField<String?>(
            initialValue: cycles.any((c) => c.id == _cycleId) ? _cycleId : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: 'Lô / chu kỳ'.tr),
            items: [
              DropdownMenuItem<String?>(
                  value: null, child: Text('Không chọn'.tr)),
              for (final c in cycles)
                DropdownMenuItem<String?>(
                    value: c.id,
                    child: Text(c.label, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _cycleId = v),
          ),
        ],
        formGap,
        for (final g in HarvestGrade.values) ...[
          Row(
            children: [
              SizedBox(
                width: 70,
                child: Text(g.label,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: TextField(
                  controller: _kg[g],
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                      labelText: 'Sản lượng'.tr, suffixText: 'kg', isDense: true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _price[g],
                  keyboardType: TextInputType.number,
                  inputFormatters: const [MoneyInputFormatter()],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                      labelText: 'Đơn giá'.tr, suffixText: 'đ/kg'.tr, isDense: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Expanded(child: Text('${VnFormat.number(kgSum)} kg')),
              Text(VnFormat.money(rev),
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: context.appColors.moneyIn)),
            ],
          ),
        ),
        formGap,
        TextField(
          controller: _note,
          decoration: InputDecoration(labelText: 'Ghi chú'.tr),
        ),
        if (widget.batch != null) ...[
          formGap,
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text('Xóa đợt này'.tr),
              style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error),
            ),
          ),
        ],
      ],
    );
  }
}
