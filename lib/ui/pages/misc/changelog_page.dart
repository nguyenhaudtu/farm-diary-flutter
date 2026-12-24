import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/services/changelog.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/app_popups.dart';

/// Nhật ký thay đổi đóng gói trong app (`assets/changelog.md`).
final changelogProvider = FutureProvider<List<ChangelogEntry>>((ref) async {
  try {
    return Changelog.parse(await rootBundle.loadString('assets/changelog.md'));
  } on Object {
    return const [];
  }
});

/// Trang "Có gì mới": [fromBuild] != null chỉ hiện các bản mới hơn bản đó
/// (sau khi cập nhật); null = hiện toàn bộ.
class ChangelogPage extends ConsumerWidget {
  const ChangelogPage({super.key, this.fromBuild, this.currentBuild});

  final int? fromBuild;
  final int? currentBuild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(changelogProvider).value ?? const [];
    final shown = fromBuild == null
        ? all
        : Changelog.between(all, fromBuild!, currentBuild ?? 1 << 30);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
          title: Text(fromBuild == null ? 'Nhật ký thay đổi'.tr : 'Có gì mới'.tr)),
      body: shown.isEmpty
          ? Center(child: Text('Chưa có nhật ký thay đổi.'.tr))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                for (final e in shown)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Phiên bản {0} (build {1})'.trf([e.version, e.build]),
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          for (final l in e.lines)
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
              ],
            ),
    );
  }
}
/// Nhật ký thay đổi dạng popup giữa màn hình (không mở trang lớn).
Future<void> showChangelogPopup(
  BuildContext context, {
  int? fromBuild,
  int? currentBuild,
}) {
  final size = MediaQuery.sizeOf(context);
  return showAppDialog<void>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 520,
        height: (size.height * 0.85).clamp(260.0, 560.0),
        child: ChangelogPage(fromBuild: fromBuild, currentBuild: currentBuild),
      ),
    ),
  );
}

/// Khối Nhật ký thay đổi hiển thị luôn trong Cài đặt: 2 bản mới nhất; dài thì
/// "Xem thêm" mở rộng tại chỗ.
class ChangelogInline extends ConsumerStatefulWidget {
  const ChangelogInline({super.key});

  @override
  ConsumerState<ChangelogInline> createState() => _ChangelogInlineState();
}

class _ChangelogInlineState extends ConsumerState<ChangelogInline> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(changelogProvider).value ?? const [];
    if (all.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final shown = _all ? all : all.take(2).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Nhật ký thay đổi'.tr,
            style: theme.textTheme.titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        for (final e in shown) ...[
          Text('Phiên bản {0} (build {1})'.trf([e.version, e.build]),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final l in e.lines)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 7, right: 8),
                    child: Icon(Icons.circle, size: 5),
                  ),
                  Expanded(child: Text(l, style: theme.textTheme.bodySmall)),
                ],
              ),
            ),
          const SizedBox(height: 8),
        ],
        if (all.length > 2)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Thu gọn'.tr : 'Xem thêm ({0} bản cũ hơn)'.trf([all.length - 2])),
          ),
      ],
    );
  }
}
