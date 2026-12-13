import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/settings_repository.dart';
import 'package:farm_diary/data/system/backup_service.dart';
import 'package:farm_diary/data/system/settings_port_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('xuất rồi nhập cài đặt: prefs + settings, bỏ khóa sys.*', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({
      'ui.blur': false,
      'ui.navOpacity': 0.5,
      'remindChannel': 'app',
      'sys.secret': 'x',
    });
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = SettingsRepository(db);
    await repo.set('remind.dayAt', 600);
    await repo.set('sys.sync.key', 'bimat');

    final json = await SettingsPortService(prefs, repo).export();
    expect(json, isNot(contains('bimat')));
    expect(json, isNot(contains('sys.secret')));
    expect(SettingsPortService.inspect(json), 4);

    SharedPreferences.setMockInitialValues({});
    final prefs2 = await SharedPreferences.getInstance();
    final db2 = AppDatabase(NativeDatabase.memory());
    addTearDown(db2.close);
    final repo2 = SettingsRepository(db2);
    final n = await SettingsPortService(prefs2, repo2).import(json);
    expect(n, 4);
    expect(prefs2.getBool('ui.blur'), false);
    expect(prefs2.getDouble('ui.navOpacity'), 0.5);
    expect(prefs2.getString('remindChannel'), 'app');
    expect(await repo2.get<num>('remind.dayAt'), 600);
  });

  test('file sai định dạng bị từ chối', () {
    expect(() => SettingsPortService.inspect('{"a":1}'),
        throwsA(isA<BackupException>()));
  });
}
