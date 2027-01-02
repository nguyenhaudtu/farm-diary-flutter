import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/services/changelog.dart';
import '../../../core/i18n/i18n.dart';
import '../../widgets/release_window.dart';

/// Nhật ký thay đổi đóng gói trong app (`assets/changelog.md`).
final changelogProvider = FutureProvider<List<ChangelogEntry>>((ref) async {
  try {
    return Changelog.parse(await rootBundle.loadString('assets/changelog.md'));
  } on Object {
    return const [];
  }
});

/// Cửa sổ "Có gì mới" sau khi cập nhật: các bản mới hơn [fromBuild].
Future<void> showChangelogPopup(
  BuildContext context, {
  required int fromBuild,
  required int currentBuild,
}) =>
    showReleaseWindow(context,
        (_) => WhatsNewView(fromBuild: fromBuild, currentBuild: currentBuild));

class WhatsNewView extends ConsumerWidget {
  const WhatsNewView(
      {super.key, required this.fromBuild, required this.currentBuild});

  final int fromBuild;
  final int currentBuild;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = Changelog.between(
        ref.watch(changelogProvider).value ?? const [], fromBuild, currentBuild);
    final version = shown.isEmpty ? '' : shown.first.version;
    return ReleaseLayout(
      version: version,
      title: 'Có gì mới trong {0}'.trf([version]),
      subtitle: 'Đã cập nhật xong'.tr,
      sections: [
        for (final e in shown)
          (title: shown.length > 1 ? e.version : '', lines: e.lines),
      ],
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton(
          style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16)),
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Đã hiểu'.tr),
        ),
      ),
    );
  }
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
