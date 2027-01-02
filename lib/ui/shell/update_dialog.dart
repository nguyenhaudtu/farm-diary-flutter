import 'dart:async';


import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/settings/app_settings.dart' show sharedPreferencesProvider;
import '../../state/app_lock.dart';
import '../../state/update_state.dart';
import '../onboarding/onboarding_page.dart' show kOnboardedKey;
import '../pages/misc/changelog_page.dart';
import '../../core/i18n/i18n.dart';
import '../widgets/release_window.dart';
import 'old_app_bar.dart';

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
      var seen = prefs.getInt(_kSeen);
      // Web trước 2.36.1 chưa ghi bản đã xem: người đang dùng (đã qua hướng
      // dẫn đầu) thì hiện bản hiện tại, người mới thì thôi.
      if (seen == null &&
          !ref.read(otaAutoCheckProvider) &&
          (prefs.getBool(kOnboardedKey) ?? false)) {
        seen = build - 1;
      }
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
    if (ref.read(whatsNewEnabledProvider)) {
      Timer(const Duration(milliseconds: 1200), () {
        if (mounted) _showWhatsNew();
      });
    }
    if (ref.read(otaAutoCheckProvider)) {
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
    // Bấm gì cũng bị chặn ghi: nói rõ lý do kèm nút cập nhật.
    ref.listen(appLockProvider.select((s) => s.attempts), (a, b) {
      if (b <= (a ?? 0)) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          persist: false,
          content: Text('Đã có bản mới, cập nhật ứng dụng để ghi tiếp.'.tr),
          action: SnackBarAction(
            label: 'Cập nhật'.tr,
            onPressed: () => startAppUpdate(context, ref),
          ),
        ));
    });
    return OldAppBar(child: widget.child);
  }
}

bool _open = false;

/// Cửa sổ cập nhật (dùng cả cho nút "Kiểm tra cập nhật"): ghi chú thay đổi,
/// thanh tiến trình và nút cài đặt.
Future<void> showUpdateDialog(BuildContext context) async {
  if (_open) return;
  _open = true;
  try {
    await showReleaseWindow(context, (_) => const UpdateDialog());
  } finally {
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
                s.checking
                    ? 'Đang kiểm tra…'.tr
                    : s.error.isNotEmpty
                        ? s.error
                        : ref.watch(appLockProvider).locked
                            ? 'Chưa lấy được bản mới. Thử lại sau ít phút.'.tr
                            : 'Bạn đang dùng bản mới nhất.'.tr,
                textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final cur = ref.watch(appBuildProvider).asData?.value;
    final mb = info.sizeBytes == null
        ? null
        : '${(info.sizeBytes! / (1024 * 1024)).round()} MB';
    const stadium = StadiumBorder();
    const btnPad = EdgeInsets.symmetric(vertical: 16);
    return ReleaseLayout(
      version: info.version,
      title: 'Có gì mới trong {0}'.trf([info.version]),
      subtitle: [
        if (cur != null) 'Đang dùng {0}'.trf([cur.version]),
        if (mb != null) mb,
      ].join(' · '),
      sections: parseReleaseNotes(
          info.notes.isEmpty ? 'Cải tiến và sửa lỗi.'.tr : info.notes),
      tail: [
        if (s.error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(s.error, style: TextStyle(color: scheme.error)),
          ),
        Text('Cài đè, giữ nguyên toàn bộ dữ liệu trên máy.'.tr,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant)),
      ],
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (s.installing || s.installMessage.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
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
          Row(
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
                      flex: 2,
                      child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              shape: stadium, padding: btnPad),
                          onPressed: () => Navigator.of(context).pop(),
                          child: Text('Để sau'.tr)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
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
        ],
      ),
    );
  }
}
