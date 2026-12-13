import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/image_repository.dart';
import 'package:farm_diary/data/sync/device_registry.dart';
import 'package:farm_diary/data/sync/sync_codec.dart';
import 'package:farm_diary/data/sync/sync_engine.dart';
import 'package:farm_diary/data/sync/sync_transport.dart';
import 'package:farm_diary/domain/models/shift.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/image_compress.dart';
import 'package:flutter_test/flutter_test.dart';

/// Máy chủ giả: nhớ bản ghi theo bảng, phát hiện bản cũ (stale), phân trang.
class FakeServer implements SyncTransport {
  final tables = <String, Map<String, Map<String, Object?>>>{};
  final calls = <String>[];
  final pushBatches = <int>[];
  final images = <String, String>{};
  bool failNext = false;

  /// Phiên bản Apps Script trả về khi tải (null = bản cũ, không có cột status).
  String? version;

  /// Danh sách máy (Apps Script 1.16.0).
  final devices = <String, Map<String, Object?>>{};

  @override
  Future<Map<String, Object?>> call(String action,
      [Map<String, Object?> body = const {}]) async {
    calls.add(action);
    if (failNext) {
      failNext = false;
      throw SyncException('mất mạng', offline: true);
    }
    switch (action) {
      case 'push':
        final ops = (body['ops'] as List).cast<Map<String, Object?>>();
        pushBatches.add(ops.length);
        final stale = <Map<String, Object?>>[];
        for (final op in ops) {
          final t = tables.putIfAbsent('${op['table']}', () => {});
          final rec = (op['record'] as Map).cast<String, Object?>();
          final old = t['${rec['id']}'];
          if (old != null && (old['updatedAt'] as int) > (rec['updatedAt'] as int)) {
            stale.add({'table': op['table'], 'record': old});
          } else {
            t['${rec['id']}'] = rec;
          }
        }
        return {'applied': ops.length - stale.length, 'skipped': 0, 'stale': stale, 'rejected': []};
      case 'pull':
        final since = (body['since'] as num).toInt();
        final out = <String, List<Map<String, Object?>>>{};
        var cursor = since;
        tables.forEach((table, rows) {
          for (final r in rows.values) {
            final at = r['updatedAt'] as int;
            if (at > since) {
              (out[table] ??= []).add(r);
              if (at > cursor) cursor = at;
            }
          }
        });
        // Apps Script 1.16.0: ghi máy gửi kèm, trả lệnh xóa nếu có.
        Map<String, Object?>? dev;
        if (body['device'] case final Map<Object?, Object?> d) {
          final id = '${d['id']}';
          final cur = devices[id] ?? {'id': id, 'firstSeen': 1};
          devices[id] = {...cur, ...d.cast<String, Object?>(), 'lastSeen': 2};
          dev = {'wipe': devices[id]!['wipe'] == true};
        }
        // Đúng dạng Code12.gs: {tables: {bảng: [bản ghi]}, cursor}.
        return {
          'tables': out,
          'cursor': cursor,
          if (version != null) 'version': version,
          if (dev != null) 'device': dev,
        };
      case 'listDevices':
        return {'devices': devices.values.toList()};
      case 'wipeDevice':
        final d = devices['${body['id']}'];
        if (d == null) throw SyncException('Không tìm thấy máy này trong danh sách');
        if (body['on'] == true) {
          d['wipe'] = true;
          d['wipeAt'] = 3;
        } else {
          d.remove('wipe');
        }
        return {'devices': devices.values.toList()};
      case 'forgetDevice':
        devices.remove('${body['id']}');
        return {'devices': devices.values.toList()};
      case 'uploadImage':
        final id = 'drive_${images.length + 1}';
        images[id] = body['dataBase64'] as String;
        return {'fileId': id, 'thumbId': 't_$id', 'size': 1};
      case 'getImage':
        final d = images[body['fileId']] ?? images['${body['fileId']}'.replaceFirst('t_', '')];
        return {'mime': 'image/jpeg', 'dataBase64': d};
    }
    throw SyncException('action lạ');
  }
}

class _OldScript implements SyncTransport {
  @override
  Future<Map<String, Object?>> call(String action,
          [Map<String, Object?> body = const {}]) async =>
      throw SyncException('Action không hợp lệ: $action');
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late FakeServer server;
  late SyncEngine engine;
  final clock = DateTime(2026, 11, 30, 10);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    server = FakeServer();
    engine = SyncEngine(db: db, transport: server, clock: () => clock);
  });
  tearDown(() => db.close());

  Future<void> queue(String table, String id) => db.into(db.outbox).insert(
        OutboxCompanion.insert(targetTable: table, rowId: id),
        mode: InsertMode.insertOrReplace,
      );

  Future<void> addPlot(String id, String name, DateTime at) async {
    await db.into(db.plots).insert(PlotsCompanion.insert(
        id: id, name: name, updatedAt: Value(at), treeCount: const Value(50)));
    await queue('plots', id);
  }

  test('danh sách máy: ghi máy khi tải, lệnh xóa → đẩy hết rồi báo wipeRequested',
      () async {
    final dev = {'id': 'dev_a', 'name': 'S24', 'platform': 'Android', 'app': '2.15.0+56'};
    final a = SyncEngine(db: db, transport: server, clock: () => clock, device: dev);
    final b = SyncEngine(
        db: db,
        transport: server,
        clock: () => clock,
        device: const {'id': 'dev_b', 'name': 'Tab S9', 'platform': 'Android'});
    expect((await a.sync()).wipeRequested, isFalse);
    await b.sync();
    final reg = DeviceRegistry(server);
    final list = await reg.list();
    expect(list.map((d) => d.name).toSet(), {'S24', 'Tab S9'});
    expect(list.firstWhere((d) => d.id == 'dev_a').app, '2.15.0+56');

    // Ra lệnh xóa máy A; máy A còn 1 thay đổi chưa đẩy.
    final after = await reg.setWipe('dev_a', on: true);
    expect(after.firstWhere((d) => d.id == 'dev_a').wipe, isTrue);
    await addPlot('p9', 'Lô chưa đẩy', DateTime(2026, 11, 29));
    final r = await a.sync();
    expect(r.wipeRequested, isTrue);
    expect(server.tables['plots']!.containsKey('p9'), isTrue); // đã đẩy trước khi xóa
    // Hủy lệnh → hết báo; bỏ khỏi danh sách.
    await reg.setWipe('dev_a', on: false);
    expect((await a.sync()).wipeRequested, isFalse);
    expect((await reg.forget('dev_b')).map((d) => d.id), ['dev_a']);
  });

  test('dòng Sheet thiếu cột bắt buộc (phiếu kho không có qty / date): không báo lỗi',
      () async {
    server.version = '1.16.0';
    server.tables['stock_moves'] = {
      // Còn dùng: qty trống → 0, date trống → ngày cập nhật.
      'sm_x': {
        'id': 'sm_x',
        'itemId': 'i1',
        'type': 'nhap',
        'qty': null,
        'date': null,
        'updatedAt': DateTime(2026, 11, 21, 9).millisecondsSinceEpoch,
        'deleted': false,
      },
      // Đã xóa, chỉ còn id: máy chưa từng có → bỏ qua, không lưu.
      'sm_y': {
        'id': 'sm_y',
        'updatedAt': DateTime(2026, 11, 21).millisecondsSinceEpoch,
        'deleted': true,
      },
    };
    final r = await engine.sync();
    expect(r.problems, isEmpty);
    final row = await db
        .customSelect("SELECT qty, date FROM stock_moves WHERE id = 'sm_x'")
        .getSingle();
    expect(row.read<double>('qty'), 0);
    expect(row.read<DateTime>('date'), DateTime(2026, 11, 21));
    final y = await db
        .customSelect("SELECT id FROM stock_moves WHERE id = 'sm_y'")
        .get();
    expect(y, isEmpty);
  });

  test('Apps Script cũ chưa có danh sách máy: báo cần bản 1.16.0', () async {
    final old = _OldScript();
    await expectLater(
        DeviceRegistry(old).list(),
        throwsA(isA<SyncException>().having(
            (e) => e.message, 'message', contains('1.16.0'))));
  });

  test('đẩy hàng đợi: ghi đúng tên trường, xóa outbox, đánh dấu syncedAt', () async {
    await addPlot('p1', 'Lô A', DateTime(2026, 11, 29));
    final r = await engine.sync();
    expect(r.ok, isTrue);
    expect(r.pushed, 1);
    final rec = server.tables['plots']!['p1']!;
    expect(rec['name'], 'Lô A');
    expect(rec['treeCount'], 50);
    expect(rec['deleted'], false);
    expect(rec['updatedAt'], DateTime(2026, 11, 29).millisecondsSinceEpoch);
    expect(rec.containsKey('createdAt'), isFalse);
    expect(await db.select(db.outbox).get(), isEmpty);
    final row = await (db.select(db.plots)).getSingle();
    expect(row.syncedAt, isNotNull);
  });

  test('lô tối đa 200 bản ghi', () async {
    await db.batch((b) {
      for (var i = 0; i < 450; i++) {
        b.insert(db.plots,
            PlotsCompanion.insert(id: 'p$i', name: 'Lô $i'));
        b.insert(db.outbox,
            OutboxCompanion.insert(targetTable: 'plots', rowId: 'p$i'));
      }
    });
    final r = await engine.sync();
    expect(r.pushed, 450);
    expect(server.pushBatches, [200, 200, 50]);
  });

  test('bản stale của server ghi đè ngược về máy', () async {
    server.tables['plots'] = {
      'p1': {
        'id': 'p1',
        'name': 'Tên trên server',
        'treeCount': 99,
        'updatedAt': DateTime(2026, 11, 30).millisecondsSinceEpoch,
        'deleted': false,
      },
    };
    await addPlot('p1', 'Tên cũ ở máy', DateTime(2026, 11, 1));
    final r = await engine.sync();
    expect(r.stale, 1);
    expect(r.pushed, 0);
    final row = await db.select(db.plots).getSingle();
    expect(row.name, 'Tên trên server');
    expect(row.treeCount, 99);
  });

  test('tải về: ngày, bool, giữ cột cục bộ, không đẩy ngược', () async {
    // Máy đã có phiếu kho + mặt hàng với cột cục bộ.
    await db.into(db.items).insert(ItemsCompanion.insert(
          id: 'i1',
          kind: StockKind.pesticide,
          name: 'Aliette',
          unit: 'gói',
          qtyOnHand: const Value(7),
          avgCost: const Value(123),
          updatedAt: Value(DateTime(2026, 11, 1)),
        ));
    server.tables['items'] = {
      'i1': {
        'id': 'i1',
        'kind': 'phan_thuoc',
        'name': 'Aliette 80WG',
        'unit': 'gói',
        'updatedAt': DateTime(2026, 11, 20).millisecondsSinceEpoch,
        'deleted': false,
        'lastInDate': '2026-11-05',
      },
    };
    server.tables['seasons'] = {
      's1': {
        'id': 's1',
        'name': 'Vụ 2026',
        'startDate': '2026-01-01',
        'endDate': null,
        'updatedAt': DateTime(2026, 11, 21).millisecondsSinceEpoch,
        'deleted': false,
      },
    };
    final r = await engine.sync();
    expect(r.pulled, 2);
    final item = await db.select(db.items).getSingle();
    expect(item.name, 'Aliette 80WG');
    expect(item.qtyOnHand, 0); // tính lại từ phiếu kho (không có phiếu)
    expect(item.lastInDate, DateTime(2026, 11, 5));
    final s = await db.select(db.seasons).getSingle();
    expect(s.startDate, DateTime(2026, 1, 1));
    expect(await db.select(db.outbox).get(), isEmpty);
    expect(server.calls.where((c) => c == 'push'), isEmpty);
  });

  test('bản trên máy mới hơn thì giữ, không bị server cũ ghi đè', () async {
    await db.into(db.plots).insert(PlotsCompanion.insert(
        id: 'p1', name: 'Máy mới', updatedAt: Value(DateTime(2026, 11, 28))));
    server.tables['plots'] = {
      'p1': {
        'id': 'p1',
        'name': 'Server cũ',
        'updatedAt': DateTime(2026, 11, 2).millisecondsSinceEpoch,
        'deleted': false,
      },
    };
    await engine.sync();
    expect((await db.select(db.plots).getSingle()).name, 'Máy mới');
  });

  test('cursor: lần sau chỉ tải bản mới, đặt lại thì tải lại toàn bộ', () async {
    server.tables['plots'] = {
      for (var i = 1; i <= 5; i++)
        'p$i': {
          'id': 'p$i',
          'name': 'Lô $i',
          'updatedAt': DateTime(2026, 11, i).millisecondsSinceEpoch,
          'deleted': false,
        },
    };
    final r = await engine.sync();
    expect(r.pulled, 5);
    final r2 = await engine.sync();
    expect(r2.pulled, 0);
    server.tables['plots']!['p9'] = {
      'id': 'p9',
      'name': 'Lô mới',
      'updatedAt': DateTime(2026, 11, 20).millisecondsSinceEpoch,
      'deleted': false,
    };
    expect((await engine.sync()).pulled, 1);
    await engine.resetCursor();
    // Tải lại toàn bộ: hàng đã có đúng mốc thời gian thì không ghi lại.
    expect((await engine.sync()).pulled, 0);
    server.tables['plots']!['p1']!['updatedAt'] =
        DateTime(2026, 11, 21).millisecondsSinceEpoch;
    await engine.resetCursor();
    expect((await engine.sync()).pulled, 1);
  });

  test('cột JSON gửi dạng JSON thật, nhận lại: rỗng → null / {} đúng kiểu', () async {
    await db.into(db.shifts).insert(ShiftsCompanion.insert(
          id: 's1',
          date: DateTime(2026, 11, 25),
          title: 'Ca tưới',
          status: ShiftStatus.done,
          workTypes: const Value(['tuoi', 'phun_la']),
          updatedAt: Value(DateTime(2026, 11, 29)),
        ));
    await queue('shifts', 's1');
    await engine.sync();
    final sent = server.tables['shifts']!['s1']!;
    expect(sent['workTypes'], ['tuoi', 'phun_la']); // danh sách thật, không phải chuỗi
    expect(sent['date'], '2026-11-25');
    expect(sent['doing'], false);

    // Server trả `ser`/`mix` rỗng ([]) và `remind` rỗng → máy hiểu là không có.
    server.tables['shifts']!['s2'] = {
      'id': 's2',
      'date': '2026-11-26',
      'title': 'Ca khác',
      'workTypes': ['tuoi'],
      'plotIds': [],
      'images': [],
      'remind': [],
      'mix': [],
      'ser': [],
      'updatedAt': DateTime(2026, 11, 30).millisecondsSinceEpoch,
      'deleted': false,
    };
    await engine.sync();
    final s2 = await (db.select(db.shifts)..where((s) => s.id.equals('s2'))).getSingle();
    expect(s2.workTypes, ['tuoi']);
    expect(s2.ser, isNull);
    expect(s2.mix, isNull);
    expect(s2.remind, isEmpty);
  });
  test('trạng thái ca tính lại từ doing / som / nhắc ke_hoach', () async {
    final t = DateTime(2026, 11, 25).millisecondsSinceEpoch;
    server.tables['shifts'] = {
      'a': {'id': 'a', 'date': '2026-11-25', 'title': 'Ca A', 'doing': true, 'updatedAt': t, 'deleted': false},
      'b': {'id': 'b', 'date': '2026-11-26', 'title': 'Ca B', 'som': true, 'updatedAt': t, 'deleted': false},
      'c': {'id': 'c', 'date': '2026-12-01', 'title': 'Ca C', 'updatedAt': t, 'deleted': false},
      'd': {'id': 'd', 'date': '2026-11-20', 'title': 'Ca D', 'updatedAt': t, 'deleted': false},
    };
    server.tables['reminders'] = {
      'rm_c_plan': {
        'id': 'rm_c_plan',
        'type': 'ke_hoach',
        'fromShiftId': 'c',
        'status': 'cho',
        'dueDate': '2026-12-01',
        'updatedAt': t,
        'deleted': false,
      },
    };
    await engine.sync();
    final rows = {for (final s in await db.select(db.shifts).get()) s.id: s.status};
    expect(rows['a'], ShiftStatus.inProgress);
    expect(rows['b'], ShiftStatus.endedEarly);
    expect(rows['c'], ShiftStatus.planned);
    expect(rows['d'], ShiftStatus.done);
  });

  test('Apps Script 1.15+: trạng thái ca lấy đúng cột status, không suy ra',
      () async {
    server.version = '1.15.0';
    final t = DateTime(2026, 11, 25).millisecondsSinceEpoch;
    server.tables['shifts'] = {
      // Quá khứ nhưng Chưa làm: bản cũ sẽ suy thành Đã làm.
      'a': {'id': 'a', 'date': '2026-11-20', 'title': 'A', 'status': 'planned', 'updatedAt': t, 'deleted': false},
      // Đã làm dù nhắc kế hoạch còn "cho".
      'b': {'id': 'b', 'date': '2026-11-21', 'title': 'B', 'status': 'done', 'updatedAt': t, 'deleted': false},
      // Thiếu status (hàng cũ trên Sheet) → suy như trước.
      'c': {'id': 'c', 'date': '2026-11-22', 'title': 'C', 'doing': true, 'updatedAt': t, 'deleted': false},
    };
    server.tables['reminders'] = {
      'rm_b_plan': {'id': 'rm_b_plan', 'type': 'ke_hoach', 'fromShiftId': 'b', 'status': 'cho', 'dueDate': '2026-11-21', 'updatedAt': t, 'deleted': false},
    };
    await engine.sync();
    final rows = {for (final s in await db.select(db.shifts).get()) s.id: s};
    expect(rows['a']!.status, ShiftStatus.planned);
    expect(rows['b']!.status, ShiftStatus.done);
    expect(rows['c']!.status, ShiftStatus.inProgress);

    // Sửa trên máy → bản đẩy lên mang theo status.
    await (db.update(db.shifts)..where((s) => s.id.equals('a'))).write(
        ShiftsCompanion(
            status: const Value(ShiftStatus.done),
            updatedAt: Value(DateTime(2026, 11, 29))));
    await queue('shifts', 'a');
    await engine.sync();
    expect(server.tables['shifts']!['a']!['status'], 'done');
  });

  test('không nuốt lỗi: dòng ghi xuống máy hỏng → báo, giữ mốc để tải lại',
      () async {
    server.version = '1.15.0';
    final t = DateTime(2026, 11, 25).millisecondsSinceEpoch;
    server.tables['plots'] = {
      'p1': {'id': 'p1', 'name': 'Lô A', 'updatedAt': t, 'deleted': false},
      // Thiếu name (NOT NULL) → không ghi được.
      'p2': {'id': 'p2', 'name': null, 'updatedAt': t, 'deleted': false},
    };
    final r = await engine.sync();
    expect(r.ok, isTrue);
    expect(r.clean, isFalse);
    expect(r.problems.single, startsWith('plots/p2'));
    expect(await db.customSelect("SELECT value FROM settings WHERE id = 'sys.sync.cursor'").get(),
        isEmpty);
    // Sửa trên Sheet → lần sau tải lại được, hết lỗi.
    server.tables['plots']!['p2']!['name'] = 'Lô B';
    final r2 = await engine.sync();
    expect(r2.clean, isTrue);
    expect((await db.select(db.plots).get()).length, 2);
  });

  test('Apps Script cũ (không báo version) → cảnh báo, chấm đỏ', () async {
    final r = await engine.sync();
    expect(r.ok, isTrue);
    expect(r.clean, isFalse);
    expect(r.problems.single, contains('Apps Script bản cũ'));
  });

  test('Kiểm tra đồng bộ: khớp sau khi đồng bộ; phát hiện dòng lệch', () async {
    server.version = '1.15.0';
    await addPlot('p1', 'Lô A', DateTime(2026, 11, 29));
    server.tables['plots'] = {
      'p2': {'id': 'p2', 'name': 'Lô B', 'treeCount': 40, 'updatedAt': DateTime(2026, 11, 20).millisecondsSinceEpoch, 'deleted': false},
    };
    expect((await engine.sync()).clean, isTrue);
    expect((await engine.check()).ok, isTrue);
    // Sheet bị sửa tay mà không đổi updatedAt → máy không nhận → lệch.
    server.tables['plots']!['p1']!['name'] = 'Sửa tay';
    final k = await engine.check();
    expect(k.ok, isFalse);
    expect(k.diff, [('plots', 'p1')]);
    expect(k.byTable, 'lô 1');
  });

  test('lỗi mạng: báo offline, hàng đợi giữ nguyên', () async {
    await addPlot('p1', 'Lô A', DateTime(2026, 11, 29));
    server.failNext = true;
    final r = await engine.sync();
    expect(r.ok, isFalse);
    expect(r.offline, isTrue);
    expect(await db.select(db.outbox).get(), hasLength(1));
    expect((await engine.sync()).ok, isTrue);
  });

  group('ảnh lên / xuống Drive', () {
    final jpg = List<int>.generate(64, (i) => i);
    Future<String> blob(ImageRepository repo) => repo.put(CompressedImage(
          full: Uint8List.fromList(jpg),
          thumb: Uint8List.fromList(jpg.take(8).toList()),
          width: 8,
          height: 8,
        ));

    test('đẩy ảnh: ghi fileId/thumbId vào images, xếp vào outbox, bỏ local khi gửi',
        () async {
      final repo = ImageRepository(db);
      final id = await blob(repo);
      await db.into(db.items).insert(ItemsCompanion.insert(
            id: 'i1',
            kind: StockKind.supply,
            name: 'Dây buộc',
            unit: 'cuộn',
            images: Value([
              {'id': 'x1', 'name': 'day-buoc_1.jpg', 'tag': 'bao_bi', 'shotDate': '2026-11-27', 'local': id},
            ]),
          ));
      final r = await engine.sync();
      expect(r.imagesUp, 1);
      final imgs = (await db.select(db.items).getSingle()).images;
      expect((imgs.single as Map)['fileId'], 'drive_1');
      expect((imgs.single as Map)['thumbId'], 't_drive_1');
      expect((imgs.single as Map)['local'], id);
      expect(server.images['drive_1'], base64Encode(jpg));
      final stats = await repo.stats();
      expect(stats.uploadedCount, 1);
      // fileId được đẩy lên ở lần sau, `local` không bao giờ lên server.
      await engine.sync();
      final sent = jsonEncode(server.tables['items']!['i1']!['images']);
      expect(sent.contains('"fileId":"drive_1"'), isTrue);
      expect(sent.contains('local'), isFalse);
      // Đã lên rồi thì không đẩy lại.
      expect((await engine.sync()).imagesUp, 0);
    });

    test('tải ảnh về máy theo fileId; giữ local khi server gửi lại', () async {
      server.images['drive_9'] = base64Encode(jpg);
      server.tables['items'] = {
        'i1': {
          'id': 'i1',
          'kind': 'vat_tu',
          'name': 'Dây buộc',
          'unit': 'cuộn',
          'images': [
            {'id': 'x1', 'name': 'a.jpg', 'tag': 'khac', 'shotDate': '2026-11-27', 'fileId': 'drive_9'},
          ],
          'updatedAt': DateTime(2026, 11, 26).millisecondsSinceEpoch,
          'deleted': false,
        },
      };
      await engine.sync();
      final n = await engine.downloadMissingImages();
      expect(n, 1);
      final imgs = (await db.select(db.items).getSingle()).images;
      final local = (imgs.single as Map)['local'] as String;
      final repo = ImageRepository(db);
      expect((await repo.full(local))!.length, jpg.length);

      // Server cập nhật lại bản ghi (không có local) → local vẫn còn.
      server.tables['items']!['i1']!['updatedAt'] =
          DateTime(2026, 11, 29).millisecondsSinceEpoch;
      await engine.sync();
      final again = (await db.select(db.items).getSingle()).images;
      expect((again.single as Map)['local'], local);
      expect(await engine.downloadMissingImages(), 0);
    });
  });

  test('ca đã có trên máy: nhận bản sửa từ máy khác (đổi ngày, tên, xóa)',
      () async {
    final codec = SyncCodec(db);
    Map<String, Object?> rec(String date, String title, int at, bool del) => {
          'id': 's1', 'date': date, 'stage': 'phuc_hoi', 'workTypes': ['tuoi'],
          'plotIds': ['a'], 'images': [], 'remind': {}, 'waterMin': 15,
          'title': title, 'doing': false, 'mix': [], 'ser': [], 'som': false,
          'remindAfterDays': '', 'tempManual': '', 'updatedAt': at,
          'deleted': del,
        };
    final t0 = DateTime(2026, 12, 8, 10).millisecondsSinceEpoch;
    expect(await codec.apply('shifts', rec('2026-12-08', 'Tưới', t0, false)),
        isTrue);
    expect(
        await codec.apply(
            'shifts', rec('2026-11-26', 'Tưới 15p', t0 + 1000, true)),
        isTrue);
    final row = await (db.select(db.shifts)).getSingle();
    expect(row.title, 'Tưới 15p');
    expect(row.date.day, 26);
    expect(row.deleted, isTrue);
  });
}