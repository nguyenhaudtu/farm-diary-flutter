import 'package:flutter/services.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'data/system/background_tasks.dart';
import 'state/settings/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  Intl.defaultLocale = 'vi';
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  // Chốt sổ 23h khi app tắt (Android); lỗi đăng ký không chặn mở app.
  unawaited(BackgroundTasks.register());

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const FarmDiaryApp(),
    ),
  );
}
