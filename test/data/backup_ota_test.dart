import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/image_repository.dart';
import 'package:farm_diary/data/repositories/settings_repository.dart';
import 'package:farm_diary/data/system/backup_service.dart';
import 'package:farm_diary/data/system/ota_service.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/image_compress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('Sao lưu / phục hồi', () {
    late AppDatabase a;
    late AppDatabase b;
    setUp(() {
      a = AppDatabase(NativeDatabase.memory());
      b = AppDatabase(NativeDatabase.memory());
    });
    tearDown(() async {
      await a.close();
      await b.close();
    });

    Future<String> seed() async {
      await a.into(a.plots).insert(PlotsCompanion.insert(
          id: 'p1', name: 'Lô A', treeCount: const Value(120)));
      final blob = await ImageRepository(a).put(CompressedImage(
          full: Uint8List.fromList([1, 2, 3, 4]),
          thumb: Uint8List.fromList([9]),
          width: 2,
          height: 2));
      await a.into(a.items).insert(ItemsCompanion.insert(
            id: 'i1',
            kind: StockKind.supply,
            name: 'Dây buộc',
            unit: 'cuộn',
            qtyOnHand: const Value(5),
            lastInDate: Value(DateTime(2026, 11, 5)),
            images: Value([
              {'id': 'x', 'name': 'a.jpg', 'local': blob}
            ]),
          ));
      final s = SettingsRepository(a);
      await s.set('garden.lat', 12.6);
      await s.set('sys.sync.key', 'BI-MAT');
      await s.set('sys.sync.url', 'https://script.example/exec');
      return blob;
    }

    test('xuất rồi nhập sang máy khác: đủ dữ liệu, cột cục bộ, ảnh', () async {
      final blob = await seed();
      final json = await BackupService(a).export();
      expect(json.contains('BI-MAT'), isFalse); // không chứa mã khóa
      expect(json.contains('script.example'), isFalse);
      final info = BackupService.inspect(json);
      expect(info.rows, greaterThan(3));

      // Máy đích có dữ liệu cũ + cấu hình đồng bộ riêng.
      await b.into(b.plots).insert(PlotsCompanion.insert(id: 'old', name: 'Cũ'));
      await SettingsRepository(b).set('sys.sync.key', 'KHOA-MAY-B');
      await SettingsRepository(b).set('sys.sync.cursor', 123456);

      final r = await BackupService(b).restore(json);
      expect(r.rows, info.rows);
      final plots = await b.select(b.plots).get();
      expect(plots.map((p) => p.id), ['p1']);
      final item = await b.select(b.items).getSingle();
      expect(item.qtyOnHand, 5);
      expect(item.lastInDate, DateTime(2026, 11, 5));
      expect((item.images.single as Map)['local'], blob);
      expect((await ImageRepository(b).full(blob))!.toList(), [1, 2, 3, 4]);
      expect(await SettingsRepository(b).get<num>('garden.lat'), 12.6);
      // Cấu hình đồng bộ của máy đích giữ nguyên.
      expect(await SettingsRepository(b).get<String>('sys.sync.key'), 'KHOA-MAY-B');
      // Mốc tải bị xóa → lần đồng bộ sau tải lại toàn bộ Sheet.
      expect(await SettingsRepository(b).get<num>('sys.sync.cursor'), isNull);
      // Hàng đợi: mọi bản ghi vào outbox để đồng bộ lại.
      final q = await b.select(b.outbox).get();
      expect(q.map((o) => o.targetTable).toSet(), {'plots', 'items'});
    });

    test('không kèm ảnh: nhẹ hơn, không có image_blobs', () async {
      await seed();
      final full = await BackupService(a).export();
      final light = await BackupService(a).export(images: false);
      expect(light.length, lessThan(full.length));
      expect((jsonDecode(light)['tables'] as Map).containsKey('image_blobs'), isFalse);
    });

    test('xóa sạch máy: mọi bảng + cấu hình đồng bộ, chỉ giữ ui.*', () async {
      await b.into(b.plots).insert(PlotsCompanion.insert(id: 'p', name: 'Lô'));
      await b.into(b.outbox).insert(
          OutboxCompanion.insert(targetTable: 'plots', rowId: 'p'));
      final s = SettingsRepository(b);
      await s.set('sys.sync.url', 'https://x');
      await s.set('sys.sync.key', 'K');
      await s.set('sys.sync.cursor', 5);
      await s.set('garden.lat', 12.6);
      await s.set('ui.theme', 'dark');
      final svc = BackupService(b);
      final p = await svc.wipePreview();
      expect(p.pending, greaterThanOrEqualTo(1));
      expect(p.rows, greaterThan(5));
      await svc.wipeAll();
      expect(await b.select(b.plots).get(), isEmpty);
      expect(await b.select(b.outbox).get(), isEmpty);
      expect(await s.get<String>('sys.sync.url'), isNull);
      expect(await s.get<String>('sys.sync.key'), isNull);
      expect(await s.get<num>('garden.lat'), isNull);
      expect(await s.get<String>('ui.theme'), 'dark');
      final left = await b.select(b.settings).get();
      expect(left.every((r) => r.id.startsWith('ui.')), isTrue);
      expect((await svc.wipePreview()).rows, left.length);
    });

    test('file sai: báo lỗi, không đụng dữ liệu', () async {
      await b.into(b.plots).insert(PlotsCompanion.insert(id: 'keep', name: 'Giữ'));
      await expectLater(BackupService(b).restore('không phải json'),
          throwsA(isA<BackupException>()));
      await expectLater(BackupService(b).restore('{"format":"khac","tables":{}}'),
          throwsA(isA<BackupException>()));
      expect((await b.select(b.plots).get()).single.id, 'keep');
    });
  });

  group('Cập nhật OTA', () {
    final src = Uri.parse('https://farm-diary.pages.dev/app/version.json');

    test('đọc version.json, đổi apk tương đối thành tuyệt đối', () {
      final i = AppUpdateInfo.parse(
          '{"version":"0.2.0","build":7,"apk":"farm-diary-7.apk","notes":["Thêm A","Sửa B"]}',
          src)!;
      expect(i.build, 7);
      expect(i.apk, 'https://farm-diary.pages.dev/app/farm-diary-7.apk');
      expect(i.notes, 'Thêm A\nSửa B');
      expect(AppUpdateInfo.parse('{"build":"x"}', src), isNull);
      expect(AppUpdateInfo.parse('rác', src), isNull);
    });

    test('chỉ báo khi build cao hơn bản đang cài', () async {
      final client = MockClient((r) async => http.Response(
          '{"version":"0.2.0","build":3,"apk":"https://x.example/a.apk"}', 200));
      final c = UpdateChecker(client: client, source: src);
      expect(await c.check(2), isNotNull);
      expect(await c.check(3), isNull);
      expect(await c.check(9), isNull);
    });

    test('lỗi máy chủ ném ngoại lệ để nút Kiểm tra báo lại', () async {
      final c = UpdateChecker(
          client: MockClient((r) async => http.Response('', 404)), source: src);
      await expectLater(c.check(1), throwsException);
    });
  });
}