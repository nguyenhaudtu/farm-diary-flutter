import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models/item_image.dart';
import 'db_providers.dart';

/// Khóa cài đặt chứa các nhãn ảnh do chủ vườn tự thêm.
const customImageTagsKey = 'app.imageTags';

/// 5 nhãn có sẵn + nhãn tự thêm (theo thứ tự thêm).
final imageTagsProvider = StreamProvider<List<ImageTag>>((ref) {
  return ref
      .watch(settingsRepositoryProvider)
      .watch<List<dynamic>>(customImageTagsKey)
      .map((raw) => [
            ...ImageTag.values,
            for (final s in raw ?? const [])
              if ('$s'.trim().isNotEmpty && !ImageTag.values.any((t) => t.rawLabel == '$s' || t.label == '$s'))
                ImageTag.fromCode('$s'.trim()),
          ]);
});