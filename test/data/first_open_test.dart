import 'dart:io';

import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CSDL tạo dở ở lần mở đầu: lần sau tạo tiếp, không báo trùng chỉ mục',
      () async {
    final dir = Directory.systemTemp.createTempSync('farm_db');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/a.sqlite');

    final first = AppDatabase(NativeDatabase(file));
    await first.select(first.shifts).get();
    // Bảng và chỉ mục đã có nhưng chưa kịp ghi số phiên bản.
    await first.customStatement('PRAGMA user_version = 0');
    await first.close();

    final again = AppDatabase(NativeDatabase(file));
    expect(await again.select(again.shifts).get(), isEmpty);
    final v = await again.customSelect('PRAGMA user_version').getSingle();
    expect(v.data.values.single, again.schemaVersion);
    await again.close();
  });
}
