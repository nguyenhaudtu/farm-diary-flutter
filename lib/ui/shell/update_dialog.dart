import 'dart:async';


import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/settings/app_settings.dart' show sharedPreferencesProvider;
import '../../state/update_state.dart';
import '../pages/misc/changelog_page.dart';
import '../../core/i18n/i18n.dart';

/// Bao quanh khung app: sau khi khởi động 3 giây đọc `version.json`; có bản
/// mới hơn thì mở hộp thoại thông báo thay đổi → tải APK có thanh tiến trình
/// → gọi trình cài đặt của Android (cài đè, giữ nguyên dữ liệu cục bộ).
class UpdateHost extends ConsumerStatefulWidget {
  const UpdateHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateHost> createState() => _UpdateHostState();
}

class _UpdateHostState extends ConsumerState<UpdateHost> {
  Timer? _timer;
  static const _kSeen = 'sys.lastSeenBuild';

  /// Sau mỗi lần cập nhật app: mở trang Có gì mới (lần cài đầu thì chỉ ghi nhớ).
  Future<void> _showWhatsNew() async {
    try {
      final build = (await ref.read(appBuildProvider.future)).build;
      final prefs = ref.read(sharedPreferencesProvider);
      final seen = prefs.getInt(_kSeen);
      await prefs.setInt(_kSeen, build);
      if (seen == null || seen >= build || !mounted) return;
      await showChangelogPopup(context, fromBuild: seen, currentBuild: build);
    } on Object {
      // Không đọc được phiên bản: bỏ qua.
    }
  }

  @override
  void initState() {
    super.initState();
    if (ref.read(otaAutoCheckProvider)) {
      Timer(const Duration(milliseconds: 1200), () {
        if (mounted) _showWhatsNew();
      });
      _timer = Timer(const Duration(seconds: 3), () {
        if (mounted) {
          ref.read(updateControllerProvider.notifier).check(auto: true);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(updateControllerProvider.select((s) => s.prompt), (a, b) {
      if (b > (a ?? 0)) showUpdateDialog(context);
    });
    return widget.child;
  }
}

bool _open = false;

/// Trang cập nhật (dùng cả cho nút "Kiểm tra cập nhật"): một trang riêng,
/// có ghi chú thay đổi, thanh tiến trình và nút cài đặt.
Future<void> showUpdateDialog(BuildContext context) async {
  if (_open) return;
  _open = true;
  try {
    final size = MediaQuery.sizeOf(context);
    // Cửa sổ popup giữa màn hình (mọi cỡ màn), không mở trang lớn.
    await showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 520,
          height: (size.height * 0.85).clamp(260.0, 560.0),
          child: const UpdateDialog(),
        ),
      ),
    );  } finally {
    _open = false;
  }
}

class UpdateDialog extends ConsumerWidget {
  const UpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(updateControllerProvider);
    final ctrl = ref.read(updateControllerProvider.notifier);
    final info = s.info;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (info == null) {
      return Scaffold(
        appBar: AppBar(title: Text('Cập nhật ứng dụng'.tr)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
                s.error.isNotEmpty ? s.error : 'Bạn đang dùng bản mới nhất.'.tr,
                textAlign: TextAlign.center),
          ),
        ),
      );
    }
    // Hai nút nhỏ, nằm giữa.
    Widget slot(Widget w) => Flexible(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: w));
    final notes = (info.notes.isEmpty ? 'Cải tiến và sửa lỗi.'.tr : info.notes)
        .split('\n')
        .map((l) => l.replaceFirst(RegExp(r'^\s*[-*]\s*'), '').trim())
        .where((l) => l.isNotEmpty)
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text('Có phiên bản mới {0}'.trf([info.version]))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Có gì mới'.tr,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final l in notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 7, right: 8),
                            child: Icon(Icons.circle, size: 6),
                          ),
                          Expanded(child: Text(l)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (s.installing || s.installMessage.isNotEmpty) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
                value: s.progress == null ? null : s.progress! / 100),
            const SizedBox(height: 6),
            Text(
              s.installMessage.isNotEmpty
                  ? s.installMessage
                  : 'Đang tải {0}%'.trf([s.progress ?? 0]),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (s.error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(s.error, style: TextStyle(color: scheme.error)),
          ],
          const SizedBox(height: 8),
          Text('Cài đè, giữ nguyên toàn bộ dữ liệu trên máy.'.tr,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            // Màn rộng: hai nút nhỏ, nằm giữa.
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (s.installing)
                slot(OutlinedButton(
                    onPressed: ctrl.cancel, child: Text('Hủy tải'.tr)))
              else ...[
                slot(OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('Để sau'.tr))),
                const SizedBox(width: 12),
                slot(FilledButton(
                    onPressed: ctrl.install,
                    child: Text(
                        s.error.isNotEmpty ? 'Thử lại'.tr : 'Tải và cài đặt'.tr))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}


