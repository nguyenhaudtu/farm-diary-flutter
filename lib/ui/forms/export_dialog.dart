import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format/vn_format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/platform/ios_web.dart';
import '../../data/system/report_service.dart';
import '../../domain/models/report_doc.dart';
import '../../domain/services/export_period.dart';
import '../../domain/services/money_rules.dart';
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

/// Web: tạo file xong mới hiện nút Chia sẻ / Lưu, vì trình duyệt chỉ mở bảng
/// chia sẻ ngay khi vừa bấm (gom dữ liệu lâu là hết lượt bấm).
final exportTwoStepProvider = Provider<bool>((ref) => kIsWeb);

/// Web trên iPhone / iPad: lưu qua bảng chia sẻ, không tải xuống.
final exportShareOnlyProvider = Provider<bool>((ref) => iosWeb);

Future<bool> _share(List<ExportFile> files) async {
  try {
    final r = await SharePlus.instance.share(ShareParams(
      files: [
        for (final f in files)
          XFile.fromData(f.bytes, mimeType: f.mimeType, name: f.name),
      ],
      fileNameOverrides: [for (final f in files) f.name],
      subject: files.first.name,
      downloadFallbackEnabled: !iosWeb,
    ));
    return r.status != ShareResultStatus.dismissed;
  } on Object {
    // Trình duyệt không cho chia sẻ file: tải xuống.
    if (kIsWeb && !iosWeb) return _save(files);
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

/// Bảng Xuất dữ liệu: chọn kỳ, một mục (ca làm / phân thuốc / chi phí, công),
/// các ca hay mặt hàng cần lấy, kèm ảnh, ẩn tên người làm. Mỗi lần một file PDF.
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
  static const _kSection = 'ui.export.section';
  static const _kImages = 'ui.export.images';
  static const _kAnon = 'ui.export.anon';

  late ExportPeriodKind _kind;
  late ReportSection _section;
  late bool _images, _anon;
  int _back = 0;
  late DateTime _from, _to;

  /// Các ca / mặt hàng của kỳ (null = đang tải) và những dòng đã tick.
  List<ReportOption>? _options;
  Set<String> _picked = {};

  /// Lượt tải danh sách mới nhất: đổi kỳ liên tục thì bỏ kết quả cũ.
  int _loadNo = 0;

  /// Việc đang làm (null = rảnh).
  String? _busy;
  bool _downloading = false;
  String? _error;

  /// File đã tạo, chờ bấm Chia sẻ / Lưu (chỉ khi `exportTwoStepProvider`).
  List<ExportFile>? _ready;
  int _missing = 0;

  @override
  void initState() {
    super.initState();
    final p = ref.read(sharedPreferencesProvider);
    _kind = ExportPeriodKind.values
            .where((k) => k.name == p.getString(_kKind))
            .firstOrNull ??
        ExportPeriodKind.month;
    _section = ReportSection.values
            .where((k) => k.name == p.getString(_kSection))
            .firstOrNull ??
        ReportSection.shifts;
    _images = p.getBool(_kImages) ?? true;
    _anon = p.getBool(_kAnon) ?? false;
    final now = DateTime.now();
    _from = DateTime(now.year, now.month);
    _to = DateTime(now.year, now.month, now.day);
    unawaited(_load());
  }

  /// Đổi lựa chọn rồi tải lại danh sách ca / mặt hàng.
  void _change(VoidCallback set) {
    setState(() {
      set();
      _error = null;
      _options = null;
      _picked = {};
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    final no = ++_loadNo;
    try {
      final list = await ReportService(ref.read(appDatabaseProvider)).options(
        section: _section,
        span: _period.span(DateTime.now(), ref.read(moneySeasonsProvider)),
      );
      if (!mounted || no != _loadNo) return;
      setState(() {
        _options = list;
        _picked = {for (final o in list) o.id};
      });
    } on Object catch (e) {
      if (no == _loadNo) _fail(e);
    }
  }

  Future<void> _remember() async {
    final p = ref.read(sharedPreferencesProvider);
    await p.setString(_kKind, _kind.name);
    await p.setString(_kSection, _section.name);
    await p.setBool(_kImages, _images);
    await p.setBool(_kAnon, _anon);
  }

  ExportPeriod get _period =>
      ExportPeriod(_kind, back: _back, from: _from, to: _to);

  /// Gom dữ liệu, tạo file. [target] null: dừng ở bước chờ Chia sẻ / Lưu.
  Future<void> _run(Provider<ExportSink>? target) async {
    final all = _options!;
    final images = _images && _section != ReportSection.money;
    setState(() {
      _error = null;
      _busy = 'Đang gom dữ liệu…'.tr;
    });
    try {
      await _remember();
      final svc = ReportService(ref.read(appDatabaseProvider));
      final now = DateTime.now();
      Future<ReportDoc> build() => svc.build(
            section: _section,
            ids: _section == ReportSection.money || _picked.length == all.length
                ? null
                : _picked,
            period: _period,
            seasons: ref.read(moneySeasonsProvider),
            now: now,
            images: images,
            anonymous: _anon,
          );
      var report = await build();
      if (!mounted) return;
      // Ảnh chỉ còn trên Drive: tải về trước khi xuất.
      final need = images ? await svc.missingRange(report) : null;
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
      final files = [await svc.file(report)];
      if (!mounted) return;
      _missing = report.photos.where((p) => p.blobId == null).length;
      if (target == null) {
        setState(() {
          _busy = null;
          _ready = files;
        });
        return;
      }
      await _send(files, target);
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<void> _send(List<ExportFile> files, Provider<ExportSink> target) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    // Không chờ gì trước khi gọi sink: giữ lượt bấm cho bảng chia sẻ.
    final sent = ref.read(target)(files);
    setState(() {
      _error = null;
      _busy = 'Đang xuất…'.tr;
    });
    try {
      final ok = await sent;
      if (!mounted) return;
      if (!ok) {
        setState(() => _busy = null);
        return;
      }
      nav.pop();
      showToast(
          messenger,
          [
            'Đã xuất file PDF'.tr,
            if (_missing > 0) '{0} ảnh chưa có trên máy'.trf([_missing]),
          ].join(' · '));
    } on Object catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    if (!mounted) return;
    final text = '$e';
    setState(() {
      _busy = null;
      _downloading = false;
      // Lỗi CSDL kèm cả câu lệnh dài: chỉ hiện phần người dùng cần.
      _error = text.contains('connection was closed') ||
              text.contains('ConnectionClosedException')
          ? 'Mất kết nối với dữ liệu trên máy. Đóng hẳn app, mở lại rồi xuất lại.'
              .tr
          : 'Không xuất được: {0}'.trf([
              text.length > 160 ? '${text.substring(0, 160)}…' : text,
            ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seasons = ref.watch(moneySeasonsProvider);
    // Danh sách vụ về sau khi mở bảng: kỳ Vụ phải tính lại.
    ref.listen(moneySeasonsProvider, (_, __) {
      if (_kind == ExportPeriodKind.season && _busy == null && _ready == null) {
        _change(() {});
      }
    });
    final span = _period.span(DateTime.now(), seasons);
    final busy = _busy != null;
    final progress =
        _downloading ? ref.watch(syncServiceProvider).progress : null;
    final options = _options;
    final can = options != null &&
        (_section == ReportSection.money || _picked.isNotEmpty);

    final ready = _ready;
    if (ready != null) return _readyBody(theme, ready, busy);
    final twoStep = ref.watch(exportTwoStepProvider);

    return PopScope(
      canPop: !busy,
      child: FormBody(
        saveLabel: twoStep ? 'Tạo file PDF'.tr : 'Chia sẻ PDF'.tr,
        savingLabel: 'Đang xuất…'.tr,
        saving: busy,
        error: _error,
        onSave: can
            ? () => _run(twoStep ? null : exportShareProvider)
            : null,
        cancelLabel: _downloading
            ? 'Bỏ qua tải ảnh'.tr
            : twoStep
                ? 'Hủy'.tr
                : 'Lưu về máy'.tr,
        onCancel: _downloading
            ? ref.read(syncServiceProvider.notifier).cancelImageDownload
            : busy
                ? null
                : twoStep
                    ? () => Navigator.of(context).pop()
                    : can
                        ? () => _run(exportSaveProvider)
                        : null,
        children: [
          _periodRow(busy),
          const SizedBox(height: 8),
          if (_kind == ExportPeriodKind.custom)
            Row(
              children: [
                Expanded(
                  child: DateField(
                    label: 'Từ ngày'.tr,
                    value: _from,
                    onChanged: (d) => _change(() {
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
                    onChanged: (d) => _change(() {
                      _to = d;
                      if (_from.isAfter(d)) _from = d;
                    }),
                  ),
                ),
              ],
            )
          else if (_kind != ExportPeriodKind.all)
            _stepper(theme, span, seasons, busy),
          formGap,
          Text('Mục cần xuất'.tr, style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          IgnorePointer(
            ignoring: busy,
            child: ChoiceBar<ReportSection>(
              segments: [
                for (final s in ReportSection.values)
                  ButtonSegment(
                    value: s,
                    label: FittedBox(
                        fit: BoxFit.scaleDown, child: Text(s.label)),
                  ),
              ],
              selected: {_section},
              onSelectionChanged: (v) => _change(() => _section = v.single),
            ),
          ),
          const SizedBox(height: 8),
          if (_section == ReportSection.money)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Gồm tổng chi, chi phí khác, tiền mua phân thuốc, công từng người, đã trả và còn nợ.'
                    .tr,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            )
          else
            _pickList(theme, options, busy),
          const SizedBox(height: 4),
          if (_section != ReportSection.money)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Kèm ảnh'.tr),
              subtitle: Text(_section == ReportSection.shifts
                  ? 'Ảnh nằm ngay trong từng ca.'.tr
                  : 'Ảnh nằm ngay trong từng mặt hàng.'.tr),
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

  /// Sáu nút kỳ trên một hàng, rộng theo chữ.
  Widget _periodRow(bool busy) => ChoiceTray(
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            spacing: ChoiceStyle.of(context).glass ? 4 : 2,
            children: [
              for (final k in ExportPeriodKind.values)
                Expanded(
                  flex: k.label.length + 3,
                  child: ChoicePlate(
                    selected: _kind == k,
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    onTap: busy || _kind == k
                        ? null
                        : () => _change(() {
                              _kind = k;
                              _back = 0;
                            }),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(k.label,
                            maxLines: 1, style: const TextStyle(fontSize: 13)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  /// Danh sách ca / mặt hàng để tick; dài thì cuộn trong khung riêng.
  Widget _pickList(ThemeData theme, List<ReportOption>? options, bool busy) {
    final shifts = _section == ReportSection.shifts;
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (options == null) {
      return const SizedBox(
          height: 96, child: Center(child: CircularProgressIndicator()));
    }
    if (options.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          shifts
              ? 'Không có ca nào trong kỳ này.'.tr
              : 'Không có phân thuốc nào được dùng hay nhập trong kỳ này.'.tr,
          textAlign: TextAlign.center,
          style: muted,
        ),
      );
    }
    final all = _picked.length == options.length;
    const rowH = 52.0;
    final rows = options.length > 5 ? 4.5 : options.length.toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                (shifts ? 'Đã chọn {0} / {1} ca' : 'Đã chọn {0} / {1} mặt hàng')
                    .trf([_picked.length, options.length]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() => _picked =
                      all ? {} : {for (final o in options) o.id}),
              child: Text(all ? 'Bỏ chọn hết'.tr : 'Chọn tất cả'.tr),
            ),
          ],
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: rowH * rows,
              child: Material(
                type: MaterialType.transparency,
                child: ListView.builder(
                  primary: false,
                  padding: EdgeInsets.zero,
                  itemExtent: rowH,
                  itemCount: options.length,
                  itemBuilder: (_, i) => _pickRow(theme, options[i], busy, muted),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pickRow(
      ThemeData theme, ReportOption o, bool busy, TextStyle? muted) {
    final on = _picked.contains(o.id);
    void flip() => setState(
        () => _picked = on ? ({..._picked}..remove(o.id)) : {..._picked, o.id});
    return InkWell(
      onTap: busy ? null : flip,
      child: Row(
        children: [
          Checkbox(
            value: on,
            semanticLabel: o.title,
            onChanged: busy ? null : (_) => flip(),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(o.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                Text(o.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  /// Bước 2 trên web: file đã xong, bấm để chia sẻ hoặc lưu.
  Widget _readyBody(ThemeData theme, List<ExportFile> files, bool busy) {
    final shareOnly = ref.watch(exportShareOnlyProvider);
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return PopScope(
      canPop: !busy,
      child: FormBody(
        saveLabel: shareOnly ? 'Chia sẻ / Lưu'.tr : 'Chia sẻ'.tr,
        savingLabel: 'Đang xuất…'.tr,
        saving: busy,
        error: _error,
        onSave: () => _send(files, exportShareProvider),
        cancelLabel: shareOnly ? 'Chọn lại'.tr : 'Lưu về máy'.tr,
        onCancel: busy
            ? null
            : shareOnly
                ? () => setState(() {
                      _ready = null;
                      _error = null;
                    })
                : () => _send(files, exportSaveProvider),
        children: [
          Text('Đã tạo file PDF'.tr,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final f in files)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.picture_as_pdf_outlined,
                      size: 20, color: theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(f.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  const SizedBox(width: 8),
                  Text(_size(f.bytes.length), style: muted),
                ],
              ),
            ),
          if (_missing > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('{0} ảnh chưa có trên máy'.trf([_missing]),
                  style: muted),
            ),
          const SizedBox(height: 8),
          Text(
            shareOnly
                ? 'Bấm Chia sẻ / Lưu rồi chọn Gemini, hoặc chọn "Lưu vào Tệp" để tự chọn thư mục cất file.'
                    .tr
                : 'Chia sẻ để gửi sang ứng dụng khác, hoặc lưu vào thư mục Tải xuống.'
                    .tr,
            style: muted,
          ),
          formGap,
        ],
      ),
    );
  }

  static String _size(int bytes) => bytes >= 1048576
      ? '${(bytes / 1048576).toStringAsFixed(1).replaceAll('.', ',')} MB'
      : '${(bytes / 1024).ceil()} KB';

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
                : () => _change(() => _back++),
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
                busy || _back == 0 ? null : () => _change(() => _back--),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
      ],
    );
  }
}
