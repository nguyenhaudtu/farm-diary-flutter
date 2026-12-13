import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/image_repository.dart';
import 'package:farm_diary/domain/services/image_compress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late ImageRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ImageRepository(db);
  });
  tearDown(() => db.close());

  CompressedImage img(int fullLen, int thumbLen) => CompressedImage(
        full: Uint8List(fullLen),
        thumb: Uint8List(thumbLen),
        width: 10,
        height: 10,
      );

  test('stats: số ảnh, dung lượng gốc / nhỏ, ảnh đã lên Drive', () async {
    final a = await repo.put(img(1000, 100));
    await repo.put(img(3000, 300));
    final empty = await repo.stats();
    expect(empty.count, 2);
    expect(empty.fullBytes, 4000);
    expect(empty.thumbBytes, 400);
    expect(empty.totalBytes, 4400);
    expect(empty.uploadedCount, 0);

    await (db.update(db.imageBlobs)..where((b) => b.id.equals(a))).write(
        ImageBlobsCompanion(uploadedAt: Value(DateTime.now()), driveId: const Value('d1')));
    final s = await repo.stats();
    expect(s.uploadedCount, 1);
    expect(s.uploadedFullBytes, 1000);
  });

  test('xóa ảnh gốc đã lên Drive: giữ ảnh nhỏ, ảnh chưa lên giữ nguyên', () async {
    final up = await repo.put(img(1000, 100));
    final keep = await repo.put(img(3000, 300));
    await (db.update(db.imageBlobs)..where((b) => b.id.equals(up)))
        .write(ImageBlobsCompanion(uploadedAt: Value(DateTime.now())));

    expect(await repo.clearUploadedFull(), 1000);
    expect((await repo.full(up))!.length, 0);
    expect((await repo.thumb(up))!.length, 100);
    expect((await repo.full(keep))!.length, 3000);
    final s = await repo.stats();
    expect(s.fullBytes, 3000);
    expect(s.uploadedFullBytes, 0);
    expect(await repo.clearUploadedFull(), 0);
  });

  test('định dạng dung lượng', () {
    expect(ImageCacheStats.size(512), '512 B');
    expect(ImageCacheStats.size(2048), '2 KB');
    expect(ImageCacheStats.size(3 * 1024 * 1024 + 512 * 1024), '3,5 MB');
  });
}
