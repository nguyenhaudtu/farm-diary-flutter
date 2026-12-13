import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/layout/breakpoints.dart';
import '../../state/settings/app_settings.dart';

/// Nút nổi nằm cùng cạnh với cụm điều hướng (màn rộng); điện thoại: bên phải.
bool fabOnLeft(BuildContext context, WidgetRef ref) {
  final size = MediaQuery.sizeOf(context);
  if (!Breakpoints.isWide(size)) return false;
  return Breakpoints.navOnLeft(size,
      ref.watch(appSettingsProvider.select((s) => s.navSide)) == NavSide.left);
}

