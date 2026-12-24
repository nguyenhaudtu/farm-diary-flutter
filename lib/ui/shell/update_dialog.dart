import 'dart:async';


import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/settings/app_settings.dart' show sharedPreferencesProvider;
import '../../state/update_state.dart';
import '../pages/misc/changelog_page.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/app_popups.dart';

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
    await showAppDialog<void>(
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
    final notes = (info.notes.isEmpty ? 'Cải tiến và sửa lỗi.'.tr : info.notes)
        .split('\n')
        .map((l) => l.replaceFirst(RegExp(r'^\s*[-*]\s*'), '').trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final cur = ref.watch(appBuildProvider).asData?.value;
    const stadium = StadiumBorder();
    const btnPad = EdgeInsets.symmetric(vertical: 16);
    // Mỗi dòng ghi chú: "Tiêu đề: nội dung" → tiêu đề đậm + mô tả; không có
    // dấu hai chấm thì cả dòng là nội dung.
    (String?, String) split(String l) {
      final i = l.indexOf(': ');
      if (i > 0 && i <= 40) return (l.substring(0, i), l.substring(i + 2));
      return (null, l);
    }

    return Material(
      color: scheme.surface,
      child: Column(
        children: [
          // Đầu: vòng tròn phiên bản, tiêu đề, phiên bản đang dùng.
          Container(
            width: double.infinity,
            color: scheme.primaryContainer.withValues(alpha: 0.45),
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
            child: Column(
              children: [
                Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: scheme.primary.withValues(alpha: 0.18), width: 8),
                  ),
                  child: FittedBox(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        info.version.split('.').take(2).join('.'),
                        style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.onPrimaryContainer),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Có gì mới trong {0}'.trf([info.version]),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
                if (cur != null) ...[
                  const SizedBox(height: 4),
                  Text('Đang dùng {0}'.trf([cur.version]),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
          // Giữa: mỗi thay đổi là một thẻ bo tròn.
          Expanded(
            child: Scrollbar(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                children: [
                  for (final l in notes)
                    Builder(builder: (_) {
                      final (title, body) = split(l);
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (title != null)
                              Text(title,
                                  style: theme.textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w800)),
                            if (title != null) const SizedBox(height: 4),
                            Text(body,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    color: title != null
                                        ? scheme.onSurfaceVariant
                                        : null)),
                          ],
                        ),
                      );
                    }),
                  if (s.error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(s.error,
                          style: TextStyle(color: scheme.error)),
                    ),
                  Text('Cài đè, giữ nguyên toàn bộ dữ liệu trên máy.'.tr,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
          ),
          if (s.installing || s.installMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                        minHeight: 6,
                        value: s.progress == null ? null : s.progress! / 100),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.installMessage.isNotEmpty
                        ? s.installMessage
                        : 'Đang tải {0}%'.trf([s.progress ?? 0]),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          // Đáy: hai nút viên thuốc.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(
                children: [
                  if (s.installing)
                    Expanded(
                      child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              shape: stadium, padding: btnPad),
                          onPressed: ctrl.cancel,
                          child: Text('Hủy tải'.tr)),
                    )
                  else ...[
                    Expanded(
                      child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              shape: stadium, padding: btnPad),
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text('Để sau'.tr)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                          style: FilledButton.styleFrom(
                              shape: stadium, padding: btnPad),
                          onPressed: ctrl.install,
                          child: Text(s.error.isNotEmpty
                              ? 'Thử lại'.tr
                              : 'Cập nhật'.tr)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}


