import '../misc/changelog_page.dart';
import '../../widgets/seg_label.dart';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format/vn_format.dart';
import '../../../data/local/app_database.dart';
import '../../../data/system/backup_service.dart';
import '../../../data/system/ota_service.dart';
import '../../../data/system/settings_port_service.dart';
import '../../../state/settings/app_settings.dart';
import '../../../data/sync/sync_engine.dart' show describeRows;
import '../../../data/sync/device_registry.dart';
import '../../../data/sync/sync_transport.dart';
import '../../../state/device_identity.dart';
import '../../../state/db_providers.dart';
import '../../../state/image_tags.dart';
import '../../../state/sync_state.dart';
import '../../../state/today_data.dart';
import '../../../state/update_state.dart';
import '../../../state/weather_state.dart';
import '../../../domain/models/item_image.dart';
import '../../forms/form_kit.dart';
import '../../shell/update_dialog.dart';
import '../library/library_page.dart';
import '../../onboarding/onboarding_page.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';

Widget _sub(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );

String _when(DateTime? d) => d == null
    ? 'chưa lần nào'.tr
    : '${VnFormat.date(d)} ${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';

// ===================================================== Hướng dẫn kết nối

class GuideSection extends StatelessWidget {
  const GuideSection({super.key});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sub(
              context,
              'Hướng dẫn từng bước cho người mới: chọn cách dùng, nối Google Sheets, bật nhắc việc.'.tr),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => showOnboarding(context),
              icon: const Icon(Icons.menu_book_outlined),
              label: Text('Mở hướng dẫn'.tr),
            ),
          ),
        ],
      );
}

// ============================================================ Google Sheets

class SheetsSection extends ConsumerStatefulWidget {
  const SheetsSection({super.key});

  @override
  ConsumerState<SheetsSection> createState() => _SheetsSectionState();
}

class _SheetsSectionState extends ConsumerState<SheetsSection> {
  final _url = TextEditingController();
  final _key = TextEditingController();
  bool _hide = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ref.read(syncServiceProvider.notifier).config().then((c) {
      if (!mounted) return;
      _url.text = c.url;
      _key.text = c.key;
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _saveAndSync() async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(syncServiceProvider.notifier);
    setState(() => _busy = true);
    await svc.saveConfig(SyncConfig(url: _url.text, key: _key.text));
    if (!mounted) return;
    final r = await svc.syncNow();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(messenger, r.ok ? 'Đồng bộ xong · {0}'.trf([r.summary]) : r.summary);
  }

  Future<void> _test() async {
    final messenger = ScaffoldMessenger.of(context);
    final cfg = SyncConfig(url: _url.text, key: _key.text);
    if (!cfg.ready) {
      showToast(messenger, 'Nhập địa chỉ Web App và mã khóa trước.'.tr);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(syncTransportFactoryProvider)(cfg).call('ping');
      showToast(messenger, 'Kết nối được máy chủ.'.tr);
    } on SyncException catch (e) {
      showToast(messenger, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Hỏi xác nhận kèm mô tả từng kết quả. [danger]: tiêu đề + nút màu đỏ,
  /// [ack]: phải tích ô "Tôi hiểu…" mới bấm được.
  Future<bool> _confirm({
    required String title,
    required List<String> lines,
    required String action,
    bool danger = false,
    String? ack,
  }) async =>
      await _confirmDialog(context,
          title: title, lines: lines, action: action, danger: danger, ack: ack) &&
      mounted;

  Future<void> _reload() async {
    final messenger = ScaffoldMessenger.of(context);
    final pending = ref.read(syncServiceProvider).pending;
    final ok = await _confirm(
      title: 'Tải lại toàn bộ?'.tr,
      lines: [
        if (pending > 0)
          'Đẩy {0} thay đổi đang chờ của máy này lên Sheet trước.'.trf([pending]),
        'Tải lại TẤT CẢ dữ liệu từ Google Sheets về máy này.'.tr,
        'Dòng trên Sheet mới hơn sẽ thay bản trên máy; dòng trên máy mới hơn được giữ.'.tr,
        'Không xóa gì trên Sheet hay trên máy. Dùng khi máy này thiếu hoặc lệch dữ liệu so với máy khác.'.tr,
      ],
      action: 'Tải lại'.tr,
    );
    if (!ok) return;
    setState(() => _busy = true);
    final r = await ref.read(syncServiceProvider.notifier).syncNow(reload: true);
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(messenger, r.summary);
  }

  /// Máy này là máy nhập liệu chính: so với Sheet, hỏi lại rồi ghi đè Sheet.
  Future<void> _mirror() async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(syncServiceProvider.notifier);
    setState(() => _busy = true);
    final (plan, err) = await svc.planMirror();
    if (!mounted) return;
    setState(() => _busy = false);
    if (plan == null) {
      showToast(messenger, err ?? '');
      return;
    }
    if (plan.isEmpty) {
      showToast(messenger, 'Sheet đã giống hệt dữ liệu máy này.'.tr);
      return;
    }
    final ok = await _confirm(
      danger: true,
      title: 'Ghi đè Google Sheets bằng máy này?'.tr,
      lines: [
        if (plan.update.isNotEmpty)
          'Ghi đè {0} dòng trên Sheet theo máy này ({1}).'
              .trf([plan.update.length, describeRows(plan.update)]),
        if (plan.remove.isNotEmpty)
          'ĐÁNH DẤU XÓA {0} dòng chỉ có trên Sheet ({1}). Đây có thể là dữ liệu nhập ở máy khác mà máy này chưa nhận — sẽ MẤT trên mọi máy.'
              .trf([plan.remove.length, describeRows(plan.remove)]),
        'Bản sửa trên máy khác chưa đồng bộ sẽ bị bản của máy này đè lên.'.tr,
        'Sau đó các máy khác bấm Tải lại toàn bộ để giống máy này.'.tr,
        'Khôi phục được qua Lịch sử phiên bản của Google Sheets (Tệp › Lịch sử phiên bản).'.tr,
      ],
      action: 'Ghi đè Sheet'.tr,
      ack: plan.remove.isEmpty
          ? null
          : 'Tôi hiểu các dòng chỉ có trên Sheet sẽ bị xóa.'.tr,
    );
    if (!ok) return;
    setState(() => _busy = true);
    final msg = await svc.applyMirror(plan);
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(messenger, msg);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(syncServiceProvider);
    final working = _busy || s.running;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(
            context,
            'Dán địa chỉ Web App (Code12.gs) và mã khóa của bạn. Hai giá trị này chỉ lưu trên máy này, không nằm trong mã nguồn.'.tr),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
              labelText: 'URL Web App', hintText: 'https://script.google.com/…/exec'),
        ),
        formGap,
        TextField(
          controller: _key,
          obscureText: _hide,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'Mã khóa (key)'.tr,
            suffixIcon: IconButton(
              tooltip: _hide ? 'Hiện mã khóa'.tr : 'Ẩn mã khóa'.tr,
              icon: Icon(_hide
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      s.lastOk
                          ? Icons.check_circle_outline_rounded
                          : Icons.error_outline_rounded,
                      size: 18,
                      color: s.lastOk
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Đồng bộ gần nhất: {0}'.trf([_when(s.lastAt)]),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
                if (s.message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(s.message,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: s.lastOk
                                ? theme.colorScheme.onSurfaceVariant
                                : theme.colorScheme.error)),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Đang chờ đẩy lên: {0} bản ghi'.trf([s.pending]),
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                ),
                if (working)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // 2 hàng × 3 nút. Hàng 1: dùng hằng ngày (Lưu & đồng bộ nổi bật).
        // Hàng 2: sửa lệch; nút đỏ = có thể mất dữ liệu (hỏi kỹ trước).
        Row(
          children: [
            Expanded(
                child: _btn('Lưu & đồng bộ'.tr,
                    working ? null : _saveAndSync,
                    kind: 1)),
            const SizedBox(width: 6),
            Expanded(
                child: _btn('Thử kết nối'.tr, working ? null : _test)),
            const SizedBox(width: 6),
            Expanded(
                child: _btn('Kiểm tra đồng bộ'.tr, working ? null : _check,
                    kind: 2)),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
                child: _btn('Tải lại toàn bộ'.tr, working ? null : _reload)),
            const SizedBox(width: 6),
            Expanded(
                child: _btn('Ghi đè Sheet bằng máy này'.tr,
                    working ? null : _mirror,
                    kind: 3)),
            const SizedBox(width: 6),
            Expanded(
                child: _btn('Ngắt kết nối & xóa máy này'.tr,
                    working ? null : _wipe,
                    kind: 3)),
          ],
        ),
      ],
    );
  }

  /// Máy không cần đồng bộ nữa: ngắt kết nối + xóa sạch dữ liệu trên máy.
  Future<void> _wipe() async {
    final messenger = ScaffoldMessenger.of(context);
    final p = await BackupService(ref.read(appDatabaseProvider)).wipePreview();
    if (!mounted) return;
    final ok = await _confirm(
      danger: true,
      title: 'Ngắt kết nối và xóa dữ liệu máy này?'.tr,
      lines: [
        'Xóa địa chỉ Web App và mã khóa: máy này thôi đồng bộ.'.tr,
        'Xóa toàn bộ dữ liệu TRÊN MÁY NÀY: {0} ca làm, {1} mặt hàng kho, {2} ảnh, cài đặt vườn ({3} bản ghi).'
            .trf([p.shifts, p.items, p.images, p.rows]),
        if (p.pending > 0)
          '{0} thay đổi CHƯA đẩy lên Sheet sẽ MẤT VĨNH VIỄN. Muốn giữ thì bấm Hủy, rồi Lưu & đồng bộ trước.'
              .trf([p.pending]),
        'Google Sheets, Drive và các máy khác KHÔNG bị ảnh hưởng.'.tr,
        'Không hoàn tác được. Muốn dùng lại: nhập lại địa chỉ + mã khóa rồi Tải lại toàn bộ.'.tr,
      ],
      action: 'Xóa khỏi máy này'.tr,
      ack: 'Tôi hiểu dữ liệu trên máy này sẽ bị xóa.'.tr,
    );
    if (!ok) return;
    setState(() => _busy = true);
    await ref.read(syncServiceProvider.notifier).disconnectAndWipe();
    if (!mounted) return;
    _url.clear();
    _key.clear();
    setState(() => _busy = false);
    showToast(messenger, 'Đã ngắt kết nối và xóa dữ liệu trên máy này.'.tr);
  }

  /// Nút 2 dòng chữ, cao bằng nhau. [kind]: 0 thường, 1 nổi bật, 2 tô nổi
  /// nhẹ, 3 nguy hiểm (đỏ, có thể mất dữ liệu).
  Widget _btn(String label, VoidCallback? onPressed, {int kind = 0}) {
    final scheme = Theme.of(context).colorScheme;
    final text = Text(label,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, height: 1.2));
    const pad = EdgeInsets.symmetric(horizontal: 6, vertical: 4);
    const size = Size.fromHeight(52);
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return switch (kind) {
      1 => FilledButton(
          style: FilledButton.styleFrom(
              padding: pad, minimumSize: size, shape: shape),
          onPressed: onPressed,
          child: text),
      2 => FilledButton.tonal(
          style: FilledButton.styleFrom(
              padding: pad, minimumSize: size, shape: shape),
          onPressed: onPressed,
          child: text),
      3 => OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: pad,
            minimumSize: size,
            shape: shape,
            foregroundColor: scheme.error,
            side: BorderSide(
                color: onPressed == null
                    ? scheme.onSurface.withValues(alpha: 0.12)
                    : scheme.error),
          ),
          onPressed: onPressed,
          child: text),
      _ => OutlinedButton(
          style: OutlinedButton.styleFrom(
              padding: pad, minimumSize: size, shape: shape),
          onPressed: onPressed,
          child: text),
    };
  }

  /// Đồng bộ rồi so từng dòng máy này với Sheet (chỉ đọc), báo kết quả.
  Future<void> _check() async {
    setState(() => _busy = true);
    final (k, msg) = await ref.read(syncServiceProvider.notifier).check();
    if (!mounted) return;
    setState(() => _busy = false);
    await showAppDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(k?.ok == true
            ? 'Đồng bộ khớp'.tr
            : 'Đồng bộ chưa khớp'.tr),
        content: Text(msg),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: Text('Đóng'.tr)),
        ],
      ),
    );
  }
}

// ================================================================ Thời tiết

class WeatherSection extends ConsumerWidget {
  const WeatherSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final w = ref.watch(weatherControllerProvider);
    final loc = ref.watch(gardenLocationProvider).value;
    final snap = w.snapshot;
    final today = snap?.on(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(
            context,
            'Lấy dự báo 7 ngày, giờ nắng, UV và khung giờ mưa từ Open-Meteo theo tọa độ vườn. Dữ liệu lưu trên máy 40 phút để dùng khi mất mạng.'.tr),
        if (loc == null || !loc.declared)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.place_outlined),
            title: Text('Chưa nhập tọa độ vườn'.tr),
            subtitle: Text('Vào tab Vườn → Vị trí vườn để nhập.'.tr),
          )
        else ...[
          Text('Vị trí: {0} ({1}; {2})'.trf([loc.place, qtyText(loc.lat), qtyText(loc.lng)])),
          const SizedBox(height: 4),
          if (snap != null)
            Text(
              [
                if (snap.tempNow != null) 'Hiện tại {0}°C'.trf([snap.tempNow!.round()]),
                if (today?.tmax != null) 'cao nhất {0}°C'.trf([today!.tmax!.round()]),
                if (today?.rain != null) 'mưa {0} mm'.trf([qtyText(today!.rain)]),
                if (today?.uv != null) 'UV ${today!.uv!.round()}',
              ].join(' · '),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              snap == null
                  ? 'Chưa có dữ liệu thời tiết.'.tr
                  : 'Cập nhật lúc {0}'.trf([_when(snap.fetchedAt)]),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
        if (w.message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(w.message, style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: w.loading
                ? null
                : () => ref
                    .read(weatherControllerProvider.notifier)
                    .refresh(force: true),
            icon: const Icon(Icons.refresh_rounded),
            label: Text(w.loading ? 'Đang tải…'.tr : 'Cập nhật ngay'.tr),
          ),
        ),
      ],
    );
  }
}

// ==================================================== Hình ảnh & bộ nhớ đệm

const imageModeKey = 'app.imageMode';

/// `local` (mặc định): lưu hình về máy; `online`: chỉ xem trên Drive.
final imageModeProvider = StreamProvider<String>((ref) => ref
    .watch(settingsRepositoryProvider)
    .watch<String>(imageModeKey)
    .map((v) => v == 'online' ? 'online' : 'local'));

class ImagesSection extends ConsumerStatefulWidget {
  const ImagesSection({super.key});

  @override
  ConsumerState<ImagesSection> createState() => _ImagesSectionState();
}

class _ImagesSectionState extends ConsumerState<ImagesSection> {
  final _tag = TextEditingController();

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  List<String> _custom() =>
      [for (final t in ref.read(imageTagsProvider).value ?? ImageTag.values) if (!t.isBuiltIn) t.label];

  Future<void> _addTag() async {
    final messenger = ScaffoldMessenger.of(context);
    final name = _tag.text.trim();
    if (name.isEmpty) return;
    final all = [...ImageTag.values.map((t) => t.label), ..._custom()];
    if (all.any((e) => e.toLowerCase() == name.toLowerCase())) {
      showToast(messenger, 'Nhãn "{0}" đã có.'.trf([name]));
      return;
    }
    await ref
        .read(settingsRepositoryProvider)
        .set(customImageTagsKey, [..._custom(), name]);
    _tag.clear();
  }

  Future<void> _removeTag(String label) => ref
      .read(settingsRepositoryProvider)
      .set(customImageTagsKey, [for (final t in _custom()) if (t != label) t]);

  Future<void> _download(DateTime? from, {DateTime? to}) async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(syncServiceProvider.notifier);
    final n = await svc.downloadImages(from: from, to: to);
    if (mounted) showToast(messenger, 'Đã tải {0} ảnh về máy'.trf([n]));
  }

  Future<void> _bySeason() async {
    final seasons = ref.read(seasonsStreamProvider).value ?? const <SeasonRow>[];
    if (seasons.isEmpty) {
      showToast(ScaffoldMessenger.of(context), 'Chưa có vụ nào.'.tr);
      return;
    }
    final pick = await showAppDialog<SeasonRow>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Tải ảnh theo vụ'.tr),
        children: [
          for (final s in seasons)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, s),
              child: Text(s.name),
            ),
        ],
      ),
    );
    if (pick == null) return;
    await _download(pick.startDate, to: pick.endDate);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tags = ref.watch(imageTagsProvider).value ?? ImageTag.values;
    final mode = ref.watch(imageModeProvider).value ?? 'local';
    final s = ref.watch(syncServiceProvider);
    final busy = s.progress != null;
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Nhãn hình ảnh'.tr, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final t in tags)
              t.isBuiltIn
                  ? Chip(label: Text(t.label), visualDensity: VisualDensity.compact)
                  : InputChip(
                      label: Text(t.label),
                      visualDensity: VisualDensity.compact,
                      onDeleted: () => _removeTag(t.label),
                      deleteButtonTooltipMessage: 'Xóa nhãn "{0}"'.trf([t.label]),
                    ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _tag,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    isDense: true, hintText: 'Thêm nhãn mới'.tr),
                onSubmitted: (_) => _addTag(),
              ),
            ),
            IconButton(
              tooltip: 'Thêm nhãn'.tr,
              icon: const Icon(Icons.add_rounded),
              onPressed: _addTag,
            ),
          ],
        ),
        GroupHeaderLite('Hình ảnh trên máy'.tr),
        SegmentedButton<String>(
          style: segStyle,
          segments: [
            ButtonSegment(
                value: 'local',
                label: segLabel('Lưu về máy'.tr),
                icon: segNarrow(context) ? null : const Icon(Icons.download_done_rounded)),
            ButtonSegment(
                value: 'online',
                label: segLabel('Xem online'.tr),
                icon: segNarrow(context) ? null : const Icon(Icons.cloud_outlined)),
          ],
          selected: {mode},
          showSelectedIcon: false,
          onSelectionChanged: (v) => ref
              .read(settingsRepositoryProvider)
              .set(imageModeKey, v.first),
        ),
        _sub(
            context,
            mode == 'local'
                ? 'Ảnh từ Drive được tải về máy sau mỗi lần đồng bộ (tối đa 20 ảnh/lần).'.tr
                : 'Không tự tải ảnh về; chỉ ảnh chụp trên máy này có sẵn.'.tr),
        GroupHeaderLite('Tải ảnh về máy từ Drive'.tr),
        buttonRow([
            OutlinedButton(
                onPressed: busy ? null : () => _download(null),
                child: segLabel('Tải tất cả'.tr)),
            OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _download(now.subtract(const Duration(days: 30))),
                child: segLabel('30 ngày'.tr)),
            OutlinedButton(
                onPressed: busy
                    ? null
                    : () => _download(now.subtract(const Duration(days: 15))),
                child: segLabel('15 ngày'.tr)),
            OutlinedButton(
                onPressed: busy ? null : _bySeason, child: segLabel('Theo vụ'.tr)),
        ]),
        if (busy)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(child: Text('Đang tải {0} ảnh…'.trf([s.progress]))),
                TextButton(
                  onPressed:
                      ref.read(syncServiceProvider.notifier).cancelImageDownload,
                  child: Text('Dừng'.tr),
                ),
              ],
            ),
          ),
        GroupHeaderLite('Bộ nhớ đệm'.tr),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.storage_outlined),
          title: Text('Dung lượng ảnh & xóa bộ nhớ đệm'.tr),
          subtitle:
              Text('Chỉ xóa ảnh gốc đã xác nhận có trên Drive.'.tr),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showImageCacheSheet(context, ref),
        ),
      ],
    );
  }
}

/// Tiêu đề nhỏ trong một mục cài đặt.
class GroupHeaderLite extends StatelessWidget {
  const GroupHeaderLite(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

// ============================================================ Sao lưu

/// Nơi nhận file sao lưu (mặc định: bảng chia sẻ của hệ điều hành).
typedef BackupSink = Future<void> Function(String fileName, String content);

final backupSinkProvider = Provider<BackupSink>((ref) => _shareBackup);

Future<void> _shareBackup(String fileName, String content) async {
  await SharePlus.instance.share(ShareParams(
    files: [
      XFile.fromData(utf8.encode(content),
          mimeType: 'application/json', name: fileName)
    ],
    fileNameOverrides: [fileName],
    subject: fileName,
  ));
}

/// Chọn file sao lưu để nhập: trả nội dung JSON, null nếu hủy.
typedef BackupPicker = Future<String?> Function();

final backupPickerProvider = Provider<BackupPicker>((ref) => _pickBackup);

Future<String?> _pickBackup() async {
  final f = await FilePicker.pickFile(
      type: FileType.custom, allowedExtensions: const ['json']);
  if (f == null) return null;
  return utf8.decode(await f.readAsBytes(), allowMalformed: true);
}

class BackupSection extends ConsumerStatefulWidget {
  const BackupSection({super.key});

  @override
  ConsumerState<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends ConsumerState<BackupSection> {
  bool _images = true;
  bool _busy = false;

  Future<void> _export() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final svc = BackupService(ref.read(appDatabaseProvider));
      final json = await svc.export(images: _images);
      await ref
          .read(backupSinkProvider)(BackupService.fileName(DateTime.now()), json);
      if (mounted) showToast(messenger, 'Đã xuất bản sao lưu.'.tr);
    } on Object catch (e) {
      if (mounted) showToast(messenger, 'Không xuất được: {0}'.trf([e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final String? json;
    try {
      json = await ref.read(backupPickerProvider)();
    } on Object catch (e) {
      showToast(messenger, 'Không mở được file: {0}'.trf([e]));
      return;
    }
    if (json == null || !mounted) return;
    final ({int rows, DateTime? createdAt}) info;
    try {
      info = BackupService.inspect(json);
    } on BackupException catch (e) {
      showToast(messenger, e.message);
      return;
    }
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Khôi phục từ bản sao lưu?'.tr),
        content: Text(
            'Bản sao lưu{0} có {1} bản ghi. Toàn bộ dữ liệu hiện có trên máy sẽ bị thay thế.'.trf([info.createdAt == null ? '' : ' ngày {0}'.trf([_when(info.createdAt)]), info.rows])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Hủy'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Thay thế dữ liệu'.tr)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await BackupService(ref.read(appDatabaseProvider)).restore(json);
      if (mounted) showToast(messenger, 'Đã khôi phục {0} bản ghi.'.trf([r.rows]));
    } on BackupException catch (e) {
      if (mounted) showToast(messenger, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  SettingsPortService get _port => SettingsPortService(
      ref.read(sharedPreferencesProvider), ref.read(settingsRepositoryProvider));

  Future<void> _exportSettings() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final json = await _port.export();
      await ref.read(backupSinkProvider)(
          SettingsPortService.fileName(DateTime.now()), json);
      if (mounted) showToast(messenger, 'Đã xuất cài đặt.'.tr);
    } on Object catch (e) {
      if (mounted) showToast(messenger, 'Không xuất được: {0}'.trf([e]));
    }
  }

  Future<void> _importSettings() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final json = await ref.read(backupPickerProvider)();
      if (json == null || !mounted) return;
      final total = SettingsPortService.inspect(json);
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Nhập cài đặt?'.tr),
          content: Text(
              'File có {0} mục cài đặt. Cài đặt hiện có trên máy sẽ bị ghi đè (dữ liệu vườn giữ nguyên).'
                  .trf([total])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text('Hủy'.tr)),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Nhập'.tr)),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      final n = await _port.import(json);
      ref.invalidate(appSettingsProvider);
      if (mounted) showToast(messenger, 'Đã nhập {0} mục cài đặt.'.trf([n]));
    } on BackupException catch (e) {
      if (mounted) showToast(messenger, e.message);
    } on Object catch (e) {
      if (mounted) showToast(messenger, 'Không nhập được: {0}'.trf([e]));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sub(
              context,
              'Xuất toàn bộ dữ liệu trên máy ra một file JSON, hoặc nhập lại từ file đó. File không chứa mã khóa đồng bộ.'.tr),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Kèm dữ liệu ảnh'.tr),
            subtitle: Text('Tắt để file nhẹ hơn (ảnh vẫn có trên Drive).'.tr),
            value: _images,
            onChanged: (v) => setState(() => _images = v),
          ),
          buttonRow([
              FilledButton.icon(
                onPressed: _busy ? null : _export,
                icon: const Icon(Icons.upload_file_outlined),
                label: segLabel('Xuất sao lưu'.tr),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _import,
                icon: const Icon(Icons.download_outlined),
                label: segLabel('Nhập sao lưu'.tr),
              ),
          ]),
          const SizedBox(height: 12),
          _sub(
              context,
              'Cài đặt (giao diện, nhắc việc, loại công việc...) xuất riêng, không kèm dữ liệu vườn và mã khóa đồng bộ.'.tr),
          buttonRow([
              OutlinedButton.icon(
                onPressed: _busy ? null : _exportSettings,
                icon: const Icon(Icons.tune_rounded),
                label: segLabel('Xuất cài đặt'.tr),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _importSettings,
                icon: const Icon(Icons.settings_backup_restore_rounded),
                label: segLabel('Nhập cài đặt'.tr),
              ),
          ]),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(),
            ),
        ],
      );
}

// ======================================================= Cập nhật ứng dụng

class UpdateSection extends ConsumerWidget {
  const UpdateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final build = ref.watch(appBuildProvider).value;
    final s = ref.watch(updateControllerProvider);
    final ctrl = ref.read(updateControllerProvider.notifier);
    final supported = PluginOtaInstaller.supported;

    Future<void> check() async {
      final messenger = ScaffoldMessenger.of(context);
      await ctrl.check();
      final st = ref.read(updateControllerProvider);
      if (!context.mounted) return;
      if (st.info != null) {
        await showUpdateDialog(context);
      } else if (st.error.isNotEmpty) {
        showToast(messenger, st.error);
      } else {
        showToast(messenger, 'Bạn đang dùng bản mới nhất.'.tr);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(build == null
            ? 'Phiên bản: …'.tr
            : 'Phiên bản đang cài: {0} (build {1})'.trf([build.version, build.build])),
        _sub(
            context,
            supported
                ? 'Kiểm tra phiên bản mới, tải và cài đè trực tiếp — giữ nguyên dữ liệu trên máy.'.tr
                : 'Cập nhật trực tiếp chỉ hỗ trợ ứng dụng Android.'.tr),
        if (s.info != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Có bản mới {0} (build {1})'.trf([s.info!.version, s.info!.build]),
                style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700)),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: !supported || s.checking ? null : check,
            icon: const Icon(Icons.system_update_alt_rounded),
            label: Text(s.checking ? 'Đang kiểm tra…'.tr : 'Kiểm tra cập nhật'.tr),
          ),
        ),
        const SizedBox(height: 12),
        const ChangelogInline(),
      ],
    );
  }
}

/// Hộp xác nhận liệt kê từng kết quả. [danger]: tiêu đề + nút màu đỏ,
/// [ack]: phải tích ô "Tôi hiểu…" mới bấm được.
Future<bool> _confirmDialog(
  BuildContext context, {
  required String title,
  required List<String> lines,
  required String action,
  bool danger = false,
  String? ack,
}) async {
  var checked = ack == null;
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        icon: danger
            ? Icon(Icons.warning_amber_rounded, color: scheme.error)
            : null,
        title: Text(title,
            style: danger ? TextStyle(color: scheme.error) : null),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('•  '),
                      Expanded(child: Text(l)),
                    ],
                  ),
                ),
              if (ack != null)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: checked,
                  onChanged: (v) => setLocal(() => checked = v ?? false),
                  title: Text(ack),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Hủy'.tr)),
          FilledButton(
            style: danger
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError)
                : null,
            onPressed: checked ? () => Navigator.pop(ctx, true) : null,
            child: Text(action),
          ),
        ],
      );
    }),
  );
  return ok == true;
}

// ==================================================== Các máy đã kết nối

/// Danh sách máy dùng chung Google Sheet (Apps Script ≥ 1.16.0): xem máy nào
/// đồng bộ lúc nào, đổi tên máy này, ra lệnh xóa dữ liệu một máy khác (máy đó
/// tự xóa ở lần đồng bộ kế tiếp) hoặc bỏ máy cũ khỏi danh sách.
class DevicesSection extends ConsumerStatefulWidget {
  const DevicesSection({super.key});

  @override
  ConsumerState<DevicesSection> createState() => _DevicesSectionState();
}

class _DevicesSectionState extends ConsumerState<DevicesSection> {
  List<SyncDevice>? _list;
  DeviceIdentity? _me;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _run(Future<List<SyncDevice>> Function() job) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final svc = ref.read(syncServiceProvider.notifier);
    try {
      final me = await svc.thisDevice();
      final list = await job();
      if (!mounted) return;
      setState(() {
        _me = me;
        _list = list;
      });
    } on SyncException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    final c = await ref.read(syncServiceProvider.notifier).config();
    if (!mounted) return;
    if (!c.ready) {
      final me = await ref.read(syncServiceProvider.notifier).thisDevice();
      final wiped = DateTime.tryParse(await ref
              .read(settingsRepositoryProvider)
              .get<String>(SyncService.kRemoteWiped) ??
          '');
      if (!mounted) return;
      setState(() {
        _me = me;
        _error = wiped != null
            ? 'Máy này đã bị xóa dữ liệu theo lệnh từ máy khác lúc {0}. Nhập lại địa chỉ Web App và mã khóa để dùng tiếp.'
                .trf([_when(wiped)])
            : 'Chưa nhập địa chỉ Web App và mã khóa.'.tr;
      });
      return;
    }
    await _run(() => ref.read(syncServiceProvider.notifier).devices());
  }

  Future<void> _rename() async {
    final me = _me ?? await ref.read(syncServiceProvider.notifier).thisDevice();
    if (!mounted) return;
    final c = TextEditingController(text: me.name);
    final name = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tên máy này'.tr),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 40,
          decoration: InputDecoration(
              hintText: 'VD: S24 Ultra, Tab S9, Máy tính nhà'.tr),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text('Hủy'.tr)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: Text('Lưu'.tr)),
        ],
      ),
    );
    c.dispose();
    if (name == null || !mounted) return;
    await _run(() async {
      final svc = ref.read(syncServiceProvider.notifier);
      await svc.renameThisDevice(name);
      return svc.devices();
    });
  }

  Future<void> _wipe(SyncDevice d) async {
    final ok = await _confirmDialog(
      context,
      title: 'Xóa dữ liệu "{0}"?'.trf([d.name]),
      danger: true,
      lines: [
        'Lần tới máy "{0}" mở app và đồng bộ, máy đó sẽ đẩy nốt thay đổi chưa đồng bộ lên Sheet.'
            .trf([d.name]),
        'Sau đó XÓA SẠCH mọi dữ liệu trên máy đó: ca làm, kho, chi phí, ảnh, địa chỉ Web App và mã khóa. Máy đó bị ngắt kết nối khỏi Google Sheets.'
            .tr,
        'Google Sheets, Drive và các máy khác không bị ảnh hưởng.'.tr,
        'Máy đó đang tắt hoặc mất mạng thì lệnh chờ tới khi máy kết nối lại; trước lúc đó có thể Hủy lệnh xóa.'
            .tr,
        'Nếu máy bị mất / không còn cài app, lệnh không chạy được — nên đổi mã khóa Apps Script (changeAccessKey) để chặn hẳn.'
            .tr,
      ],
      ack: 'Tôi hiểu dữ liệu trên máy đó sẽ bị xóa vĩnh viễn'.tr,
      action: 'Ra lệnh xóa'.tr,
    );
    if (!ok || !mounted) return;
    await _run(() =>
        ref.read(syncServiceProvider.notifier).setDeviceWipe(d.id, on: true));
  }

  Future<void> _cancelWipe(SyncDevice d) => _run(() =>
      ref.read(syncServiceProvider.notifier).setDeviceWipe(d.id, on: false));

  Future<void> _forget(SyncDevice d) async {
    final ok = await _confirmDialog(
      context,
      title: 'Bỏ "{0}" khỏi danh sách?'.trf([d.name]),
      lines: [
        'Chỉ bỏ tên máy khỏi danh sách, KHÔNG xóa dữ liệu trên máy đó.'.tr,
        'Nếu máy đó còn đồng bộ, nó sẽ tự hiện lại trong danh sách.'.tr,
      ],
      action: 'Bỏ khỏi danh sách'.tr,
    );
    if (!ok || !mounted) return;
    await _run(() => ref.read(syncServiceProvider.notifier).forgetDevice(d.id));
  }

  static IconData _icon(String platform) => switch (platform) {
        'Android' => Icons.phone_android_rounded,
        'iOS' => Icons.phone_iphone_rounded,
        'Web' => Icons.language_rounded,
        'Windows' || 'macOS' || 'Linux' => Icons.computer_rounded,
        _ => Icons.devices_other_rounded,
      };

  static String _ago(DateTime? d) {
    if (d == null) return 'chưa đồng bộ'.tr;
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'vừa đồng bộ'.tr;
    if (m < 60) return 'đồng bộ {0} phút trước'.trf([m]);
    if (m < 24 * 60) return 'đồng bộ {0} giờ trước'.trf([m ~/ 60]);
    return 'đồng bộ {0}'.trf([_when(d)]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final list = _list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sub(
            context,
            'Các máy đang dùng chung Google Sheet này (ghi lại mỗi lần máy đồng bộ, cần Apps Script 1.16.0).'
                .tr),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _busy ? null : _load,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: Text('Làm mới'.tr,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _rename,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text('Đổi tên máy'.tr,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: scheme.error)),
          ),
        if (list != null && list.isEmpty && _error == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Chưa có máy nào trong danh sách.'.tr,
                style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
        // Chưa tải được danh sách: vẫn hiện máy này (tên, nền tảng).
        if (list == null && _me != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _deviceTile(
                context,
                SyncDevice(
                    id: _me!.id,
                    name: _me!.name,
                    platform: _me!.platform,
                    app: _me!.app),
                isMe: true),
          ),
        if (list != null)
          for (final d in list)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _deviceTile(context, d, isMe: d.id == _me?.id),
            ),
      ],
    );
  }

  Widget _deviceTile(BuildContext context, SyncDevice d, {required bool isMe}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final info = [
      if (d.platform.isNotEmpty) d.platform,
      if (d.app.isNotEmpty) d.app,
      _ago(d.lastSeen),
    ].join(' · ');
    return Material(
      color: d.wipe
          ? scheme.errorContainer.withValues(alpha: 0.5)
          : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Icon(_icon(d.platform),
                color: d.wipe ? scheme.error : scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(d.name.isEmpty ? '?' : d.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 6),
                        StatusPill(text: 'Máy này'.tr, color: scheme.primary),
                      ],
                    ],
                  ),
                  Text(info,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                  if (d.wipe)
                    Text(
                        'Chờ xóa dữ liệu (lệnh lúc {0})'
                            .trf([_when(d.wipeAt)]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            if (!isMe)
              PopupMenuButton<int>(
                tooltip: 'Tùy chọn'.tr,
                enabled: !_busy,
                onSelected: (v) => switch (v) {
                  0 => _wipe(d),
                  1 => _cancelWipe(d),
                  _ => _forget(d),
                },
                itemBuilder: (_) => [
                  if (!d.wipe)
                    PopupMenuItem(
                      value: 0,
                      child: Text('Xóa dữ liệu máy này'.tr,
                          style: TextStyle(color: scheme.error)),
                    )
                  else
                    PopupMenuItem(value: 1, child: Text('Hủy lệnh xóa'.tr)),
                  PopupMenuItem(
                      value: 2, child: Text('Bỏ khỏi danh sách'.tr)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Nhãn nhỏ bo tròn.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      );
}