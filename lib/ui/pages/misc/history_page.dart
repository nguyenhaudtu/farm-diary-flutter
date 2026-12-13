import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/vn_format.dart';
import '../../../data/repositories/undo_repository.dart';
import '../../../state/db_providers.dart';
import '../../forms/form_kit.dart';
import '../../../core/i18n/i18n.dart';

/// Lịch sử thao tác (mỗi lần lưu = 1 bước). Bước đã hoàn tác hiện mờ.
/// Hai nút Hoàn tác / Làm lại nằm góc dưới bên phải.
class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final steps = ref.watch(undoHistoryProvider).value ?? const [];
    final undo = ref.watch(undoStackProvider).value ?? const UndoStackState();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final messenger = ScaffoldMessenger.of(context);

    void toast(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        duration: const Duration(milliseconds: 1400),
      ));

    return Scaffold(
      appBar: AppBar(title: Text('Lịch sử thao tác'.tr)),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: 'history-undo',
            tooltip: undo.undoLabel != null
                ? 'Hoàn tác: {0}'.trf([undo.undoLabel])
                : 'Hoàn tác'.tr,
            backgroundColor:
                undo.canUndo ? scheme.primaryContainer : scheme.surfaceContainerHigh,
            foregroundColor: undo.canUndo
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
            onPressed: undo.canUndo
                ? () => runUndo(messenger, ref.read(undoRepositoryProvider))
                        .then((l) {
                      if (l != null) toast('Đã hoàn tác: {0}'.trf([l]));
                    })
                : null,
            child: const Icon(Icons.undo_rounded),
          ),
          const SizedBox(width: 12),
          FloatingActionButton(
            heroTag: 'history-redo',
            tooltip: undo.redoLabel != null
                ? 'Làm lại: {0}'.trf([undo.redoLabel])
                : 'Làm lại'.tr,
            backgroundColor:
                undo.canRedo ? scheme.primaryContainer : scheme.surfaceContainerHigh,
            foregroundColor: undo.canRedo
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
            onPressed: undo.canRedo
                ? () => runUndo(messenger, ref.read(undoRepositoryProvider),
                            redo: true)
                        .then((l) {
                      if (l != null) toast('Đã làm lại: {0}'.trf([l]));
                    })
                : null,
            child: const Icon(Icons.redo_rounded),
          ),
        ],
      ),
      body: steps.isEmpty
          ? Center(child: Text('Chưa có thao tác nào.'.tr))
          : LayoutBuilder(builder: (context, c) {
              Widget item(int i) {
                final s = steps[i];
                final at = s.createdAt.toLocal();
                return Opacity(
                  opacity: s.undone ? 0.45 : 1,
                  child: ListTile(
                    leading: Icon(
                      s.undone ? Icons.undo_rounded : Icons.history_rounded,
                      color: scheme.primary,
                    ),
                    title: Text(s.label.tr, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      '${VnFormat.time(at)} · ${VnFormat.date(at)}'
                      '${s.undone ? ' · đã hoàn tác' : ''}',
                    ),
                  ),
                );
              }

              // Màn rộng: chia 2 cột cho gọn.
              if (c.maxWidth >= 700) {
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 940),
                    child: GridView.builder(
                      primary: false,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisExtent: 68,
                      ),
                      itemCount: steps.length,
                      itemBuilder: (context, i) => item(i),
                    ),
                  ),
                );
              }
              return ListView.builder(
                primary: false,
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: steps.length,
                itemBuilder: (context, i) => item(i),
              );
            }),
    );
  }
}
