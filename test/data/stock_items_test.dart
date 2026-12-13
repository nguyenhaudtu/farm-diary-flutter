import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:farm_diary/core/format/vn_text.dart';
import 'package:farm_diary/data/local/app_database.dart';
import 'package:farm_diary/data/repositories/image_repository.dart';
import 'package:farm_diary/data/repositories/shift_repository.dart';
import 'package:farm_diary/data/repositories/stock_repository.dart';
import 'package:farm_diary/data/repositories/undo_repository.dart';
import 'package:farm_diary/domain/models/farm_enums.dart';
import 'package:farm_diary/domain/models/item_image.dart';
import 'package:farm_diary/domain/models/stock_item.dart';
import 'package:farm_diary/domain/services/image_compress.dart';
import 'package:farm_diary/ui/forms/form_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('Tên gần giống (gợi ý trùng)', () {
    test('trùng khi bỏ dấu / khoảng trắng / hoa thường', () {
      expect(VnText.similar('Lân Văn Điển', 'lan van dien'), isTrue);
      expect(VnText.similar('Kali trắng', 'KALITRANG'), isTrue);
    });
    test('chứa nhau (≥ 4 ký tự) hoặc sai 1–2 ký tự', () {
      expect(VnText.similar('Ridomil', 'Ridomil Gold'), isTrue);
      expect(VnText.similar('Aliette', 'Aliete'), isTrue);
      expect(VnText.similar('Abamectin', 'Abamectim'), isTrue);
    });
    test('khác hẳn → không gợi ý', () {
      expect(VnText.similar('MKP', 'NPK'), isFalse);
      expect(VnText.similar('Humic', 'Teen'), isFalse);
      expect(VnText.similar('NPK 20-20-15', 'NPK 16-16-8'), isFalse);
    });
  });

  group('Ảnh mặt hàng: nhãn, tên file', () {
    test('tên file ten-mat-hang_nhan_ddmmyyyy_n.jpg, không trùng', () {
      final d = DateTime(2026, 11, 27);
      expect(ItemImage.fileName('Lân Văn Điển', ImageTag.packaging, d),
          'lan-van-dien_bao-bi_27112026_1.jpg');
      expect(
          ItemImage.fileName('Lân Văn Điển', ImageTag.packaging, d,
              taken: ['lan-van-dien_bao-bi_27112026_1.jpg']),
          'lan-van-dien_bao-bi_27112026_2.jpg');
      expect(ItemImage.fileName('Concept 500EC', ImageTag.backLabel, d),
          'concept-500ec_nhan-sau_27112026_1.jpg');
    });

    test('sửa tên: bỏ ký tự lạ, luôn có .jpg', () {
      expect(ItemImage.cleanName('hoa don thang 11'), 'hoa-don-thang-11.jpg');
      expect(ItemImage.cleanName('a/b:c.JPG'), 'a-b-c.jpg');
      expect(ItemImage.cleanName('  '), 'anh.jpg');
    });

    test('JSON giữ nguyên khóa lạ (bản PWA / Drive)', () {
      final i = ItemImage.fromJson({
        'id': 'x',
        'name': 'a.jpg',
        'tag': 'hoa_don',
        'shotDate': '2026-11-27',
        'driveId': 'D1',
      });
      expect(i.tag, ImageTag.invoice);
      final j = i.copyWith(tag: ImageTag.other).toJson();
      expect(j['driveId'], 'D1');
      expect(j['tag'], 'khac');
      expect(j['shotDate'], '2026-11-27');
    });
  });

  test('đọc số lượng kiểu Việt Nam', () {
    expect(parseQty('1,5'), 1.5);
    expect(parseQty('1.5'), 1.5);
    expect(parseQty('1.250'), 1250);
    expect(parseQty('1.250,5'), 1250.5);
    expect(parseQty(''), isNull);
    expect(qtyText(2.5), '2,5');
    expect(qtyText(3), '3');
  });

  test('nén ảnh: cạnh dài 1280 px, ảnh nhỏ 320 px, JPEG', () {
    final src = img.Image(width: 3000, height: 1500);
    img.fill(src, color: img.ColorRgb8(40, 160, 90));
    final c = ImageCompress.run(Uint8List.fromList(img.encodePng(src)))!;
    expect(c.width, 1280);
    expect(c.height, 640);
    final thumb = img.decodeJpg(c.thumb)!;
    expect(thumb.width, 320);
    expect(c.full.length, lessThan(ImageCompress.maxBytes));
    expect(ImageCompress.run(Uint8List.fromList([1, 2, 3])), isNull);
  });

  group('StockRepository: sửa, xóa, ảnh', () {
    late AppDatabase db;
    late UndoRepository undo;
    late StockRepository stock;
    late String id;

    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      undo = UndoRepository(db);
      stock = StockRepository(db, undo);
      id = await stock.createItem(
        kind: StockKind.pesticide,
        name: 'Aliette',
        unit: 'gói',
        initialQty: 10,
        initialPrice: 50000,
      );
    });
    tearDown(() => db.close());

    test('sửa thông tin, Hoàn tác trả lại', () async {
      await stock.updateItem(
        id,
        const ItemFields(
          name: ' Aliette 80WG ',
          unit: 'gói 100g',
          groupName: 'Thuốc BVTV',
          minStock: 3,
          phiDays: 7,
          composition: 'Fosetyl-Al',
        ),
      );
      var r = await stock.item(id);
      expect(r.name, 'Aliette 80WG');
      expect(r.groupName, 'Thuốc BVTV');
      expect(r.phiDays, 7);
      expect(r.qtyOnHand, 10); // không đụng tồn
      await undo.undo();
      r = await stock.item(id);
      expect(r.name, 'Aliette');
      expect(r.phiDays, isNull);
    });

    test('xóa: bỏ cả phiếu tay; đang dùng trong ca → chặn', () async {
      final other = await stock.createItem(
          kind: StockKind.pesticide, name: 'Humic', unit: 'bao',
          initialQty: 5, initialPrice: 1000);
      final shifts = ShiftRepository(db, undo, stock);
      await shifts.create(ShiftInput(
        workTypes: const [WorkType.boPhan],
        date: DateTime.now().add(const Duration(days: 3)),
        materials: [MaterialInput(itemId: other, qty: 1)],
      ));
      await expectLater(
          stock.deleteItem(other), throwsA(isA<ItemInUseException>()));

      await stock.deleteItem(id);
      expect((await stock.item(id)).deleted, isTrue);
      final live = await (db.select(db.stockMoves)
            ..where((m) => m.itemId.equals(id) & m.deleted.equals(false)))
          .get();
      expect(live, isEmpty);
      await undo.undo();
      expect((await stock.item(id)).deleted, isFalse);
      expect((await stock.ledger(id)).quantity, 10);
    });

    test('thêm / sửa nhãn / gỡ ảnh, mỗi thao tác 1 bước Hoàn tác', () async {
      final store = ImageRepository(db);
      final src = img.Image(width: 400, height: 300);
      final c = ImageCompress.run(Uint8List.fromList(img.encodePng(src)))!;
      final blob = await store.put(c);
      expect(await store.thumb(blob), isNotNull);

      final d = DateTime(2026, 11, 27);
      await stock.addImages(id, [
        ItemImage(
          id: blob,
          name: ItemImage.fileName('Aliette', ImageTag.packaging, d),
          tag: ImageTag.packaging,
          shotDate: d,
          local: blob,
        ),
      ]);
      Future<List<ItemImage>> read() async =>
          ItemImage.listFrom((await stock.item(id)).images);
      expect((await read()).single.name, 'aliette_bao-bi_27112026_1.jpg');

      final first = (await read()).single;
      await stock.updateImage(id, first.copyWith(tag: ImageTag.invoice));
      expect((await read()).single.tag, ImageTag.invoice);

      await stock.removeImage(id, blob);
      expect(await read(), isEmpty);
      // Hoàn tác lần lượt: ảnh trở lại, nhãn cũ trở lại.
      await undo.undo();
      expect((await read()).single.tag, ImageTag.invoice);
      await undo.undo();
      expect((await read()).single.tag, ImageTag.packaging);
      // Dữ liệu ảnh vẫn còn trên máy.
      expect(await store.full(blob), isNotNull);
    });
  });
}
