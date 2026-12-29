import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:farm_diary/domain/models/export_report.dart';
import 'package:farm_diary/domain/services/export_period.dart';
import 'package:farm_diary/domain/services/money_rules.dart';
import 'package:farm_diary/domain/services/report_files.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

ExportReport _report() => ExportReport(
      periodLabel: 'Tháng 12/2026',
      from: DateTime(2026, 12),
      to: DateTime(2026, 12, 31),
      createdAt: DateTime(2026, 12, 29),
      fileStem: 'x',
      sheets: [
        ExportSheet(
          name: 'Ca làm: [thử] có tên rất dài hơn ba mươi mốt ký tự',
          columns: const [
            ExportColumn('Ngày', ExportType.date),
            ExportColumn('Tên'),
            ExportColumn('Tiền (đ)', ExportType.money),
            ExportColumn('Lượng', ExportType.number),
          ],
          rows: [
            [DateTime(2026, 12, 5), 'A | B\nC <&> "d"', 1250000, 1.5],
            [null, null, null, 2.0],
          ],
        ),
        const ExportSheet(
            name: 'Trống', columns: [ExportColumn('Cột')], rows: []),
      ],
    );

void main() {
  test('Markdown: bảng, số viết liền, thoát ký tự, bảng trống', () {
    final s = ReportMarkdown.build(_report());
    expect(s, contains('- Kỳ dữ liệu: 01/12/2026 đến 31/12/2026'));
    expect(s, contains(r'| 05/12/2026 | A \| B; C <&> "d" | 1250000 | 1.5 |'));
    expect(s, contains('|  |  |  | 2 |'));
    expect(s, contains('## Trống\n\nKhông có dữ liệu.'));
  });

  test('Excel: đủ phần, tên trang hợp lệ, ngày và số đúng kiểu', () {
    final a = ZipDecoder().decodeBytes(ReportXlsx.build(_report()));
    String read(String n) => utf8.decode(a.findFile(n)!.readBytes()!);
    for (final n in [
      '[Content_Types].xml',
      '_rels/.rels',
      'xl/_rels/workbook.xml.rels',
      'xl/styles.xml',
      'xl/worksheets/sheet2.xml',
    ]) {
      expect(read(n), startsWith('<?xml'));
    }
    final name = RegExp('<sheet name="([^"]+)"').firstMatch(read('xl/workbook.xml'))![1]!;
    expect(name.length, lessThanOrEqualTo(31));
    expect(name, isNot(contains(RegExp(r'[\\/*?:\[\]]'))));
    final s = read('xl/worksheets/sheet1.xml');
    expect(ReportXlsx.serial(DateTime(2026, 12, 5)), 46361);
    expect(s, contains('<c r="A2" s="5"><v>46361</v></c>'));
    expect(s, contains('A | B\nC &lt;&amp;&gt; &quot;d&quot;'));
    expect(s, contains('<c r="C2" s="3"><v>1250000</v></c>'));
    expect(s, contains('<v>1.5</v>'));
    expect(s, contains('<autoFilter ref="A1:D3"/>'));
    expect(ReportXlsx.column(0), 'A');
    expect(ReportXlsx.column(26), 'AA');
  });

  test('PDF ảnh: đọc cỡ JPEG, hai ảnh một trang, bảng xref đúng chỗ', () {
    final jpg = img.encodeJpg(img.Image(width: 40, height: 20));
    final size = PhotoPdf.jpegSize(jpg)!;
    expect((size.width, size.height), (40, 20));
    expect(PhotoPdf.jpegSize(Uint8List.fromList([1, 2, 3, 4])), isNull);

    final p = PhotoPdf();
    expect(p.isEmpty, isTrue);
    for (var i = 0; i < 3; i++) {
      expect(p.add(jpg, 'A00$i Phun lá (đợt 1)'), isTrue);
    }
    expect(p.add(Uint8List(10), 'hỏng'), isFalse);
    final s = latin1.decode(p.finish());
    expect(s, startsWith('%PDF-1.4'));
    expect(s, contains('/Type/Pages/Count 2'));
    expect(s, contains(r'(A000 Phun la \(dot 1\)) Tj'));
    final start = int.parse(RegExp(r'startxref\n(\d+)').firstMatch(s)![1]!);
    expect(s.substring(start), startsWith('xref'));
    final offs = [
      for (final m in RegExp(r'(\d{10}) 00000 n ').allMatches(s)) int.parse(m[1]!),
    ];
    for (final (i, o) in offs.indexed) {
      expect(s.substring(o), startsWith('${i + 1} 0 obj'));
    }
  });

  test('kỳ xuất: tuần, tháng, năm, vụ, tùy chỉnh và kỳ trước', () {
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
    expect(r(m.previous(now, seasons)), (DateTime(2025, 11), DateTime(2025, 11, 30)));
    const y = ExportPeriod(ExportPeriodKind.year, back: 1);
    expect(r(y.span(now, seasons)), (DateTime(2025), DateTime(2025, 12, 31)));
    const s = ExportPeriod(ExportPeriodKind.season);
    expect(s.canGoBack(seasons), isTrue);
    expect(s.previous(now, seasons)!.label, 'Vụ 2026');
    const old = ExportPeriod(ExportPeriodKind.season, back: 1);
    expect(old.canGoBack(seasons), isFalse);
    expect(old.previous(now, seasons), isNull);
    expect(old.season(seasons)!.id, 'a');
    final c = ExportPeriod(ExportPeriodKind.custom,
        from: DateTime(2026, 12, 10), to: DateTime(2026, 12, 1));
    expect(r(c.span(now, seasons)), (DateTime(2026, 12), DateTime(2026, 12, 10)));
    expect(r(c.previous(now, seasons)), (DateTime(2026, 11, 21), DateTime(2026, 11, 30)));
    expect(const ExportPeriod(ExportPeriodKind.all).previous(now, seasons), isNull);
  });
}
