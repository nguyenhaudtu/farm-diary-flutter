// Chỉ bản mới nhất được đồng bộ và ghi (Apps Script ≥ 1.19.0).
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:farm_diary/core/app_build.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/sync/sync_engine.dart';
import 'package:farm_diary/data/sync/sync_transport.dart';
import 'package:farm_diary/data/system/backup_service.dart';
import 'package:farm_diary/state/app_lock.dart';
import 'package:farm_diary/state/db_providers.dart';
import 'package:farm_diary/state/settings/app_settings.dart';
import 'package:farm_diary/state/sync_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Apps Script giả có phần chặn bản cũ.
class _Gate implements SyncTransport {
  _Gate(this.min, this.build, {this.wipe = false});
  int min;
  final int build;
  final bool wipe;
  final actions = <String>[];

  @override
  Future<Map<String, Object?>> call(String a,
      [Map<String, Object?> b = const {}]) async {
    actions.add(a);
    if (wipe && a == 'pull') {
      return {'tables': <String, Object?>{}, 'cursor': 0, 'device': {'wipe': true}};
    }
    if (build < min) throw OldAppException('Bản app đã cũ', min);
    return a == 'pull'
        ? {'version': '1.19.0', 'cursor': 5, 'tables': <String, Object?>{}}
        : {'stale': <Object?>[], 'rejected': <Object?>[]};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SharedPreferences prefs;
  late _Gate server;

  ProviderContainer make({int build = 88, bool dev = false}) {
    final c = ProviderContainer(overrides: [
      appDatabaseProvider.overrideWithValue(db),
      sharedPreferencesProvider.overrideWithValue(prefs),
      appGateProvider.overrideWithValue(AppGate(build: build, dev: dev)),
      syncTransportFactoryProvider.overrideWithValue((_) => server),
    ]);
    addTearDown(c.dispose);
    c.read(appLockProvider);
    return c;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    server = _Gate(0, 88);
  });

  Future<String> addShift(ProviderContainer c) =>
      c.read(shiftRepositoryProvider).create(ShiftInput(
          workTypes: const [], title: 'Ca', date: DateTime(2026, 12, 1)));
  Future<void> connect() async {
    final c = make();
    final s = c.read(settingsRepositoryProvider);
    await s.set(SyncService.kUrl, 'https://x');
    await s.set(SyncService.kKey, 'k');
    c.dispose();
  }

  test('số bản trong mã khớp pubspec.yaml', () {
    final v = RegExp(r'^version: .*\+(\d+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!;
    expect(kBuildNumber, int.parse(v[1]!));
  });

  test('gửi số bản kèm mọi lần gọi, đọc được mã OLD_APP', () async {
    Map<String, Object?>? sent;
    final t = HttpSyncTransport(
      url: 'https://x/exec',
      key: 'k',
      extra: const AppGate(build: 88).body,
      client: MockClient((r) async {
        sent = (jsonDecode(r.body) as Map).cast();
        return http.Response(
            '{"ok":false,"error":"cu","code":"OLD_APP","minBuild":89}', 200);
      }),
    );
    await expectLater(t.call('push', {'ops': <Object?>[]}),
        throwsA(isA<OldAppException>().having((e) => e.minBuild, 'min', 89)));
    expect((sent!['build'], sent!.containsKey('dev')), (88, false));
  });

  test('Sheet từ chối: khóa ghi, giữ hàng đợi; lên bản mới thì mở và đẩy',
      () async {
    await connect();
    final a = make();
    await addShift(a);
    server = _Gate(89, 88);
    expect((await a.read(syncServiceProvider.notifier).syncNow()).ok, isFalse);
    expect(a.read(appLockProvider).locked, isTrue);
    await expectLater(addShift(a), throwsA(isA<OldAppWriteException>()));
    expect(a.read(appLockProvider).attempts, 1);
    await expectLater(BackupService(db).restore('{}'),
        throwsA(isA<OldAppWriteException>()));
    final s = a.read(settingsRepositoryProvider);
    await expectLater(
        s.set('garden.lat', 1), throwsA(isA<OldAppWriteException>()));
    await s.set('ui.x', 1); // cài đặt riêng của máy vẫn đổi được
    expect(await db.select(db.shifts).get(), hasLength(1));
    expect(await db.select(db.outbox).get(), isNotEmpty);
    a.dispose();

    // Mở lại app khi mất mạng: vẫn khóa.
    final b = make();
    expect(b.read(appLockProvider).locked, isTrue);
    b.dispose();

    server = _Gate(89, 89);
    final c = make(build: 89);
    expect(c.read(appLockProvider).locked, isFalse);
    await addShift(c);
    expect((await c.read(syncServiceProvider.notifier).syncNow()).ok, isTrue);
    expect(await db.select(db.outbox).get(), isEmpty);
  });

  test('Apps Script tắt chặn: đồng bộ được là mở khóa', () async {
    await connect();
    server = _Gate(89, 88);
    final a = make();
    await a.read(syncServiceProvider.notifier).syncNow();
    expect(a.read(appLockProvider).locked, isTrue);
    server.min = 0;
    await a.read(syncServiceProvider.notifier).syncNow();
    expect(a.read(appLockProvider).locked, isFalse);
  });

  test('bản phát hành mới khóa ghi; bản chạy thử không bao giờ khóa', () async {
    final a = make();
    a.read(appLockProvider.notifier).releaseSeen(89);
    expect(a.read(appLockProvider).locked, isTrue);
    a.read(appLockProvider.notifier).releaseSeen(0);
    expect(a.read(appLockProvider).locked, isFalse);
    a.read(appLockProvider.notifier).requireByServer(99);
    a.dispose();
    final d = make(dev: true);
    expect(d.read(appLockProvider).locked, isFalse);
    await addShift(d);
  });

  test('bản cũ còn dữ liệu chờ vẫn nhận lệnh xóa từ xa', () async {
    final a = make();
    await addShift(a);
    final r = await SyncEngine(
        db: db,
        transport: _Gate(89, 88, wipe: true),
        device: const {'id': 'm'}).sync();
    expect((r.minBuild, r.wipeRequested), (89, true));
  });
}
