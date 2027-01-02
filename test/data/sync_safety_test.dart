// Chống lặp / mất dữ liệu khi đồng bộ nhiều máy (2.37.0).
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/db_writes.dart';
import 'package:farm_diary/data/repositories/farm_queries.dart';
import 'package:farm_diary/data/repositories/guide_repository.dart';
import 'package:farm_diary/data/repositories/money_repository.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/sync/sync_engine.dart';
import 'package:farm_diary/data/sync/sync_transport.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/services/shift_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sheet giả theo đúng cách Code.gs ghi / đọc (mốc syncedAt tăng dần).
class _Sheet implements SyncTransport {
  final tables = <String, Map<String, Map<String, Object?>>>{};
  String version = '1.18.0';
  int _tick = 0;
  final refuse = <String>{};
  Future<void> Function(String action, Map<String, Object?> body)? onCall;

  @override
  Future<Map<String, Object?>> call(String action,
      [Map<String, Object?> body = const {}]) async {
    await onCall?.call(action, body);
    switch (action) {
      case 'push':
        final stale = <Object?>[];
        final rejected = <Object?>[];
        for (final op in (body['ops'] as List).cast<Map<String, Object?>>()) {
          final name = '${op['table']}';
          if (refuse.contains(name)) {
            rejected.add({'table': name, 'reason': 'Bảng không tồn tại'});
            continue;
          }
          final t = tables.putIfAbsent(name, () => {});
          final rec = (jsonDecode(jsonEncode(op['record'])) as Map)
              .cast<String, Object?>();
          final old = t['${rec['id']}'];
          if (old != null && (old['updatedAt'] as int) > (rec['updatedAt'] as int)) {
            stale.add({'table': name, 'record': old});
            continue;
          }
          final row = {...?old, ...rec, 'syncedAt': ++_tick};
          if (name == 'labor') {
            // Sheet cũ không có cột; có cột thì ô trống đọc ra chuỗi rỗng.
            if (version == '1.17.0') {
              row.remove('paidBy');
            } else {
              row['paidBy'] ??= '';
            }
          }
          t['${rec['id']}'] = row;
        }
        return {'stale': stale, 'rejected': rejected};
      case 'pull':
        final since = (body['since'] as num).toInt();
        return {
          'version': version,
          'cursor': _tick,
          'tables': {
            for (final t in tables.entries)
              t.key: [
                for (final r in t.value.values)
                  if ((r['syncedAt'] as int) > since) r,
              ],
          },
        };
      case 'uploadImage':
        if ('${body['name']}'.startsWith('to')) throw SyncException('Ảnh quá lớn');
        return {'fileId': 'f_${body['id']}', 'thumbId': 't_${body['id']}'};
      case 'getImage':
        if ('${body['fileId']}'.contains('mat')) throw SyncException('Không có tệp');
        return {'dataBase64': base64Encode([1, 2, 3])};
    }
    throw SyncException('action lạ: $action');
  }
}

class _Phone {
  _Phone(_Sheet sheet) : db = AppDatabase(NativeDatabase.memory()) {
    writes = DbWrites(db);
    shifts = ShiftRepository(db, writes, StockRepository(db, writes));
    money = MoneyRepository(db, writes);
    engine = SyncEngine(db: db, transport: sheet);
    addTearDown(db.close);
  }
  final AppDatabase db;
  late final DbWrites writes;
  late final ShiftRepository shifts;
  late final MoneyRepository money;
  late final SyncEngine engine;

  Future<void> blob(String id) => db.into(db.imageBlobs).insert(
      ImageBlobsCompanion.insert(
          id: id, full: Uint8List.fromList([1]), thumb: Uint8List.fromList([1]),
          width: 1, height: 1));

  Future<List<Map<String, Object?>>> images(String id) async =>
      (jsonDecode((await db.customSelect('SELECT images FROM shifts WHERE id = ?',
              variables: [Variable.withString(id)]).getSingle())
          .read<String>('images')) as List)
          .cast<Map<String, Object?>>();

  Future<void> setImages(String id, List<Map<String, Object?>> v) =>
      db.customUpdate('UPDATE shifts SET images = ? WHERE id = ?', variables: [
        Variable.withString(jsonEncode(v)),
        Variable.withString(id),
      ]);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late _Sheet sheet;
  setUp(() => sheet = _Sheet());

  ShiftInput input([List<LaborInput> labor = const [
    LaborInput(worker: 'Cô Bảy', unitPrice: 250000, note: 'làm sớm'),
  ]]) =>
      ShiftInput(
          workTypes: const [],
          title: 'Ca',
          date: DateTime.now(),
          status: ShiftStatus.done,
          labor: labor);
  // Hai lần ghi liên tiếp phải khác mốc thời gian (mili-giây).
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 5));

  group('Công của ca', () {
    test('sửa ca giữ nguyên mã dòng công và ghi chú', () async {
      final p = _Phone(sheet);
      final id = await p.shifts.create(input());
      final before = (await p.shifts.labor(id)).single;
      await p.shifts.update(id, await p.shifts.inputOf(id));
      final after = (await p.shifts.labor(id)).single;
      expect(after.id, before.id);
      expect(after.note, 'làm sớm');
    });

    test('sửa ca đã trả công không nhân đôi; đổi tiền thì báo lỗi', () async {
      final p = _Phone(sheet);
      final id = await p.shifts.create(input());
      final l = (await p.shifts.labor(id)).single;
      final pay = await p.money
          .pay(worker: 'Cô Bảy', date: DateTime.now(), laborIds: [l.id]);
      await p.shifts.update(id, await p.shifts.inputOf(id));
      expect((await p.shifts.labor(id)).single.paidBy, pay);
      for (final bad in const [
        [LaborInput(worker: 'Cô Bảy', unitPrice: 300000)],
        <LaborInput>[],
      ]) {
        await expectLater(
            p.shifts.update(id, input(bad)), throwsA(isA<ShiftRuleException>()));
      }
      expect((await p.shifts.labor(id)).single.amount, 250000);
      // Thêm một công mới cho cùng người vẫn được.
      await p.shifts.update(
          id,
          input(const [
            LaborInput(worker: 'Cô Bảy', unitPrice: 250000),
            LaborInput(worker: 'Cô Bảy', unitPrice: 100000),
          ]));
      expect(await p.shifts.labor(id), hasLength(2));
    });

    test('đổi giá, bỏ người, thêm người', () async {
      final p = _Phone(sheet);
      final id = await p.shifts.create(input(const [
        LaborInput(worker: 'A', unitPrice: 100),
        LaborInput(worker: 'B', unitPrice: 100),
      ]));
      final a = (await p.shifts.labor(id)).firstWhere((l) => l.worker == 'A');
      await p.shifts.update(
          id,
          input(const [
            LaborInput(worker: 'C', unitPrice: 50),
            LaborInput(worker: 'A', unitPrice: 120, units: 2),
          ]));
      final now = await p.shifts.labor(id);
      expect({for (final l in now) l.worker: l.amount}, {'A': 240, 'C': 50});
      expect(now.firstWhere((l) => l.worker == 'A').id, a.id);
    });

    test('hai máy cùng sửa một ca: không nhân đôi công', () async {
      final a = _Phone(sheet), b = _Phone(sheet);
      final id = await a.shifts.create(input());
      await a.engine.sync();
      await b.engine.sync();
      await tick();
      await a.shifts.update(id,
          input(const [LaborInput(worker: 'Cô Bảy', unitPrice: 260000)]));
      await tick();
      await b.shifts.update(id,
          input(const [LaborInput(worker: 'Cô Bảy', unitPrice: 270000)]));
      for (final p in [a, b, a, b]) {
        expect((await p.engine.sync()).problems, isEmpty);
      }
      for (final p in [a, b]) {
        expect((await p.shifts.labor(id)).single.amount, 270000);
      }
    });
  });

  group('Đã trả công giữa các máy', () {
    test('máy khác thấy đã trả; xóa phiếu thì mở lại', () async {
      final a = _Phone(sheet), b = _Phone(sheet);
      final id = await a.shifts.create(input());
      final l = (await a.shifts.labor(id)).single;
      final pay = await a.money.pay(
          worker: 'Cô Bảy', date: DateTime.now(), laborIds: [l.id], debt: 7000);
      await a.engine.sync();
      await a.engine.sync();
      await b.engine.sync();
      expect((await b.shifts.labor(id)).single.paidBy, pay);
      expect((await b.db.select(b.db.payments).getSingle()).debt, 7000);
      await tick();
      await b.money.deletePayment(pay);
      await b.engine.sync();
      await a.engine.sync();
      expect((await a.shifts.labor(id)).single.paidBy, isNull);
    });

    test('dữ liệu cũ: nâng Apps Script xong mới đẩy cờ, không mất cờ', () async {
      sheet.version = '1.17.0';
      final a = _Phone(sheet), b = _Phone(sheet);
      final id = await a.shifts.create(input());
      final l = (await a.shifts.labor(id)).single;
      final pay = await a.money
          .pay(worker: 'Cô Bảy', date: DateTime.now(), laborIds: [l.id]);
      expect((await a.engine.sync()).problems.single, contains('1.18.0'));
      await b.engine.sync();
      expect((await b.shifts.labor(id)).single.paidBy, isNull);
      sheet.version = '1.18.0';
      // Máy khác sửa dòng công khi chưa biết đã trả.
      await tick();
      await b.shifts.update(id,
          input(const [LaborInput(worker: 'Cô Bảy', unitPrice: 250000, note: 'x')]));
      await b.engine.sync();
      await tick();
      for (final p in [a, a, b]) {
        expect((await p.engine.sync()).problems, isEmpty);
      }
      for (final p in [a, b]) {
        final x = (await p.shifts.labor(id)).single;
        expect((x.paidBy, x.note), (pay, 'x'));
      }
    });
  });

  group('Hàng đợi', () {
    test('Sheet từ chối: giữ lại và gửi lại, không chặn dòng khác', () async {
      final a = _Phone(sheet);
      sheet.refuse.add('labor');
      final id = await a.shifts.create(input());
      expect((await a.engine.sync()).problems, isNotEmpty);
      expect(sheet.tables['shifts'], contains(id));
      expect((await a.db.select(a.db.outbox).get()).single.targetTable, 'labor');
      sheet.refuse.clear();
      expect((await a.engine.sync()).problems, isEmpty);
      expect(sheet.tables['labor'], hasLength(1));
      expect(await a.db.select(a.db.outbox).get(), isEmpty);
    });

    test('sửa tiếp trong lúc gửi bản cũ: giữ bản mới trên máy', () async {
      final a = _Phone(sheet), b = _Phone(sheet);
      final id = await a.shifts.create(input());
      await a.engine.sync();
      await b.engine.sync();
      await tick();
      await a.shifts.saveTemplate(id, 'cũ');
      await tick();
      await b.shifts.saveTemplate(id, 'máy B');
      await b.engine.sync();
      await tick();
      var once = true;
      sheet.onCall = (action, _) async {
        if (action == 'push' && once) {
          once = false;
          await a.shifts.saveTemplate(id, 'mới nhất');
        }
      };
      await a.engine.sync();
      sheet.onCall = null;
      await a.engine.sync();
      expect((await a.shifts.shift(id)).tplName, 'mới nhất');
      expect(sheet.tables['shifts']![id]!['tplName'], 'mới nhất');
    });

    test('dòng đã xóa mà Sheet đã dọn: kiểm tra đồng bộ không báo lệch', () async {
      final a = _Phone(sheet);
      final id = await a.shifts.create(input());
      await a.shifts.delete(id);
      await a.engine.sync();
      sheet.tables.clear();
      expect((await a.engine.check()).ok, isTrue);
    });
  });

  group('Ảnh', () {
    test('thêm ảnh trong lúc đang đẩy: không mất ảnh vừa thêm', () async {
      final a = _Phone(sheet);
      final id = await a.shifts.create(input(const []));
      await a.blob('b1');
      await a.setImages(id, [{'id': '1', 'local': 'b1', 'name': 'a'}]);
      sheet.onCall = (action, _) async {
        if (action == 'uploadImage') {
          await a.setImages(id, [
            {'id': '1', 'local': 'b1', 'name': 'a'},
            {'id': '2', 'local': 'b2', 'name': 'b'},
          ]);
        }
      };
      await a.engine.uploadPendingImages();
      final im = await a.images(id);
      expect(im.map((e) => e['id']), ['1', '2']);
      expect(im.first['fileId'], 'f_1');
    });

    test('xóa ảnh trong lúc đang tải: ảnh không sống lại', () async {
      final a = _Phone(sheet);
      final id = await a.shifts.create(input(const []));
      await a.setImages(id, [
        {'id': '1', 'fileId': 'x1'},
        {'id': '2', 'fileId': 'x2'},
      ]);
      sheet.onCall = (action, _) async {
        if (action == 'getImage') {
          await a.setImages(id, [{'id': '2', 'fileId': 'x2'}]);
        }
      };
      await a.engine.downloadMissingImages(parallel: 1);
      final im = await a.images(id);
      expect(im.single['id'], '2');
      expect(im.single['local'], 'img_dl_x2');
      expect(await a.db.select(a.db.imageBlobs).get(), hasLength(1));
    });

    test('một ảnh lỗi không chặn ảnh khác', () async {
      final a = _Phone(sheet);
      final id = await a.shifts.create(input(const []));
      await a.blob('b1');
      await a.blob('b2');
      await a.setImages(id, [
        {'id': '1', 'local': 'b1', 'name': 'to'},
        {'id': '2', 'local': 'b2', 'name': 'nho'},
        {'id': '3', 'fileId': 'mat'},
        {'id': '4', 'fileId': 'con'},
      ]);
      final r = await a.engine.sync(autoDownload: 20);
      expect(r.error, isNull);
      expect((r.imagesUp, r.imagesDown), (1, 1));
      expect(r.problems, hasLength(2));
      // Ảnh không còn trên Drive: lần sau không thử lại nữa.
      expect((await a.engine.sync(autoDownload: 20)).problems, hasLength(1));
    });
  });

  test('hai máy cùng nạp mẫu cẩm nang: không trùng mục', () async {
    final a = _Phone(sheet), b = _Phone(sheet);
    final n = await GuideRepository(a.db, a.writes).seedIfEmpty();
    await GuideRepository(b.db, b.writes).seedIfEmpty();
    for (final p in [a, b, a]) {
      await p.engine.sync();
    }
    expect(sheet.tables['stage_guides'], hasLength(n));
    expect(await a.db.select(a.db.stageGuides).get(), hasLength(n));
  });

  test('tải nhiều dòng: màn hình không phải tính lại theo từng dòng', () async {
    final a = _Phone(sheet), b = _Phone(sheet);
    for (var i = 0; i < 40; i++) {
      await a.shifts.create(input());
    }
    await a.engine.sync();
    var n = 0;
    final sub = FarmQueries(b.db).watchShifts().listen((_) => n++);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    n = 0;
    await b.engine.sync();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await sub.cancel();
    expect(n, lessThan(6));
  });
}
