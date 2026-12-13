import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/recipe_repository.dart';
import '../../state/db_providers.dart';
import 'form_kit.dart';
import 'recipe_form.dart';
import '../../core/i18n/i18n.dart';

/// Mở form công thức rồi báo kết quả kèm Hoàn tác. Trả về id đã lưu.
Future<String?> addRecipe(
  BuildContext context,
  WidgetRef ref, {
  RecipeFields? initial,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = ref.read(undoRepositoryProvider);
  final id = await showRecipeForm(context, initial: initial);
  if (id != null) showUndoToast(messenger, undo, 'Đã lưu công thức'.tr);
  return id;
}

/// "Lưu thành công thức" từ một ca làm.
Future<String?> saveShiftAsRecipe(
  BuildContext context,
  WidgetRef ref,
  String shiftId,
) async {
  final draft = await ref.read(recipeRepositoryProvider).draftFromShift(shiftId);
  if (!context.mounted) return null;
  if (draft == null) {
    showToast(ScaffoldMessenger.of(context), 'Ca này chưa có phân thuốc / vật tư.'.tr);
    return null;
  }
  return addRecipe(context, ref, initial: draft);
}

/// "Lưu thành công thức" từ gợi ý (tổ hợp lặp lại).
Future<String?> saveSuggestionAsRecipe(
  BuildContext context,
  WidgetRef ref,
  RecipeSuggestion s,
) =>
    addRecipe(
      context,
      ref,
      initial: RecipeFields(
        name: s.name,
        kind: s.kind,
        stage: s.stage,
        lines: [
          for (final i in s.items) RecipeLine(itemId: i.itemId, qty: i.qty),
        ],
      ),
    );
