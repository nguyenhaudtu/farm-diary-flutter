import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format/vn_format.dart';
import '../../domain/models/item_image.dart';
import '../../domain/services/image_compress.dart';
import '../../state/db_providers.dart';
import '../../state/image_tags.dart';
import '../forms/form_kit.dart';
import 'detail_parts.dart';
import '../../core/i18n/i18n.dart';

/// Ảnh của mặt hàng: dải ảnh nhỏ + Thêm ảnh (chụp / chọn nhiều).
class ItemImagesSection extends ConsumerWidget {
  const ItemImagesSection({
    super.key,
    required this.itemId,
    required this.itemName,
  });

  final String itemId;
  final String itemName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = ref.watch(itemRowProvider(itemId)).value;
    final images = row == null ? const <ItemImage>[] : ItemImage.listFrom(row.images);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: DetailHeader('Ảnh'.tr,
                  trailing: images.isEmpty ? null : '{0} ảnh'.trf([images.length])),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 14, left: 8),
              child: TextButton.icon(
                onPressed: () => addItemImages(context, ref,
                    itemId: itemId, itemName: itemName, existing: images),
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text('Thêm ảnh'.tr),
              ),
            ),
          ],
        ),
        if (images.isEmpty)
          DetailNote('Chưa có ảnh. Chụp bao bì, nhãn sau, thành phần hoặc hóa đơn để tra cứu khi cần.'.tr)
        else
          SizedBox(
            height: 104,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (context, i) => const SizedBox(width: 8),
              itemBuilder: (context, i) => _Thumb(
                image: images[i],
                onTap: () => showItemImage(context,
                    itemId: itemId, image: images[i], all: images),
              ),
            ),
          ),
      ],
    );
  }
}

class _Thumb extends ConsumerWidget {
  const _Thumb({required this.image, required this.onTap});

  final ItemImage image;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = image.local == null
        ? null
        : ref.watch(imageThumbProvider(image.local!)).value;
    return Tooltip(
      message: image.name,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (bytes != null)
                  Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true)
                else
                  ColoredBox(
                    color: scheme.surfaceContainerHighest,
                    child: Icon(Icons.image_outlined, color: scheme.outline),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    color: Colors.black54,
                    child: Text(
                      image.tag.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ảnh mới chờ gắn nhãn (đã nén, đã lưu dữ liệu trên máy).
class PendingImage {
  PendingImage({required this.blobId, required this.thumb, required this.tag});

  final String blobId;
  final Uint8List thumb;
  ImageTag tag;
  String? customName;
}

/// Nhãn gợi ý theo thứ tự chụp: bao bì → nhãn sau → thành phần → khác.
ImageTag defaultTagAt(int index) => switch (index) {
      0 => ImageTag.packaging,
      1 => ImageTag.backLabel,
      2 => ImageTag.composition,
      _ => ImageTag.other,
    };

/// Tên file cho danh sách ảnh mới (không trùng ảnh cũ và lẫn nhau).
List<String> suggestNames(
  String itemName,
  DateTime date,
  List<PendingImage> pending,
  Iterable<String> existing,
) {
  final taken = [...existing];
  final out = <String>[];
  for (final p in pending) {
    final name = p.customName ??
        ItemImage.fileName(itemName, p.tag, date, taken: taken);
    taken.add(name);
    out.add(name);
  }
  return out;
}

Future<void> addItemImages(
  BuildContext context,
  WidgetRef ref, {
  required String itemId,
  required String itemName,
  required List<ItemImage> existing,
}) async {
  final picker = ImagePicker();
  final canCamera = picker.supportsImageSource(ImageSource.camera);
  final source = !canCamera
      ? ImageSource.gallery
      : await showModalBottomSheet<ImageSource>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: Text('Chụp ảnh'.tr),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: Text('Chọn nhiều ảnh'.tr),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
  if (source == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final pending = await pickPendingImages(context, ref, source);
  if (pending.isEmpty || !context.mounted) return;

  final images = await showFormSheet<List<ItemImage>>(
    context,
    title: 'Gắn nhãn {0} ảnh'.trf([pending.length]),
    builder: (_) => LabelImagesForm(
      itemName: itemName,
      pending: pending,
      existingNames: existing.map((e) => e.name),
    ),
  );
  if (images == null || images.isEmpty) {
    await ref.read(imageRepositoryProvider).discard(pending.map((p) => p.blobId));
    return;
  }
  await ref.read(stockRepositoryProvider).addImages(itemId, images);
  showUndoToast(messenger, ref.read(undoRepositoryProvider),
      'Đã thêm {0} ảnh'.trf([images.length]));
}

/// Chụp 1 ảnh / chọn nhiều ảnh từ [source], nén (cạnh dài 1280 px + ảnh nhỏ
/// 320 px) và lưu dữ liệu trên máy. Nhãn gợi ý theo thứ tự từ [startIndex]
/// ([tagAt] mặc định: bao bì → nhãn sau → thành phần → khác).
Future<List<PendingImage>> pickPendingImages(
  BuildContext context,
  WidgetRef ref,
  ImageSource source, {
  int startIndex = 0,
  ImageTag Function(int index) tagAt = defaultTagAt,
}) async {
  final picker = ImagePicker();
  final messenger = ScaffoldMessenger.of(context);
  final List<XFile> files;
  try {
    if (source == ImageSource.camera) {
      final shot = await picker.pickImage(source: ImageSource.camera);
      files = shot == null ? const [] : [shot];
    } else {
      files = await picker.pickMultiImage();
    }
  } catch (e) {
    showToast(messenger, 'Không mở được ảnh: {0}'.trf([e]));
    return const [];
  }
  if (files.isEmpty || !context.mounted) return const [];

  final progress = ValueNotifier<int>(0);
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      content: ValueListenableBuilder<int>(
        valueListenable: progress,
        builder: (ctx, done, _) => Row(
          children: [
            const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 16),
            Expanded(child: Text('Đang nén ảnh {0}/{1}…'.trf([done, files.length]))),
          ],
        ),
      ),
    ),
  );
  final store = ref.read(imageRepositoryProvider);
  final pending = <PendingImage>[];
  var failed = 0;
  for (final f in files) {
    try {
      final c = await ImageCompress.runInBackground(await f.readAsBytes());
      if (c == null) {
        failed++;
      } else {
        pending.add(PendingImage(
          blobId: await store.put(c),
          thumb: c.thumb,
          tag: tagAt(startIndex + pending.length),
        ));
      }
    } catch (_) {
      failed++;
    }
    progress.value++;
  }
  nav.pop();
  progress.dispose();
  if (failed > 0) showToast(messenger, '{0} ảnh không đọc được, đã bỏ qua'.trf([failed]));
  return pending;
}

/// Chọn nhãn + đặt tên file cho các ảnh mới.
class LabelImagesForm extends ConsumerStatefulWidget {
  const LabelImagesForm({
    super.key,
    required this.itemName,
    required this.pending,
    required this.existingNames,
    this.date,
  });

  final String itemName;
  final List<PendingImage> pending;
  final Iterable<String> existingNames;
  final DateTime? date;

  @override
  ConsumerState<LabelImagesForm> createState() => _LabelImagesFormState();
}

class _LabelImagesFormState extends ConsumerState<LabelImagesForm> {
  late final DateTime _date = widget.date ?? DateTime.now();

  Future<void> _rename(int i, String current) async {
    final c = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Tên file'.tr),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(suffixText: '.jpg'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Hủy'.tr),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: Text('Đặt tên'.tr),
          ),
        ],
      ),
    );
    c.dispose();
    if (name != null) {
      setState(() => widget.pending[i].customName = ItemImage.cleanName(name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final names = suggestNames(
        widget.itemName, _date, widget.pending, widget.existingNames);
    return FormBody(
      saveLabel: 'Lưu ảnh'.tr,
      onSave: () => Navigator.of(context).pop([
        for (var i = 0; i < widget.pending.length; i++)
          ItemImage(
            id: widget.pending[i].blobId,
            name: names[i],
            tag: widget.pending[i].tag,
            shotDate: _date,
            local: widget.pending[i].blobId,
            extra: {'ts': DateTime.now().millisecondsSinceEpoch + i},
          ),
      ]),
      children: [
        for (var i = 0; i < widget.pending.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(widget.pending[i].thumb,
                      width: 72, height: 72, fit: BoxFit.cover),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final t in ref.watch(imageTagsProvider).value ?? ImageTag.values)
                            ChoiceChip(
                              label: Text(t.label),
                              visualDensity: VisualDensity.compact,
                              showCheckmark: false,
                              selected: widget.pending[i].tag == t,
                              onSelected: (_) =>
                                  setState(() => widget.pending[i].tag = t),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _rename(i, names[i]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  names[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant),
                                ),
                              ),
                              Icon(Icons.edit_outlined,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Xem ảnh lớn: đổi nhãn, đổi tên file, xóa ảnh.
Future<void> showItemImage(
  BuildContext context, {
  required String itemId,
  required ItemImage image,
  required List<ItemImage> all,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ImageViewer(itemId: itemId, image: image, all: all),
  );
}

class _ImageViewer extends ConsumerStatefulWidget {
  const _ImageViewer({
    required this.itemId,
    required this.image,
    required this.all,
  });

  final String itemId;
  final ItemImage image;
  final List<ItemImage> all;

  @override
  ConsumerState<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends ConsumerState<_ImageViewer> {
  late ImageTag _tag = widget.image.tag;
  late final _name = TextEditingController(
      text: widget.image.name.replaceAll(RegExp(r'\.jpg$'), ''));

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final next = widget.image.copyWith(
      tag: _tag,
      name: ItemImage.cleanName(_name.text),
    );
    if (next.tag != widget.image.tag || next.name != widget.image.name) {
      await ref.read(stockRepositoryProvider).updateImage(widget.itemId, next);
      showUndoToast(
          messenger, ref.read(undoRepositoryProvider), 'Đã lưu ảnh'.tr);
    }
    nav.pop();
  }

  Future<void> _delete() async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await ref
        .read(stockRepositoryProvider)
        .removeImage(widget.itemId, widget.image.id);
    showUndoToast(messenger, ref.read(undoRepositoryProvider), 'Đã xóa ảnh'.tr);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final local = widget.image.local;
    final bytes = local == null ? null : ref.watch(imageFullProvider(local));
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.55),
                child: ColoredBox(
                  color: Colors.black,
                  child: switch (bytes) {
                    AsyncData(:final value?) => InteractiveViewer(
                        maxScale: 5,
                        child: Image.memory(value, fit: BoxFit.contain),
                      ),
                    AsyncLoading() => const SizedBox(
                        height: 240,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    _ => SizedBox(
                        height: 200,
                        child: Center(
                          child: Text('Ảnh chưa có trên máy này'.tr,
                              style: TextStyle(color: Colors.white70)),
                        ),
                      ),
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Chụp {0}'.trf([VnFormat.date(widget.image.shotDate)]),
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final t in ref.watch(imageTagsProvider).value ?? ImageTag.values)
                          ChoiceChip(
                            label: Text(t.label),
                            visualDensity: VisualDensity.compact,
                            showCheckmark: false,
                            selected: _tag == t,
                            onSelected: (_) => setState(() => _tag = t),
                          ),
                      ],
                    ),
                    formGap,
                    TextField(
                      controller: _name,
                      decoration: InputDecoration(
                          labelText: 'Tên file'.tr, suffixText: '.jpg'),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 12),
                child: Row(
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                          foregroundColor: theme.colorScheme.error),
                      onPressed: _delete,
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: Text('Xóa ảnh'.tr),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text('Đóng'.tr),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _save, child: Text('Lưu'.tr)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
