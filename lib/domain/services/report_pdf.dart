import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/report_doc.dart';

typedef _Pic = (ReportPhoto, pw.MemoryImage);

/// Dàn trang [ReportDoc] thành PDF khổ A4. Chữ tiếng Việt dùng phông nhúng
/// (Roboto) nên chép, tìm và để AI đọc được; ảnh JPEG đưa thẳng vào.
abstract final class ReportPdf {
  static const _ink = PdfColor.fromInt(0xFF1B2A1E);
  static const _muted = PdfColor.fromInt(0xFF5C6B5F);
  static const _green = PdfColor.fromInt(0xFF2E6B3A);
  static const _line = PdfColor.fromInt(0xFFD5DED6);
  static const _head = PdfColor.fromInt(0xFFEAF2EB);

  /// Khổ A4 (điểm): phần ruột trang trừ lề, đầu trang và chân trang, đã chừa dư
  /// vài điểm để không bao giờ tràn.
  static const _margin = pw.EdgeInsets.fromLTRB(36, 30, 36, 30);
  static const _tallW = 523.0, _tallH = 742.0;
  static const _wideW = 769.0, _wideH = 485.0;

  /// Trang ngang: chữ bên trái, ảnh bên phải.
  static const _leftW = 370.0, _gap = 18.0;
  static const _rightW = _wideW - _leftW - _gap;

  /// Số ảnh tối đa cạnh phần chữ; nhiều hơn thì sang trang sau.
  static const _maxBeside = 9;

  /// [image]: dữ liệu JPEG của một ảnh, null nếu không đọc được.
  ///
  /// Dàn trang cho gọn: từ 2 ảnh thì trang ngang, chữ trái, ảnh phải; 1 ảnh thì
  /// trang dọc, ảnh co theo chỗ trống; không ảnh thì nhiều phần chung một trang
  /// dọc. Thứ tự các phần giữ nguyên.
  static Future<Uint8List> build(
    ReportDoc doc, {
    required ByteData regular,
    required ByteData bold,
    required Future<Uint8List?> Function(ReportPhoto p) image,
  }) async {
    final theme = pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ).copyWith(
      defaultTextStyle: const pw.TextStyle(fontSize: 10, color: _ink),
    );
    final pdf = pw.Document(
      title: '${doc.section.raw} · ${doc.periodLabel}',
      creator: 'Farm Diary',
      theme: theme,
    );
    final ruler = pw.Context(document: pdf.document)
        .inheritFromAll(<pw.Inherited>[theme]);
    double height(List<pw.Widget> list, double width) => pw.Widget.measure(
          _column(list),
          context: ruler,
          constraints: pw.BoxConstraints(minWidth: width, maxWidth: width),
        ).y;
    void page(List<pw.Widget> children, {bool wide = false}) =>
        pdf.addPage(_page(doc, children, wide: wide));

    // Các phần không ảnh đang gom chung trang dọc.
    final flow = <pw.Widget>[];
    var used = 0.0;
    void flush() {
      if (flow.isNotEmpty) page([...flow]);
      flow.clear();
      used = 0;
    }

    for (final part in doc.parts) {
      final pics = <_Pic>[];
      var missing = 0;
      for (final p in part.photos) {
        final b = await image(p);
        if (b == null) {
          missing++;
        } else {
          pics.add((p, pw.MemoryImage(b)));
        }
      }
      // Nhường lượt cho giao diện giữa các phần.
      await Future<void>.delayed(Duration.zero);

      List<pw.Widget> text({bool small = false}) => [
            ..._heading(part, small: small),
            for (final b in part.blocks) ..._block(b),
            if (missing > 0) _missing(missing),
          ];

      if (pics.isEmpty) {
        final h = height(text(small: true), _tallW);
        if (h > _tallH) {
          // Dài hơn một trang: trang riêng, tự nối sang trang sau.
          flush();
          page(text());
          continue;
        }
        const space = 19.0;
        if (used > 0 && used + space + h > _tallH) flush();
        if (used > 0) {
          flow.add(pw.Container(
            height: 1,
            margin: const pw.EdgeInsets.symmetric(vertical: 9),
            color: _green,
          ));
          used += space;
        }
        flow.add(pw.Inseparable(child: _column(text(small: true))));
        used += h;
        continue;
      }

      flush();
      if (pics.length == 1) {
        // Tiêu đề ảnh và dòng ngày dưới ảnh chiếm khoảng 50.
        final free = _tallH - height(text(), _tallW) - 50;
        page([
          ...text(),
          _column([
            _title('Ảnh (1)'),
            _pic(pics.single, _tallW, free >= 100 && free < 330 ? free : 330),
          ]),
        ]);
        continue;
      }

      final beside = pics.take(_maxBeside).toList();
      final (left, rest) =
          _split(part, (list) => height(list, _leftW) <= _wideH);
      final more = pics.skip(_maxBeside).toList();
      page(wide: true, [
        pw.SizedBox(
          height: _wideH,
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                  width: _leftW,
                  child: _column([
                    ..._heading(part),
                    for (final b in left) ..._block(b),
                  ])),
              pw.SizedBox(width: _gap),
              pw.SizedBox(
                  width: _rightW,
                  child: _column([
                    _grid(beside, _rightW, _wideH - (missing > 0 ? 20 : 0)),
                    if (missing > 0) _missing(missing),
                  ])),
            ],
          ),
        ),
        if (rest.isNotEmpty || more.isNotEmpty) pw.NewPage(),
        for (final b in rest) ..._block(b),
        for (var i = 0; i < more.length; i += 3)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (var k = i; k < i + 3; k++) ...[
                  if (k > i) pw.SizedBox(width: _cellGap),
                  pw.Expanded(
                    child: k < more.length
                        ? _pic(more[k], (_wideW - 2 * _cellGap) / 3, 215)
                        : pw.SizedBox(),
                  ),
                ],
              ],
            ),
          ),
      ]);
    }
    flush();
    return pdf.save(enableEventLoopBalancing: true);
  }

  static pw.MultiPage _page(ReportDoc doc, List<pw.Widget> children,
          {required bool wide}) =>
      pw.MultiPage(
        pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
        margin: _margin,
        maxPages: 400,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: _small('${doc.section.raw} · ${doc.periodLabel}'),
        ),
        footer: (c) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.Row(children: [
            pw.Expanded(
                child: _small('Farm Diary · xuất ngày ${_dmy(doc.createdAt)}')),
            _small('Trang ${c.pageNumber} / ${c.pagesCount}'),
          ]),
        ),
        build: (_) => children,
      );

  static pw.Column _column(List<pw.Widget> children) => pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          for (final w in children)
            if (w is! pw.NewPage) w,
        ],
      );

  static List<pw.Widget> _heading(ReportPart part, {bool small = false}) => [
        pw.Text(clean(part.title),
            style: pw.TextStyle(
                fontSize: small ? 14 : 17, fontWeight: pw.FontWeight.bold)),
        if (part.subtitle.isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 3),
            child: pw.Text(clean(part.subtitle),
                style: const pw.TextStyle(fontSize: 10.5, color: _muted)),
          ),
      ];

  /// Chia nội dung: phần vừa nửa trái trang ngang và phần phải sang trang sau.
  /// Bảng dài thì cắt giữa các dòng.
  static (List<ReportBlock>, List<ReportBlock>) _split(
      ReportPart part, bool Function(List<pw.Widget>) fits) {
    final left = <ReportBlock>[];
    bool ok(ReportBlock b) => fits([
          ..._heading(part),
          for (final x in left) ..._block(x),
          ..._block(b),
        ]);
    for (final (i, b) in part.blocks.indexed) {
      if (ok(b)) {
        left.add(b);
        continue;
      }
      final rest = part.blocks.skip(i + 1);
      if (b is ReportTable) {
        var lo = 0, hi = b.rows.length - 1;
        while (lo < hi) {
          final mid = (lo + hi + 1) ~/ 2;
          ok(b.slice(0, mid)) ? lo = mid : hi = mid - 1;
        }
        if (lo >= 2) {
          left.add(b.slice(0, lo));
          return (left, [b.slice(lo), ...rest]);
        }
      }
      return (left, [b, ...rest]);
    }
    return (left, const []);
  }

  static pw.Widget _missing(int n) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: _small('$n ảnh chưa tải về máy nên không có trong file.'),
      );

  static pw.Widget _small(String s) => pw.Text(clean(s),
      maxLines: 1, style: const pw.TextStyle(fontSize: 8.5, color: _muted));

  static pw.Widget _title(String s) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 14, bottom: 5),
        child: pw.Text(clean(s),
            style: const pw.TextStyle(
                fontSize: 11.5,
                color: _green,
                fontWeight: pw.FontWeight.bold)),
      );

  static List<pw.Widget> _block(ReportBlock b) {
    switch (b) {
      case ReportText():
        return [
          if (b.text.trim().isNotEmpty) ...[
            _title(b.title),
            pw.Text(clean(b.text),
                overflow: pw.TextOverflow.span,
                style: const pw.TextStyle(lineSpacing: 2)),
          ],
        ];
      case ReportFacts():
        final rows = [for (final r in b.rows) if (r.$2.trim().isNotEmpty) r];
        return [
          if (rows.isNotEmpty) ...[
            b.title.isEmpty ? pw.SizedBox(height: 10) : _title(b.title),
            pw.Table(
              columnWidths: const {
                0: pw.FixedColumnWidth(130),
                1: pw.FlexColumnWidth(),
              },
              border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: _line, width: .5)),
              children: [
                for (final (k, v) in rows)
                  pw.TableRow(children: [
                    pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(vertical: 3.5),
                        child: pw.Text(clean(k),
                            style: const pw.TextStyle(color: _muted))),
                    pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(vertical: 3.5),
                        child: pw.Text(clean(v))),
                  ]),
              ],
            ),
          ],
        ];
      case ReportTable():
        return [
          // Gần hết trang thì sang trang luôn, không để tiêu đề nằm lẻ.
          pw.NewPage(freeSpace: 90),
          _title(b.title),
          if (b.note.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Text(clean(b.note),
                  style: const pw.TextStyle(fontSize: 9, color: _muted)),
            ),
          if (b.rows.isEmpty)
            pw.Text(b.empty, style: const pw.TextStyle(color: _muted))
          else
            _table(b),
        ];
    }
  }

  static pw.Widget _table(ReportTable b) {
    final right = [for (final c in b.columns) c.startsWith('>')];
    pw.Widget cell(int i, String s, {bool strong = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
          child: pw.Text(
            clean(s),
            textAlign: right[i] ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(
                fontSize: 9,
                fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal),
          ),
        );
    return pw.Table(
      columnWidths: {
        for (var i = 0; i < b.columns.length; i++)
          i: pw.FlexColumnWidth(i < b.flex.length ? b.flex[i] : 1),
      },
      border: const pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _line, width: .5),
          bottom: pw.BorderSide(color: _line, width: .5)),
      children: [
        pw.TableRow(
          repeat: true,
          decoration: const pw.BoxDecoration(color: _head),
          children: [
            for (final (i, c) in b.columns.indexed)
              cell(i, right[i] ? c.substring(1) : c, strong: true),
          ],
        ),
        for (final r in b.rows)
          pw.TableRow(
              children: [for (final (i, v) in r.indexed) cell(i, v)]),
        if (b.total != null)
          pw.TableRow(children: [
            for (final (i, v) in b.total!.indexed) cell(i, v, strong: true),
          ]),
      ],
    );
  }

  static const _cellGap = 8.0, _rowGap = 6.0, _captionH = 14.0;

  static pw.Widget _pic(_Pic p, double w, double h) {
    final size = _fit(p, w, h);
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(
            width: size.x, height: size.y, child: pw.Image(p.$2)),
        pw.SizedBox(height: 2),
        _small([_dmy(p.$1.date), if (p.$1.caption.isNotEmpty) p.$1.caption]
            .join(' · ')),
      ],
    );
  }

  /// Cỡ ảnh khi co vừa ô [w] x [h], giữ tỉ lệ.
  static PdfPoint _fit(_Pic p, double w, double h) {
    final iw = (p.$2.width ?? 4).toDouble(), ih = (p.$2.height ?? 3).toDouble();
    final k = math.min(w / iw, h / ih);
    return PdfPoint(iw * k, ih * k);
  }

  /// Lưới ảnh 1–3 cột trong khung [w] x [h], chọn số cột cho ảnh to nhất.
  static pw.Widget _grid(List<_Pic> pics, double w, double h) {
    (double, double) cell(int cols) {
      final rows = (pics.length / cols).ceil();
      return (
        (w - (cols - 1) * _cellGap) / cols,
        (h - (rows - 1) * _rowGap) / rows - _captionH,
      );
    }

    double area(int cols) {
      final (cw, ch) = cell(cols);
      return pics.fold(0.0, (a, p) {
        final s = _fit(p, cw, ch);
        return a + s.x * s.y;
      });
    }

    var cols = 1;
    for (var c = 2; c <= 3; c++) {
      if (area(c) > area(cols)) cols = c;
    }
    final (cw, ch) = cell(cols);
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < pics.length; i += cols) ...[
          if (i > 0) pw.SizedBox(height: _rowGap),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              for (var k = i; k < math.min(i + cols, pics.length); k++) ...[
                if (k > i) pw.SizedBox(width: _cellGap),
                pw.SizedBox(width: cw, child: _pic(pics[k], cw, ch)),
              ],
            ],
          ),
        ],
      ],
    );
  }

  /// Ghép dấu rời về chữ dựng sẵn, bỏ ký tự phông không có (emoji, điều khiển).
  static String clean(String s) {
    final b = StringBuffer();
    for (final r in compose(s).runes) {
      if (r == 0x0A) {
        b.write('\n');
      } else if (r == 0x09 || r == 0xA0) {
        b.write(' ');
      } else if (r >= 0x20 && r < 0x7F ||
          r > 0xA0 && r < 0x180 ||
          r == 0x1A0 ||
          r == 0x1A1 ||
          r == 0x1AF ||
          r == 0x1B0 ||
          r >= 0x1EA0 && r <= 0x1EF9 ||
          const {0x2013, 0x2014, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2026}
              .contains(r)) {
        b.writeCharCode(r);
      }
    }
    return b.toString();
  }

  static const _marks = '\u0300\u0301\u0303\u0309\u0323';
  static const _vowels = {
    'a': 'àáãảạ', 'ă': 'ằắẵẳặ', 'â': 'ầấẫẩậ', 'e': 'èéẽẻẹ', 'ê': 'ềếễểệ',
    'i': 'ìíĩỉị', 'o': 'òóõỏọ', 'ô': 'ồốỗổộ', 'ơ': 'ờớỡởợ', 'u': 'ùúũủụ',
    'ư': 'ừứữửự', 'y': 'ỳýỹỷỵ',
  };
  static final _combining = RegExp('[\u0300-\u036F]');

  /// Chữ gõ kiểu "dấu rời" (Unicode tổ hợp, hay gặp khi gõ trên iPhone / Mac).
  static String compose(String s) {
    if (!_combining.hasMatch(s)) return s;
    var out = s;
    const hats = {
      'a\u0306': 'ă', 'a\u0302': 'â', 'e\u0302': 'ê', 'o\u0302': 'ô',
      'o\u031B': 'ơ', 'u\u031B': 'ư',
    };
    String both(String t, String a, String b) => t
        .replaceAll(a, b)
        .replaceAll(a[0].toUpperCase() + a.substring(1), b.toUpperCase());
    // Dấu nặng có thể đứng trước dấu mũ: a + nặng + mũ.
    out = out.replaceAllMapped(RegExp('([$_marks])([\u0302\u0306\u031B])'),
        (m) => '${m[2]}${m[1]}');
    hats.forEach((a, b) => out = both(out, a, b));
    _vowels.forEach((v, set) {
      for (var i = 0; i < _marks.length; i++) {
        out = both(out, '$v${_marks[i]}', set[i]);
      }
    });
    return out;
  }

  static String _dmy(DateTime d) => '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}
