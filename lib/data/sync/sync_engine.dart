import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../domain/models/shift.dart' show ShiftStatus;
import '../../domain/services/stock_ledger.dart';
import '../local/app_database.dart';
import '../repositories/settings_repository.dart';
import '../repositories/stock_repository.dart';
import 'sync_codec.dart';
import 'sync_transport.dart';

/// Kết quả một lần đồng bộ.
class SyncReport {
  const SyncReport({
    this.pushed = 0,
    this.stale = 0,
    this.pulled = 0,
    this.imagesUp = 0,
    this.imagesDown = 0,
    this.error,
    this.offline = false,
    this.problems = const [],
    this.wipeRequested = false,
    this.rowsFailed = false,
    this.minBuild,
  });

  /// Sheet từ chối vì app là bản cũ: số bản thấp nhất được đồng bộ.
  final int? minBuild;

  /// Có dòng tải về không ghi được xuống máy: dữ liệu trên máy còn thiếu.
  final bool rowsFailed;

  /// Sheet báo máy này đã bị chủ vườn ra lệnh xóa dữ liệu (Apps Script ≥ 1.16).
  final bool wipeRequested;

  final int pushed;
  final int stale;
  final int pulled;
  final int imagesUp;
  final int imagesDown;
  final String? error;
  final bool offline;

  /// Lỗi từng dòng (Sheet từ chối, ghi xuống máy hỏng, Apps Script cũ…):
  /// lần đồng bộ vẫn chạy xong nhưng dữ liệu CHƯA khớp hoàn toàn.
  final List<String> problems;

  bool get ok => error == null;

  /// Chạy xong và không có dòng nào lỗi.
  bool get clean => ok && problems.isEmpty;

  String get summary => error != null
      ? error!
      : [
          'Đẩy $pushed · tải $pulled · ảnh lên $imagesUp'
              '${imagesDown > 0 ? ' · ảnh xuống $imagesDown' : ''}',
          if (problems.isNotEmpty)
            'Lỗi ${problems.length} dòng: ${problems.take(3).join('; ')}'
                '${problems.length > 3 ? '…' : ''}',
        ].join('\n');
}

/// Kết quả "Kiểm tra đồng bộ": máy này so với Sheet sau khi đồng bộ.
class SyncCheck {
  const SyncCheck({required this.diff, required this.serverOnly});

  /// Dòng có trên máy nhưng khác (hoặc chưa có) trên Sheet.
  final List<(String, String)> diff;

  /// Dòng còn trên Sheet mà máy này không có.
  final List<(String, String)> serverOnly;

  bool get ok => diff.isEmpty && serverOnly.isEmpty;

  /// Số dòng lệch theo bảng, vd. `ca làm 2, nhắc việc 1`.
  String get byTable => describeRows([...diff, ...serverOnly]);
}

/// Tên dễ hiểu của các bảng đồng bộ.
const syncTableLabels = {
  'shifts': 'ca làm',
  'shift_items': 'dòng phân thuốc',
  'labor': 'dòng công',
  'reminders': 'nhắc việc',
  'items': 'mặt hàng kho',
  'stock_moves': 'phiếu kho',
  'payments': 'phiếu trả công',
  'expenses': 'chi phí',
  'plots': 'lô',
  'seasons': 'vụ',
  'cycles': 'chu kỳ ra hoa',
  'harvest_batches': 'đợt thu hoạch',
  'harvest_grades': 'loại thu hoạch',
  'recipes': 'công thức',
  'stage_guides': 'cẩm nang',
  'weather_daily': 'thời tiết',
  'settings': 'cài đặt',
};

/// Đếm dòng theo bảng: `ca làm 3, nhắc việc 2`.
String describeRows(Iterable<(String, String)> rows) {
  final m = <String, int>{};
  for (final r in rows) {
    m[r.$1] = (m[r.$1] ?? 0) + 1;
  }
  return m.entries
      .map((e) => '${syncTableLabels[e.key] ?? e.key} ${e.value}')
      .join(', ');
}

/// Việc cần làm để Sheet giống hệt máy này: [update] = dòng khác hoặc chưa có
/// trên Sheet, [remove] = dòng chỉ còn trên Sheet (sẽ đánh dấu xóa).
class MirrorPlan {
  const MirrorPlan({required this.update, required this.remove});

  final List<(String, String)> update;
  final List<(String, String)> remove;

  bool get isEmpty => update.isEmpty && remove.isEmpty;
}

/// Đồng bộ 2 chiều với Apps Script:
/// 1. đẩy `outbox` theo lô ≤ 200, bản `stale` ghi đè ngược về máy;
/// 2. `pull` từ `cursor`, ghi các bản mới hơn (giữ trường cục bộ);
/// 3. lưu `cursor`;
/// 4. đẩy hàng đợi ảnh `imgq` (ảnh chưa có `uploadedAt`) lên Drive.
class SyncEngine {
  SyncEngine({
    required this.db,
    required this.transport,
    this.batchSize = 200,
    this.device,
    DateTime Function()? clock,
  })  : codec = SyncCodec(db),
        _clock = clock ?? DateTime.now;

  /// Thông tin máy này gửi kèm `pull` (`{id, name, platform, app}`) để Sheet
  /// ghi danh sách máy; null = không gửi.
  final Map<String, Object?>? device;

  /// Lần `pull` vừa rồi Sheet trả lệnh xóa dữ liệu máy này.
  bool _wipe = false;

  final AppDatabase db;
  final SyncTransport transport;
  final int batchSize;
  final SyncCodec codec;
  final DateTime Function() _clock;

  static const kCursor = 'sys.sync.cursor';

  /// Đã đẩy cờ "đã trả công" và phần trả nợ có sẵn trên máy lên Sheet.
  static const kPaidSynced = 'sys.sync.paidSynced';

  /// Bản Apps Script đầu tiên lưu `labor.paidBy` và `payments.debt`.
  static const minPaidScript = '1.18.0';

  /// Ảnh trên Drive không tải được (đã xóa…): bỏ qua tới khi mở lại app.
  static final _badImages = <String>{};

  /// Bản Apps Script đầu tiên lưu trạng thái ca (cột shifts.status).
  static const minStatusScript = '1.15.0';

  /// Bản Apps Script đầu tiên lưu sơ đồ hàng của lô (cột plots.treeRows).
  static const minRowsScript = '1.17.0';

  static bool statusOnServer(String v) => atLeast(v, minStatusScript);

  /// Phiên bản [v] (vd. `1.16.2`) ≥ [min]; chuỗi rỗng = không rõ → false.
  static bool atLeast(String v, String min) {
    if (v.isEmpty) return false;
    List<int> p(String s) => s.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final x = p(v), y = p(min);
    for (var i = 0; i < 3; i++) {
      final a = i < x.length ? x[i] : 0, b = i < y.length ? y[i] : 0;
      if (a != b) return a > b;
    }
    return true;
  }

  late final _settings = SettingsRepository(db);

  /// Dòng Sheet từ chối khi đẩy (lần đồng bộ hiện tại).
  final _rejected = <String>[];

  /// Ảnh không đẩy / tải được (lần đồng bộ hiện tại).
  final _imageErrors = <String>[];

  /// Phiên bản Apps Script khi nó cũ hơn [minStatusScript] (null = đủ mới).
  String? _legacyScript;

  /// Phiên bản Apps Script đọc được ở lần kéo gần nhất.
  String _scriptVersion = '';

  /// [autoDownload] > 0: sau khi đồng bộ, tải tối đa số ảnh còn thiếu từ Drive.
  Future<SyncReport> sync({bool pushImages = true, int autoDownload = 0}) async {
    codec.failures.clear();
    _rejected.clear();
    _imageErrors.clear();
    _legacyScript = null;
    _wipe = false;
    try {
      codec.paidSynced = await _settings.get<bool>(kPaidSynced) == true;
      final pushed = await _push();
      final pulled = await _pull();
      await _sharePaid();
      // Máy bị ra lệnh xóa: đã đẩy hết thay đổi chưa đồng bộ, dừng ở đây.
      if (_wipe) {
        return SyncReport(
            pushed: pushed.$1, stale: pushed.$2, pulled: pulled, wipeRequested: true);
      }
      var up = 0;
      if (pushImages) up = await uploadPendingImages();
      var down = 0;
      if (autoDownload > 0) {
        down = await downloadMissingImages(
            max: autoDownload, skipKnownBad: true);
      }
      return SyncReport(
        pushed: pushed.$1,
        stale: pushed.$2,
        pulled: pulled,
        imagesUp: up,
        imagesDown: down,
        rowsFailed: codec.failures.isNotEmpty,
        problems: [
          if (_legacyScript != null)
            'Apps Script bản cũ (${_legacyScript!.isEmpty ? '?' : _legacyScript}) '
                'chưa lưu trạng thái ca — dán lại Code.gs bản $minStatusScript',
          if (await _rowsNeedNewScript())
            'Apps Script bản cũ (${_scriptVersion.isEmpty ? '?' : _scriptVersion}) '
                'chưa lưu sơ đồ hàng của lô — dán lại Code.gs bản $minRowsScript',
          if (await _paidNeedsNewScript())
            'Apps Script bản cũ (${_scriptVersion.isEmpty ? '?' : _scriptVersion}) '
                'chưa lưu đánh dấu đã trả công — dán lại Code.gs bản $minPaidScript',
          ..._rejected,
          ...codec.failures,
          ..._imageErrors,
        ],
      );
    } on OldAppException catch (e) {
      return SyncReport(
        error: e.message,
        minBuild: e.minBuild,
        wipeRequested: await _wipeOrdered(),
      );
    } on SyncException catch (e) {
      return SyncReport(error: e.message, offline: e.offline);
    }
  }

  /// App bản cũ bị từ chối ngay lúc đẩy nên chưa hỏi tới lệnh xóa từ xa.
  Future<bool> _wipeOrdered() async {
    if (device == null) return false;
    try {
      final res = await transport.call(
          'pull', {'since': await _settings.get<Object>(kCursor) ?? 0, 'device': device});
      return switch (res['device']) { {'wipe': true} => true, _ => false };
    } on SyncException {
      return false;
    }
  }

  /// Có công đã trả mà Apps Script chưa đủ mới để lưu đánh dấu này.
  Future<bool> _paidNeedsNewScript() async {
    if (atLeast(_scriptVersion, minPaidScript)) return false;
    final n = await db
        .customSelect("SELECT 1 AS x FROM labor WHERE deleted = 0 "
            "AND COALESCE(paid_by, '') <> '' LIMIT 1")
        .get();
    return n.isNotEmpty;
  }

  /// Có lô dùng sơ đồ hàng mà Apps Script chưa đủ mới để lưu cột này.
  Future<bool> _rowsNeedNewScript() async {
    if (atLeast(_scriptVersion, minRowsScript)) return false;
    final n = await (db.select(db.plots)
          ..where((p) => p.treeRows.isNotNull() & p.deleted.equals(false))
          ..limit(1))
        .get();
    return n.isNotEmpty;
  }

  /// Một lần khi Sheet bắt đầu lưu được "đã trả công" và phần trả nợ: đưa các
  /// dòng có sẵn trên máy vào hàng đợi để máy khác cũng thấy.
  Future<void> _sharePaid() async {
    if (codec.paidSynced || !atLeast(_scriptVersion, minPaidScript)) return;
    await db.transaction(() async {
      final now = SyncCodec.iso(_clock());
      for (final (table, where) in const [
        ('labor', "COALESCE(paid_by, '') <> ''"),
        ('payments', 'debt <> 0'),
      ]) {
        final ids = await db
            .customSelect('SELECT id FROM "$table" WHERE deleted = 0 AND $where')
            .map((r) => r.read<String>('id'))
            .get();
        for (final id in ids) {
          await db.customUpdate(
            'UPDATE "$table" SET updated_at = ?, synced_at = NULL WHERE id = ?',
            variables: [Variable.withString(now), Variable.withString(id)],
          );
          await db.into(db.outbox).insert(
                OutboxCompanion.insert(targetTable: table, rowId: id),
                mode: InsertMode.insertOrReplace,
              );
        }
      }
      await _settings.set(kPaidSynced, true);
    });
    codec.paidSynced = true;
  }

  // ======================================== Đẩy máy này làm bản gốc

  /// Chuẩn hóa giá trị để so máy ↔ Sheet: rỗng / null / [] / {} như nhau,
  /// số nguyên dạng 15 = 15.0, bool không phân biệt hoa thường.
  static String _norm(Object? v) {
    if (v == null) return '';
    if (v is List && v.isEmpty) return '';
    if (v is Map && v.isEmpty) return '';
    if (v is Map || v is List) return jsonEncode(v);
    if (v is num && v == v.roundToDouble()) return '${v.round()}';
    if (v is String) {
      final l = v.toLowerCase();
      if (l == 'true' || l == 'false') return l;
      if (v == '[]' || v == '{}') return '';
      final n = num.tryParse(v);
      if (n != null && n == n.roundToDouble() && !v.contains('-')) {
        return '${n.round()}';
      }
    }
    return '$v';
  }

  /// So bản trên máy với bản trên Sheet (bỏ qua mốc thời gian) để biết dòng
  /// nào cần ghi đè và dòng nào chỉ có trên Sheet (sẽ bị đánh dấu xóa).
  /// Chưa ghi gì lên Sheet; trước đó đẩy nốt hàng đợi thay đổi.
  Future<MirrorPlan> planMirror() => _diff(push: true);

  Future<MirrorPlan> _diff({required bool push}) async {
    if (push) await _push();
    final res = await transport.call('pull', {'since': 0});
    final server = <String, Map<String, Map<String, Object?>>>{};
    for (final r in _records(res['records'] ??
        res['tables'] ??
        res['data'] ??
        res['rows'] ??
        res['changes'])) {
      (server[r.$1] ??= {})['${r.$2['id']}'] = r.$2;
    }
    final update = <(String, String)>[];
    final remove = <(String, String)>[];
    for (final t in AppDatabase.syncedTables) {
      if (t == 'settings' || !codec.knows(t)) continue;
      final srv = server[t] ?? const <String, Map<String, Object?>>{};
      final local = await db
          .customSelect('SELECT id FROM "$t"')
          .map((r) => r.read<String>('id'))
          .get();
      final seen = local.toSet();
      for (final id in local) {
        final rec = await codec.read(t, id);
        if (rec == null) continue;
        final s = srv[id];
        // Đã xóa trên máy và Sheet đã dọn dòng đó: không phải lệch.
        if (s == null && rec['deleted'] == true) continue;
        var same = s != null;
        if (s != null) {
          for (final e in rec.entries) {
            if (e.key == 'updatedAt' || e.key == 'syncedAt') continue;
            // Sheet chưa có cột này (Apps Script cũ): không tính là lệch.
            if (!s.containsKey(e.key)) continue;
            if (_norm(e.value) != _norm(s[e.key])) {
              same = false;
              break;
            }
          }
        }
        if (!same) update.add((t, id));
      }
      for (final e in srv.entries) {
        final del = _norm(e.value['deleted']);
        if (!seen.contains(e.key) && del != 'true' && del != '1') {
          remove.add((t, e.key));
        }
      }
    }
    return MirrorPlan(update: update, remove: remove);
  }

  /// Ghi đè Sheet bằng dữ liệu máy này theo [plan] (mốc thời gian mới nhất nên
  /// luôn thắng ở các máy khác). Trả số dòng đã ghi đè / đã đánh dấu xóa.
  Future<(int, int)> applyMirror(MirrorPlan plan) async {
    final now = _clock();
    final ms = now.millisecondsSinceEpoch;
    final ops = <Map<String, Object?>>[];
    final written = <(String, String)>[];
    for (final u in plan.update) {
      final rec = await codec.read(u.$1, u.$2);
      if (rec == null) continue;
      rec['updatedAt'] = ms;
      ops.add({'table': u.$1, 'record': rec});
      written.add(u);
    }
    for (final r in plan.remove) {
      ops.add({
        'table': r.$1,
        'record': {'id': r.$2, 'deleted': true, 'updatedAt': ms},
      });
    }
    for (var i = 0; i < ops.length; i += 200) {
      await transport.call(
          'push', {'ops': ops.sublist(i, math.min(i + 200, ops.length))});
    }
    final iso = SyncCodec.iso(now);
    for (final w in written) {
      await db.customUpdate(
        'UPDATE "${w.$1}" SET updated_at = ?, synced_at = ? WHERE id = ?',
        variables: [
          Variable.withString(iso),
          Variable.withString(iso),
          Variable.withString(w.$2),
        ],
      );
    }
    return (written.length, plan.remove.length);
  }

  /// Xóa mốc → lần đồng bộ sau tải lại toàn bộ.
  Future<void> resetCursor() => _settings.set(kCursor, null);

  // ============================================================ 1. Đẩy

  Future<(int, int)> _push() async {
    var pushed = 0;
    var stale = 0;
    var lastSeq = 0;
    for (var round = 0; round < 100; round++) {
      final queue = await (db.select(db.outbox)
            ..where((o) => o.seq.isBiggerThanValue(lastSeq))
            ..orderBy([(o) => OrderingTerm.asc(o.seq)])
            ..limit(batchSize))
          .get();
      if (queue.isEmpty) break;
      lastSeq = queue.last.seq;

      final ops = <Map<String, Object?>>[];
      final sent = <OutboxRow>[];
      final gone = <int>[];
      // Dòng / bảng Sheet từ chối: giữ trong hàng đợi để lần sau gửi lại.
      final refused = <String>{};
      final sentAt = <String, Object?>{};
      for (final o in queue) {
        final rec = await codec.read(o.targetTable, o.rowId);
        if (rec == null) {
          gone.add(o.seq);
        } else {
          ops.add({'table': o.targetTable, 'record': rec});
          sent.add(o);
          sentAt['${o.targetTable}/${o.rowId}'] = rec['updatedAt'];
        }
      }
      if (ops.isNotEmpty) {
        final res = await transport.call('push', {'ops': ops});
        final rejected = res['rejected'];
        if (rejected is List) {
          for (final r in rejected) {
            if (r is Map && r['table'] != null) {
              refused.add(
                  r['id'] == null ? '${r['table']}' : '${r['table']}/${r['id']}');
            }
            _rejected.add(r is Map
                ? 'Sheet từ chối ${r['table'] ?? ''}${r['id'] == null ? '' : '/${r['id']}'}'
                    ': ${r['reason'] ?? ''}'
                : 'Sheet từ chối: $r');
          }
        }
        final staleRecs = _records(res['stale']);
        final staleKeys = {for (final r in staleRecs) '${r.$1}/${r.$2['id']}'};
        for (final r in staleRecs) {
          // Vừa sửa tiếp trong lúc gửi: giữ bản mới hơn trên máy.
          final mine = await codec.read(r.$1, '${r.$2['id']}');
          final key = '${r.$1}/${r.$2['id']}';
          await codec.apply(r.$1, r.$2,
              force: mine == null || mine['updatedAt'] == sentAt[key],
              now: _clock());
          await _afterApply({r.$1: {'${r.$2['id']}'}});
        }
        stale += staleRecs.length;
        final now = SyncCodec.iso(_clock());
        sent.removeWhere((o) =>
            refused.contains(o.targetTable) ||
            refused.contains('${o.targetTable}/${o.rowId}'));
        for (final o in sent) {
          if (staleKeys.contains('${o.targetTable}/${o.rowId}')) continue;
          await db.customUpdate(
            'UPDATE "${o.targetTable}" SET synced_at = ? WHERE id = ?',
            variables: [Variable.withString(now), Variable.withString(o.rowId)],
          );
        }
        pushed += sent.length - staleKeys.length;
      }
      // Chỉ xóa đúng dòng đã đọc (hàng sửa lại giữa chừng có seq mới).
      final done = [...gone, for (final o in sent) o.seq];
      if (done.isNotEmpty) {
        await (db.delete(db.outbox)..where((o) => o.seq.isIn(done))).go();
      }
      if (queue.length < batchSize) break;
    }
    return (pushed, stale);
  }

  // ============================================================ 2–3. Tải

  Future<int> _pull() async {
    final saved = await _settings.get<Object>(kCursor);
    Object? cursor = saved;
    var count = 0;
    final touched = <String, Set<String>>{};
    var legacy = true;
    final failedBefore = codec.failures.length;
    for (var page = 0; page < 50; page++) {
      final res = await transport.call('pull', {
        'since': cursor ?? 0,
        if (page == 0 && device != null) 'device': device,
      });
      if (res['device'] case {'wipe': true}) _wipe = true;
      // Apps Script ≥ 1.15.0 lưu trạng thái ca; bản cũ thì phải suy ra.
      final v = '${res['version'] ?? ''}';
      legacy = !statusOnServer(v);
      _legacyScript = legacy ? v : null;
      _scriptVersion = v;
      final recs = _records(res['records'] ??
          res['tables'] ??
          res['data'] ??
          res['rows'] ??
          res['changes']);
      // Gộp một giao dịch: màn hình chỉ tính lại một lần khi ghi xong, thay vì
      // sau từng dòng.
      if (recs.isNotEmpty) {
        await db.transaction(() async {
          for (final r in recs) {
            if (await codec.apply(r.$1, r.$2, now: _clock())) {
              count++;
              (touched[r.$1] ??= {}).add('${r.$2['id']}');
            }
          }
        });
      }
      final next = res['cursor'] ?? res['next'] ?? res['serverTime'];
      if (next != null) cursor = next;
      if (res['more'] != true && res['hasMore'] != true) break;
    }
    if (touched.isNotEmpty || codec.statusMissing.isNotEmpty) {
      await db.transaction(() => _afterApply(touched, legacy: legacy));
    }
    // Có dòng ghi xuống máy lỗi: GIỮ mốc cũ để lần sau tải lại, không bỏ sót.
    final failed = codec.failures.length > failedBefore;
    if (!failed && cursor != null && cursor != saved) {
      await _settings.set(kCursor, cursor);
    }
    return count;
  }

  /// Kiểm tra đồng bộ (chỉ đọc): tải TOÀN BỘ Sheet và so từng dòng với máy
  /// này, bỏ qua mốc thời gian. Gọi sau một lần [sync] thành công.
  Future<SyncCheck> check() async {
    final plan = await _diff(push: false);
    return SyncCheck(diff: plan.update, serverOnly: plan.remove);
  }

  /// `[{table, record}]`, `{table: [rec…]}` hoặc `[rec…]` có `table`.
  static List<(String, Map<String, Object?>)> _records(Object? raw) {
    final out = <(String, Map<String, Object?>)>[];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (v is List) {
          for (final e in v) {
            if (e is Map) out.add(('$k', e.cast<String, Object?>()));
          }
        }
      });
    } else if (raw is List) {
      for (final e in raw) {
        if (e is! Map) continue;
        final table = e['table'];
        final rec = e['record'] ?? e['row'] ?? e['data'];
        if (table != null && rec is Map) {
          out.add(('$table', rec.cast<String, Object?>()));
        }
      }
    }
    return out;
  }

  /// Tính lại các trường dẫn xuất (chỉ cục bộ) của hàng vừa tải về.
  Future<void> _afterApply(Map<String, Set<String>> touched,
      {bool legacy = false}) async {
    // Trạng thái ca giờ đồng bộ thật: chỉ suy ra từ nhắc "ca dự kiến" khi
    // Sheet chưa có trạng thái (Apps Script cũ hoặc dòng cũ chưa ghi).
    final shiftIds = {...codec.statusMissing};
    codec.statusMissing.clear();
    if (legacy) {
      shiftIds.addAll(touched['shifts'] ?? const <String>{});
      for (final id in touched['reminders'] ?? const <String>{}) {
        final r = await (db.select(db.reminders)..where((x) => x.id.equals(id)))
            .getSingleOrNull();
        if (r?.fromShiftId != null) shiftIds.add(r!.fromShiftId!);
      }
    }
    for (final id in shiftIds) {
      await _fixShiftStatus(id);
    }

    final itemIds = {...?touched['items']};
    for (final id in touched['stock_moves'] ?? const <String>{}) {
      final m = await (db.select(db.stockMoves)..where((x) => x.id.equals(id)))
          .getSingleOrNull();
      if (m != null) itemIds.add(m.itemId);
    }
    for (final id in itemIds) {
      await _fixItemStock(id);
    }
  }

  /// Quy tắc PWA: `som` → Kết thúc sớm; `doing` → Đang làm; còn nhắc
  /// `ke_hoach` đang chờ → Chưa làm; ngược lại Đã làm.
  Future<void> _fixShiftStatus(String id) async {
    final s = await (db.select(db.shifts)..where((x) => x.id.equals(id)))
        .getSingleOrNull();
    if (s == null) return;
    ShiftStatus status;
    if (s.som) {
      status = ShiftStatus.endedEarly;
    } else if (s.doing) {
      status = ShiftStatus.inProgress;
    } else {
      final plan = await (db.select(db.reminders)
            ..where((r) =>
                r.id.equals('rm_${id}_plan') &
                r.deleted.equals(false) &
                r.status.equals('cho')))
          .getSingleOrNull();
      status = plan != null ? ShiftStatus.planned : ShiftStatus.done;
    }
    if (status != s.status) {
      await (db.update(db.shifts)..where((x) => x.id.equals(id)))
          .write(ShiftsCompanion(status: Value(status)));
    }
  }

  Future<void> _fixItemStock(String id) async {
    final moves = await (db.select(db.stockMoves)
          ..where((m) => m.itemId.equals(id) & m.deleted.equals(false)))
        .get();
    final r = StockLedger.compute(moves.map(StockRepository.toLedgerMove));
    final old = await (db.select(db.items)..where((i) => i.id.equals(id)))
        .getSingleOrNull();
    if (old == null ||
        (old.qtyOnHand == r.quantity && old.avgCost == r.avgCost)) {
      return;
    }
    await (db.update(db.items)..where((i) => i.id.equals(id))).write(
      ItemsCompanion(
        qtyOnHand: Value(r.quantity),
        avgCost: Value(r.avgCost),
      ),
    );
  }

  // ============================================================ 4. Ảnh

  /// Đẩy ảnh chưa lên Drive (`imgq`). Mỗi ảnh: `uploadImage` → `fileId`,
  /// `thumbId` ghi lại vào `images` của mặt hàng / ca chứa nó.
  Future<int> uploadPendingImages({int limit = 20}) async {
    final rows = await db.customSelect(
      'SELECT id, "full" AS f, thumb AS t FROM image_blobs '
      'WHERE uploaded_at IS NULL AND length("full") > 0 '
      'ORDER BY created_at LIMIT ?',
      variables: [Variable.withInt(limit)],
      readsFrom: {db.imageBlobs},
    ).get();
    var done = 0;
    var failed = 0;
    for (final r in rows) {
      final blobId = r.read<String>('id');
      final owners = await _imageOwners(blobId);
      if (owners.isEmpty) continue; // ảnh mồ côi: chưa biết tên / chủ
      final entry = owners.first.entries
          .firstWhere((e) => e['local'] == blobId);
      final Map<String, Object?> res;
      try {
        res = await transport.call('uploadImage', {
        'id': '${entry['id'] ?? blobId}',
        'name': '${entry['name'] ?? '$blobId.jpg'}',
        'mime': 'image/jpeg',
        'tag': entry['tag'],
        'shotDate': entry['shotDate'],
        'dataBase64': base64Encode(r.read<Uint8List>('f')),
        'thumbBase64': base64Encode(r.read<Uint8List>('t')),
        });
        if ('${res['fileId'] ?? ''}'.isEmpty) {
          throw SyncException('Máy chủ không trả mã ảnh trên Drive.');
        }
      } on SyncException catch (e) {
        // Mất mạng thì dừng; riêng ảnh này lỗi thì vẫn đẩy các ảnh còn lại.
        if (e.offline) rethrow;
        _imageErrors.add('Ảnh ${entry['name'] ?? blobId}: ${e.message}');
        if (++failed >= 3) break;
        continue;
      }
      final fileId = '${res['fileId']}';
      final thumbId = res['thumbId'] ?? res['thumbnailId'];
      final now = _clock();
      await db.customUpdate(
        'UPDATE image_blobs SET uploaded_at = ?, drive_id = ? WHERE id = ?',
        variables: [
          Variable.withString(SyncCodec.iso(now)),
          Variable.withString(fileId),
          Variable.withString(blobId),
        ],
        updates: {db.imageBlobs},
        updateKind: UpdateKind.update,
      );
      // Đọc lại danh sách ảnh: trong lúc đẩy có thể vừa thêm / xóa ảnh.
      await db.transaction(() async {
        for (final o in await _imageOwners(blobId)) {
          for (final e in o.entries) {
            if (e['local'] == blobId) {
              e['fileId'] = fileId;
              if (thumbId != null) e['thumbId'] = '$thumbId';
            }
          }
          await o.save(db, now, enqueue: true);
        }
      });
      done++;
    }
    return done;
  }

  /// Tải ảnh còn thiếu trên máy từ Drive (song song [parallel] ảnh).
  /// [from]/[to] lọc theo ngày chụp; [isCancelled] cho phép dừng giữa chừng.
  Future<int> downloadMissingImages({
    DateTime? from,
    DateTime? to,
    int parallel = 3,
    int? max,
    bool skipKnownBad = false,
    bool Function()? isCancelled,
    void Function(int done, int total)? onProgress,
  }) async {
    final todo = <_Missing>[];
    for (final table in const ['items', 'shifts']) {
      for (final o in await _allOwners(table)) {
        for (final e in o.entries) {
          final fileId = e['fileId'];
          if (fileId == null || '$fileId'.isEmpty) continue;
          if (skipKnownBad && _badImages.contains('$fileId')) continue;
          final shot = DateTime.tryParse('${e['shotDate'] ?? ''}');
          if (from != null && shot != null && shot.isBefore(from)) continue;
          if (to != null && shot != null && shot.isAfter(to)) continue;
          final local = e['local'] as String?;
          if (local != null && await _hasFull(local)) continue;
          todo.add(_Missing(o, e, '$fileId', local));
        }
      }
    }
    final list = max == null ? todo : todo.take(max).toList();
    var done = 0;
    var next = 0;
    Future<void> worker() async {
      while (next < list.length && !(isCancelled?.call() ?? false)) {
        final m = list[next++];
        final Map<String, Object?> res;
        try {
          res = await transport.call('getImage', {'fileId': m.fileId});
        } on SyncException catch (e) {
          if (e.offline) rethrow;
          _badImages.add(m.fileId);
          _imageErrors.add('Ảnh ${m.entry['name'] ?? m.fileId}: ${e.message}');
          continue;
        }
        final data = res['dataBase64'];
        if (data is! String || data.isEmpty) continue;
        final bytes = base64Decode(data);
        // Ảnh nhỏ nằm ở tệp riêng trên Drive (thumbId); thiếu thì dùng ảnh gốc.
        var thumb = bytes;
        final thumbId = '${m.entry['thumbId'] ?? ''}';
        if (thumbId.isNotEmpty) {
          try {
            final tr = await transport.call('getImage', {'fileId': thumbId});
            final td = tr['dataBase64'];
            if (td is String && td.isNotEmpty) thumb = base64Decode(td);
          } on SyncException {
            // giữ ảnh gốc làm ảnh nhỏ
          }
        }
        await _storeDownloaded(m, bytes, thumb);
        done++;
        onProgress?.call(done, list.length);
      }
    }

    await Future.wait([for (var i = 0; i < parallel; i++) worker()]);
    return done;
  }

  Future<bool> _hasFull(String blobId) async {
    final r = await db.customSelect(
      'SELECT length("full") AS n FROM image_blobs WHERE id = ?',
      variables: [Variable.withString(blobId)],
      readsFrom: {db.imageBlobs},
    ).getSingleOrNull();
    return (r?.read<int?>('n') ?? 0) > 0;
  }

  Future<void> _storeDownloaded(_Missing m, Uint8List full, Uint8List thumb) async {
    var local = m.local;
    final exists = local != null &&
        (await db.customSelect(
          'SELECT 1 AS x FROM image_blobs WHERE id = ?',
          variables: [Variable.withString(local)],
          readsFrom: {db.imageBlobs},
        ).getSingleOrNull()) !=
            null;
    if (exists) {
      await db.customUpdate(
        'UPDATE image_blobs SET "full" = ?, thumb = ? WHERE id = ?',
        variables: [
          Variable.withBlob(full),
          Variable.withBlob(thumb),
          Variable.withString(local),
        ],
        updates: {db.imageBlobs},
        updateKind: UpdateKind.update,
      );
      return;
    }
    local ??= 'img_dl_${m.fileId}';
    final blobId = local;
    // Đọc lại danh sách ảnh: trong lúc tải có thể vừa thêm / xóa ảnh.
    await db.transaction(() async {
      final owner = await _owner(m.owner.table, m.owner.id);
      final mine = [
        for (final e in owner?.entries ?? const <Map<String, Object?>>[])
          if ('${e['fileId']}' == m.fileId) e,
      ];
      if (owner == null || mine.isEmpty) return; // ảnh vừa bị xóa
      await db.customInsert(
      'INSERT OR REPLACE INTO image_blobs '
      '(id, "full", thumb, width, height, created_at, uploaded_at, drive_id) '
      'VALUES (?, ?, ?, 0, 0, ?, ?, ?)',
      variables: [
        Variable.withString(blobId),
        Variable.withBlob(full),
        Variable.withBlob(thumb),
        Variable.withString(SyncCodec.iso(_clock())),
        Variable.withString(SyncCodec.iso(_clock())),
        Variable.withString(m.fileId),
      ],
      updates: {db.imageBlobs},
    );
      for (final e in mine) {
        e['local'] = blobId;
      }
      // Chỉ cục bộ: không đổi updatedAt, không vào hàng đợi.
      await owner.save(db, _clock(), enqueue: false, touch: false);
    });
  }

  Future<_ImageOwner?> _owner(String table, String id) async {
    final r = await db.customSelect(
      'SELECT images FROM "$table" WHERE id = ?',
      variables: [Variable.withString(id)],
    ).getSingleOrNull();
    return r == null ? null : _ImageOwner.parse(table, id, r.read<String>('images'));
  }

  Future<List<_ImageOwner>> _imageOwners(String blobId) async {
    final out = <_ImageOwner>[];
    for (final table in const ['items', 'shifts']) {
      final rows = await db.customSelect(
        'SELECT id, images FROM "$table" WHERE images LIKE ?',
        variables: [Variable.withString('%"local":"$blobId"%')],
        readsFrom: {db.items, db.shifts},
      ).get();
      for (final r in rows) {
        final o = _ImageOwner.parse(table, r.read<String>('id'), r.read<String>('images'));
        if (o != null) out.add(o);
      }
    }
    return out;
  }

  Future<List<_ImageOwner>> _allOwners(String table) async {
    final rows = await db.customSelect(
      'SELECT id, images FROM "$table" WHERE deleted = 0 AND images LIKE ?',
      variables: [Variable.withString('%fileId%')],
      readsFrom: {db.items, db.shifts},
    ).get();
    return [
      for (final r in rows)
        if (_ImageOwner.parse(table, r.read<String>('id'), r.read<String>('images'))
            case final o?)
          o,
    ];
  }
}

class _Missing {
  _Missing(this.owner, this.entry, this.fileId, this.local);
  final _ImageOwner owner;
  final Map<String, Object?> entry;
  final String fileId;
  final String? local;
}

/// Hàng (mặt hàng / ca) chứa danh sách ảnh `images`.
class _ImageOwner {
  _ImageOwner(this.table, this.id, this.entries);

  final String table;
  final String id;
  final List<Map<String, Object?>> entries;

  static _ImageOwner? parse(String table, String id, String json) {
    try {
      final v = jsonDecode(json);
      if (v is! List) return null;
      return _ImageOwner(table, id, [
        for (final e in v)
          if (e is Map) e.cast<String, Object?>(),
      ]);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(AppDatabase db, DateTime now,
      {required bool enqueue, bool touch = true}) async {
    await db.customUpdate(
      touch
          ? 'UPDATE "$table" SET images = ?, updated_at = ?, synced_at = NULL WHERE id = ?'
          : 'UPDATE "$table" SET images = ? WHERE id = ?',
      variables: [
        Variable.withString(jsonEncode(entries)),
        if (touch) Variable.withString(SyncCodec.iso(now)),
        Variable.withString(id),
      ],
      updates: {db.items, db.shifts},
      updateKind: UpdateKind.update,
    );
    if (enqueue) {
      await db.into(db.outbox).insert(
            OutboxCompanion.insert(targetTable: table, rowId: id),
            mode: InsertMode.insertOrReplace,
          );
    }
  }
}
