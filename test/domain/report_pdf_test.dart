import 'dart:io';
import 'dart:typed_data';

import 'package:farm_diary/domain/models/report_doc.dart';
import 'package:farm_diary/domain/services/export_period.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:farm_diary/domain/services/report_pdf.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../helpers/pdf_text.dart';

ByteData _font(String name) =>
    ByteData.sublistView(File('assets/fonts/$name.ttf').readAsBytesSync());

void main() {
  final regular = _font('Roboto-Regular'), bold = _font('Roboto-Bold');

  test('PDF: chữ Việt đọc lại được, ảnh nằm trong file',
      () async {
    final jpg = img.encodeJpg(img.Image(width: 80, height: 60));
    final bytes = await ReportPdf.build(
      ReportDoc(
        section: ReportSection.shifts,
        periodLabel: 'Tháng 1/2027',
        createdAt: DateTime(2027, 1, 1),
        fileStem: 'x',
        parts: [
          ReportPart(
            title: 'Phun thuốc: Ngừa nấm, rầy',
            blocks: const [
              ReportFacts([('Lô', 'Đồi Ưng'), ('Trống', '')]),
              ReportTable('Phân thuốc', ['Tên', '>Lượng'], [
                ['Mancozeb', '1,5 kg'],
              ]),
              ReportText('Ghi chú', 'Trời nắng gắt'),
            ],
            photos: [
              for (var i = 0; i < 3; i++)
                ReportPhoto(date: DateTime(2027), caption: '', blobId: '$i'),
            ],
          ),
          const ReportPart(title: 'Ca thứ hai'),
        ],
      ),
      regular: regular,
      bold: bold,
      image: (p) async => p.blobId == '2' ? null : jpg,
    );
    final pdf = PdfText(bytes);
    expect(pdf.pages, 2);
    expect(pdf.images, 2);
    for (final t in ['Phun thuốc: Ngừa nấm, rầy', 'Đồi Ưng', '1,5 kg', 'Trời nắng gắt', 'Ca thứ hai', '1 ảnh chưa tải về máy']) {
      expect(pdf.text, contains(t.replaceAll(' ', '')));
    }
    expect(pdf.text, isNot(contains('Trống')));
  });

  test('bảng dài tự sang trang, lặp tiêu đề cột', () async {
    final bytes = await ReportPdf.build(
      ReportDoc(
        section: ReportSection.money,
        periodLabel: 'x',
        createdAt: DateTime(2027),
        fileStem: 'x',
        parts: [
          ReportPart(title: 'Dài', blocks: [
            ReportTable('Bảng', const ['Cộtmột', '>Số'],
                [for (var i = 0; i < 200; i++) ['dòng', '$i']]),
            ReportText('Ghi chú', 'chữ dài ' * 3000),
          ]),
        ],
      ),
      regular: regular,
      bold: bold,
      image: (_) async => null,
    );
    final pdf = PdfText(bytes);
    expect(pdf.pages, greaterThan(5));
    expect('Cộtmột'.allMatches(pdf.text).length, greaterThan(3));
  });

  test('gọn trang: nhiều ảnh thì ngang, ít ảnh thì dọc, không ảnh thì chung trang',
      () async {
    final land = img.encodeJpg(img.Image(width: 80, height: 60));
    final tall = img.encodeJpg(img.Image(width: 60, height: 80));
    ReportTable table(int rows) => ReportTable('Bảng', const ['Tên', '>Số'],
        [for (var i = 0; i < rows; i++) ['dòng', 'số$i.']],
        total: const ['Tổng', 'hết']);
    Future<PdfText> make(List<(int, int)> parts) async =>
        PdfText(await ReportPdf.build(
          ReportDoc(
            section: ReportSection.shifts,
            periodLabel: 'x',
            createdAt: DateTime(2027),
            fileStem: 'x',
            parts: [
              for (final (photos, rows) in parts)
                ReportPart(title: 'Ca', blocks: [
                  table(rows),
                ], photos: [
                  for (var i = 0; i < photos; i++)
                    ReportPhoto(date: DateTime(2027), caption: '', blobId: '$i'),
                ]),
            ],
          ),
          regular: regular,
          bold: bold,
          image: (p) async => int.parse(p.blobId!).isEven ? land : tall,
        ));

    for (var n = 2; n <= 9; n++) {
      final p = await make([(n, 8)]);
      expect((p.pages, p.widePages, p.images), (1, 1, n), reason: '$n ảnh');
    }
    final ten = await make([(10, 8)]);
    expect((ten.pages, ten.widePages, ten.images), (2, 2, 10));
    for (final rows in [1, 15, 27]) {
      final one = await make([(1, rows)]);
      expect((one.pages, one.widePages), (1, 0), reason: '$rows dòng');
    }
    // Chữ dài: cắt bảng sang trang sau, không mất dòng nào.
    final long = await make([(3, 60)]);
    expect(long.pages, greaterThan(1));
    for (var i = 0; i < 60; i++) {
      expect('số$i.'.allMatches(long.text), hasLength(1));
    }
    expect(long.text, contains('Bảng(tiếp)'));
    // Không ảnh: gom chung trang; xen ca có ảnh thì vẫn đúng thứ tự.
    final flow = await make([for (var i = 0; i < 6; i++) (0, 5)]);
    expect((flow.pages, flow.widePages), (2, 0));
    final mixed = await make([(0, 2), (0, 2), (2, 2), (0, 2)]);
    expect((mixed.pages, mixed.widePages), (3, 1));
    for (var rows = 30; rows <= 42; rows++) {
      expect((await make([(0, rows), (0, 1)])).pages, lessThanOrEqualTo(3));
    }
  });

  test('chữ dấu rời ghép lại, bỏ ký tự phông không có', () {
    expect(ReportPdf.clean('Nga\u0300y mu\u031Ba lo\u031B\u0301n \u{1F327}!'),
        'Ngày mưa lớn !');
    expect(ReportPdf.clean('o\u0323\u0302 E\u0302\u0301 a\u0306\u0300'), 'ộ Ế ằ');
    expect(ReportPdf.clean('Đạm – 10%…'), 'Đạm – 10%…');
  });

  test('kỳ xuất: tuần, tháng, năm, vụ, tùy chỉnh', () {
    final now = DateTime(2026, 12, 29); // thứ Ba
    final seasons = [
      MoneySeason(id: 'b', name: 'Vụ 2027', start: DateTime(2026, 8)),
      MoneySeason(
          id: 'a', name: 'Vụ 2026', start: DateTime(2025, 8), end: DateTime(2026, 7, 31)),
    ];
    (DateTime, DateTime) r(DateSpan? s) => (s!.from, s.to);
    const w = ExportPeriod(ExportPeriodKind.week, back: 1);
    expect(r(w.span(now, seasons)), (DateTime(2026, 12, 21), DateTime(2026, 12, 27)));
    const m = ExportPeriod(ExportPeriodKind.month, back: 12);
    expect(r(m.span(now, seasons)), (DateTime(2025, 12), DateTime(2025, 12, 31)));
    const y = ExportPeriod(ExportPeriodKind.year, back: 1);
    expect(r(y.span(now, seasons)), (DateTime(2025), DateTime(2025, 12, 31)));
    const s = ExportPeriod(ExportPeriodKind.season);
    expect(s.canGoBack(seasons), isTrue);
    const old = ExportPeriod(ExportPeriodKind.season, back: 1);
    expect(old.canGoBack(seasons), isFalse);
    expect(old.season(seasons)!.id, 'a');
    final c = ExportPeriod(ExportPeriodKind.custom,
        from: DateTime(2026, 12, 10), to: DateTime(2026, 12, 1));
    expect(r(c.span(now, seasons)), (DateTime(2026, 12), DateTime(2026, 12, 10)));
  });
}
