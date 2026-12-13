import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'seg_label.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';

/// Chọn ngôn ngữ: Hệ thống / Tiếng Việt / English.
class LanguagePicker extends ConsumerWidget {
  const LanguagePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(languageChoiceProvider);
    return SegmentedButton<AppLang?>(
      style: segStyle,
      segments: [
        ButtonSegment<AppLang?>(
            value: null,
            label: segLabel('Hệ thống'.tr),
            icon: segNarrow(context) ? null : const Icon(Icons.language_rounded)),
        for (final l in AppLang.values)
          ButtonSegment<AppLang?>(value: l, label: segLabel(l.label)),
      ],
      selected: {choice},
      showSelectedIcon: false,
      onSelectionChanged: (s) =>
          ref.read(languageChoiceProvider.notifier).set(s.first),
    );
  }
}