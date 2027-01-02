import 'package:drift/drift.dart';

import '../../domain/models/farm_enums.dart';
import '../../domain/services/guide_rules.dart';
import '../local/app_database.dart';
import '../local/id_gen.dart';
import 'db_writes.dart';

/// Nội dung sửa được của một mục Cẩm nang.
class GuideFields {
  const GuideFields({
    required this.stage,
    this.anchor,
    this.fromDay,
    this.toDay,
    required this.task,
    this.suggestion,
  });

  final GrowthStage stage;
  final GuideAnchor? anchor;
  final int? fromDay;
  final int? toDay;
  final String task;
  final String? suggestion;
}

class GuideRepository {
  GuideRepository(this.db, this.writes, {String Function()? newId})
      : _newId = newId ?? IdGen.next;

  final AppDatabase db;
  final DbWrites writes;
  final String Function() _newId;

  static GuideEntry toEntry(StageGuideRow r) => GuideEntry(
        id: r.id,
        stage: r.stage,
        anchor: GuideAnchor.fromCode(r.anchor),
        fromDay: r.fromDay,
        toDay: r.toDay,
        task: r.task ?? '',
        suggestion: r.suggestion ?? '',
      );

  Stream<List<GuideEntry>> watchAll() => (db.select(db.stageGuides)
        ..where((g) => g.deleted.equals(false)))
      .watch()
      .map((rows) => [for (final r in rows) toEntry(r)]);

  Future<bool> isEmpty() async =>
      (await (db.select(db.stageGuides)..limit(1)).get()).isEmpty;

  /// Nạp mẫu khi bảng còn trống hoàn toàn (kể cả mục đã xóa → không nạp lại).
  /// Trả số mục đã thêm.
  Future<int> seedIfEmpty() async {
    final any = await (db.select(db.stageGuides)..limit(1)).get();
    if (any.isNotEmpty) return 0;
    await writes.run((w) async {
      for (final (i, d) in GuideRules.defaults.indexed) {
        // Mã cố định: hai máy cùng nạp mẫu thì trùng dòng, không nhân đôi.
        final id = 'sg_app_${'${i + 1}'.padLeft(2, '0')}';
        await w.upsert(
          db.stageGuides,
          id,
          StageGuidesCompanion.insert(
            id: id,
            stage: Value(d.$1),
            anchor: Value(d.$2?.code),
            fromDay: Value(d.$3),
            toDay: Value(d.$4),
            task: Value(d.$5),
            suggestion: Value(d.$6),
          ),
        );
      }
    });
    return GuideRules.defaults.length;
  }

  Future<String> create(GuideFields f) {
    final task = f.task.trim();
    return writes.run((w) async {
      final id = _newId();
      await w.upsert(
        db.stageGuides,
        id,
        StageGuidesCompanion.insert(
          id: id,
          stage: Value(f.stage),
          anchor: Value(f.anchor?.code),
          fromDay: Value(f.anchor == null ? null : f.fromDay),
          toDay: Value(f.anchor == null ? null : f.toDay),
          task: Value(task),
          suggestion: Value(_blankToNull(f.suggestion)),
        ),
      );
      return id;
    });
  }

  Future<void> update(String id, GuideFields f) {
    return writes.run((w) async {
      await w.patch(
        db.stageGuides,
        id,
        StageGuidesCompanion(
          stage: Value(f.stage),
          anchor: Value(f.anchor?.code),
          fromDay: Value(f.anchor == null ? null : f.fromDay),
          toDay: Value(f.anchor == null ? null : f.toDay),
          task: Value(f.task.trim()),
          suggestion: Value(_blankToNull(f.suggestion)),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> delete(String id, String task) {
    return writes.run((w) async {
      await w.patch(
        db.stageGuides,
        id,
        StageGuidesCompanion(
          deleted: const Value(true),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  static String? _blankToNull(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
