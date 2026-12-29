import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';
import '../../data/system/report_service.dart';
import '../../domain/models/export_report.dart';
import '../../domain/services/export_period.dart';
import '../../domain/services/money_rules.dart';
import '../../state/data_providers.dart';
import '../../state/db_providers.dart';
import '../../state/money_period.dart';
import '../../state/settings/app_settings.dart';
import '../../state/sync_state.dart';
import '../widgets/choice.dart';
import 'form_kit.dart';

/// Nơi nhận các file đã dựng. Trả false nếu người dùng hủy.
/// Test override bằng hàm ghi nhớ nội dung.
typedef ExportSink = Future<bool> Function(List<ExportFile> files);

/// Bảng chia sẻ của hệ điều hành (Gemini, Drive, Zalo…).
final exportShareProvider = Provider<ExportSink>((ref) => _share);

/// Lưu về máy: hỏi nơi lưu từng file (web: tải xuống).
final exportSaveProvider = Provider<ExportSink>((ref) => _save);

Future<bool> _share(List<ExportFile> files) async {
  try {
    final r = await SharePlus.instance.share(ShareParams(
      files: [
        for (final f in files)
          XFile.fromData(f.bytes, mimeType: f.mimeType, name: f.name),
      ],
      fileNameOverrides: [for (final f in files) f.name],
      subject: files.first.name,
    ));
    return r.status != ShareResultStatus.dismissed;
  } on Object {
    // Trình duyệt không cho chia sẻ file: tải xuống.
    if (kIsWeb) return _save(files);
    rethrow;
  }
}

Future<bool> _save(List<ExportFile> files) async {
  for (final f in files) {
    final uri = await FilePicker.saveFile(
        fileName: f.name, bytes: f.bytes, mimeType: f.mimeType);
    // Web chỉ tải xuống, không trả đường dẫn.
    if (uri == null && !kIsWeb) return false;
  }
  return true;
}

/// Bảng Xuất dữ liệu: chọn kỳ, dạng file, kèm ảnh, ẩn tên người làm.
Future<void> showExportDialog(BuildContext context) => showFormSheet<void>(
      context,
      title: 'Xuất dữ liệu'.tr,
      builder: (_) => const _ExportForm(),
    );

class _ExportForm extends ConsumerStatefulWidget {
  const _ExportForm();

  @override
  ConsumerState<_ExportForm> createState() => _ExportFormState();
}

class _ExportFormState extends ConsumerState<_ExportForm> {
  static const _kKind = 'ui.export.kind';
  static const _kMd = 'ui.export.md';
  static const _kXlsx = 'ui.export.xlsx';
  static const _kImages = 'ui.export.images';
  static const _kAnon = 'ui.export.anon';

  late ExportPeriodKind _kind;
  late bool _md, _xlsx, _images, _anon;
  int _back = 0;
  late DateTime _from, _to;

  /// Việc đang làm (null = rảnh).
  String? _busy;
  bool _downloading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = ref.read(sharedPreferencesProvider);
    _kind = ExportPeriodKind.values
            .where((k) => k.name == p.getString(_kKind))
            .firstOrNull ??
        ExportPeriodKind.month;
    _md = p.getBool(_kMd) ?? true;
    _xlsx = p.getBool(_kXlsx) ?? true;
    if (!_md && !_xlsx) _md = _xlsx = true;
    _images = p.getBool(_kImages) ?? true;
    _anon = p.getBool(_kAnon) ?? false;
    final now = DateTime.now();
    _from = DateTime(now.year, now.month);
    _to = DateTime(now.year, now.month, now.day);
  }

  Future<void> _remember() async {
    final p = ref.read(sharedPreferencesProvider);
    await p.setString(_kKind, _kind.name);
    await p.setBool(_kMd, _md);
    await p.setBool(_kXlsx, _xlsx);
    await p.setBool(_kImages, _images);
    await p.setBool(_kAnon, _anon);
  }

  ExportPeriod get _period =>
      ExportPeriod(_kind, back: _back, from: _from, to: _to);

  Future<void> _run(Provider<ExportSink> target) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final sink = ref.read(target);
    setState(() {
      _error = null;
      _busy = 'Đang gom dữ liệu…'.tr;
    });
    try {
      await _remember();
      final svc = ReportService(ref.read(appDatabaseProvider));
      final now = DateTime.now();
      Future<ExportReport> build() => svc.build(
            period: _period,
            seasons: ref.read(moneySeasonsProvider),
            now: now,
            trees: ref.read(totalTreesProvider).value ?? 0,
            images: _images,
            anonymous: _anon,
          );
      var report = await build();
      if (!mounted) return;
      // Ảnh chỉ còn trên Drive: tải về trước khi xuất.
      final need = _images ? await svc.missingRange(report) : null;
      if (need != null && mounted) {
        setState(() {
          _busy = 'Đang tải ảnh từ Drive…'.tr;
          _downloading = true;
        });
        var got = 0;
        try {
          got = await ref
              .read(syncServiceProvider.notifier)
              .downloadImages(from: need.$1, to: need.$2);
        } on Object {
          // Không tải được: xuất với ảnh đang có trên máy.
        }
        if (!mounted) return;
        setState(() => _downloading = false);
        if (got > 0) report = await build();
      }
      if (!mounted) return;
      setState(() => _busy = 'Đang tạo file…'.tr);
      final files = await svc.files(report, markdown: _md, excel: _xlsx);
      if (!mounted) return;
      final ok = await sink(files);
      if (!mounted) return;
      if (!ok) {
        setState(() => _busy = null);
        return;
      }
      final missing = report.photos.where((p) => p.blobId == null).length;
      nav.pop();
      showToast(
          messenger,
          [
            'Đã xuất {0} file'.trf([files.length]),
            if (missing > 0) '{0} ảnh chưa có trên máy'.trf([missing]),
          ].join(' · '));
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = null;
        _downloading = false;
        _error = 'Không xuất được: {0}'.trf([e]);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seasons = ref.watch(moneySeasonsProvider);
    // Giữ số cây luôn sẵn khi bấm xuất.
    ref.watch(totalTreesProvider);
    final span = _period.span(DateTime.now(), seasons);
    final busy = _busy != null;
    final progress =
        _downloading ? ref.watch(syncServiceProvider).progress : null;
    final count =
        ref.watch(shiftsProvider).where((s) => span.contains(s.date)).length;

    return PopScope(
      canPop: !busy,
      child: FormBody(
        saveLabel: 'Chia sẻ'.tr,
        savingLabel: 'Đang xuất…'.tr,
        saving: busy,
        error: _error,
        onSave: _md || _xlsx ? () => _run(exportShareProvider) : null,
        cancelLabel: _downloading ? 'Bỏ qua tải ảnh'.tr : 'Lưu về máy'.tr,
        onCancel: _downloading
            ? ref.read(syncServiceProvider.notifier).cancelImageDownload
            : busy || !(_md || _xlsx)
                ? null
                : () => _run(exportSaveProvider),
        children: [
          Text('Kỳ'.tr, style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          ChipGroup(children: [
            for (final k in ExportPeriodKind.values)
              ChoiceChip(
                label: Text(k.label),
                showCheckmark: false,
                selected: _kind == k,
                onSelected: busy
                    ? null
                    : (_) => setState(() {
                          _kind = k;
                          _back = 0;
                        }),
              ),
          ]),
          const SizedBox(height: 8),
          if (_kind == ExportPeriodKind.custom)
            Row(
              children: [
                Expanded(
                  child: DateField(
                    label: 'Từ ngày'.tr,
                    value: _from,
                    onChanged: (d) => setState(() {
                      _from = d;
                      if (_to.isBefore(d)) _to = d;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DateField(
                    label: 'Đến ngày'.tr,
                    value: _to,
                    onChanged: (d) => setState(() {
                      _to = d;
                      if (_from.isAfter(d)) _from = d;
                    }),
                  ),
                ),
              ],
            )
          else
            _stepper(theme, span, seasons, busy),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '{0} ca làm trong kỳ'.trf([count]),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          formGap,
          Text('Dạng file'.tr, style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          ChipGroup(children: [
            FilterChip(
              label: const Text('Markdown (.md)'),
              selected: _md,
              onSelected: busy ? null : (v) => setState(() => _md = v),
            ),
            FilterChip(
              label: const Text('Excel (.xlsx)'),
              selected: _xlsx,
              onSelected: busy ? null : (v) => setState(() => _xlsx = v),
            ),
          ]),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Kèm ảnh'.tr),
            subtitle: Text('Gom ảnh vào file PDF, mã ảnh khớp với bảng Ảnh.'.tr),
            value: _images,
            onChanged: busy ? null : (v) => setState(() => _images = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Ẩn tên người làm'.tr),
            subtitle: Text('Thay bằng Người 1, Người 2…'.tr),
            value: _anon,
            onChanged: busy ? null : (v) => setState(() => _anon = v),
          ),
          if (busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
            const SizedBox(height: 6),
            Text([_busy!, if (progress != null) progress].join(' '),
                style: theme.textTheme.bodySmall),
          ],
        ],
      ),
    );
  }

  Widget _stepper(ThemeData theme, DateSpan span, List<MoneySeason> seasons,
      bool busy) {
    final dates = span.unbounded
        ? null
        : span.to.year > DateTime.now().year + 5
            ? 'Từ {0} đến nay'.trf([VnFormat.date(span.from)])
            : '${VnFormat.date(span.from)} – ${VnFormat.date(span.to)}';
    return Row(
      children: [
        if (_kind.steps)
          IconButton(
            tooltip: 'Kỳ trước'.tr,
            onPressed: busy || !_period.canGoBack(seasons)
                ? null
                : () => setState(() => _back++),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
        Expanded(
          child: Column(
            children: [
              Text(
                span.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (dates != null)
                Text(
                  dates,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
        if (_kind.steps)
          IconButton(
            tooltip: 'Kỳ sau'.tr,
            onPressed:
                busy || _back == 0 ? null : () => setState(() => _back--),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
      ],
    );
  }
}
