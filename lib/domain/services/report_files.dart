import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../core/format/vn_text.dart';
import '../models/export_report.dart';

String _p2(int n) => n.toString().padLeft(2, '0');
String _dmy(DateTime d) => '${_p2(d.day)}/${_p2(d.month)}/${d.year}';

/// Số không phân cách nghìn, dấu chấm thập phân, tối đa 3 số lẻ.
String _num(num v) {
  if (v is int || v == v.roundToDouble()) return v.round().toString();
  return v
      .toStringAsFixed(3)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

// ================================================================= Markdown

/// Báo cáo dạng Markdown cho AI đọc. Nội dung luôn bằng tiếng Việt.
abstract final class ReportMarkdown {
  static String build(ExportReport r) {
    final b = StringBuffer()
      ..writeln('# Nhật ký vườn sầu riêng: ${r.periodLabel}')
      ..writeln();
    if (r.from == null) {
      b.writeln('- Kỳ dữ liệu: toàn bộ dữ liệu đã ghi');
    } else if (r.to == null) {
      b.writeln('- Kỳ dữ liệu: từ ${_dmy(r.from!)} đến nay');
    } else {
      b.writeln('- Kỳ dữ liệu: ${_dmy(r.from!)} đến ${_dmy(r.to!)}');
    }
    b
      ..writeln('- Ngày xuất: ${_dmy(r.createdAt)}')
      ..writeln()
      ..writeln('## Cách đọc số liệu')
      ..writeln()
      ..writeln('- Tiền tính bằng đồng Việt Nam. Số viết liền, không có dấu '
          'phân cách nghìn; dấu chấm là dấu thập phân.')
      ..writeln('- Ngày viết theo dạng ngày/tháng/năm.')
      ..writeln('- Chi phân thuốc, vật tư có hai cách tính. "Đã mua" là tiền '
          'các phiếu nhập kho trong kỳ, kể cả hàng chưa dùng. "Đã dùng" là giá '
          'trị hàng đã dùng cho các ca làm. Chỉ chọn một cách, không cộng cả hai.')
      ..writeln('- Ca "Chưa làm" là ca dự kiến: chưa trừ kho, chưa tính chi phí.')
      ..writeln('- Tồn kho và công nợ là số liệu tại ngày xuất, không phải '
          'cuối kỳ.');
    if (r.anonymous) {
      b.writeln('- Tên người làm đã được thay bằng "Người 1", "Người 2"…');
    }
    if (r.photos.any((p) => p.blobId != null)) {
      b.writeln('- Ảnh nằm trong file PDF đi kèm. Mã ảnh (A001, A002…) ghi dưới '
          'từng ảnh khớp với cột Mã ở mục Ảnh.');
    }
    b
      ..writeln()
      ..writeln('## Câu hỏi gợi ý')
      ..writeln()
      ..writeln('1. Chi phí nào tăng bất thường so với kỳ trước, và do đâu?')
      ..writeln('2. Lịch phun, bón, tưới có hợp với giai đoạn cây và thời tiết '
          'không?')
      ..writeln('3. Phân thuốc nào dùng nhiều nhất? Có trùng hoạt chất hoặc vi '
          'phạm thời gian cách ly không?')
      ..writeln('4. Mặt hàng nào sắp hết hoặc tồn quá nhiều?')
      ..writeln('5. Nên cắt giảm hoặc thay đổi việc gì trong kỳ tới?');
    for (final s in r.sheets) {
      b
        ..writeln()
        ..writeln('## ${s.name}')
        ..writeln();
      if (s.note.isNotEmpty) {
        b
          ..writeln(s.note)
          ..writeln();
      }
      if (s.rows.isEmpty) {
        b.writeln('Không có dữ liệu.');
        continue;
      }
      b
        ..writeln('| ${s.columns.map((c) => _cell(c.name)).join(' | ')} |')
        ..writeln('|${s.columns.map((c) => switch (c.type) {
              ExportType.money || ExportType.number => ' ---: ',
              _ => ' --- ',
            }).join('|')}|');
      for (final row in s.rows) {
        b.writeln('| ${row.map(_cell).join(' | ')} |');
      }
    }
    return b.toString();
  }

  static String _cell(Object? v) => switch (v) {
        null => '',
        DateTime d => _dmy(d),
        num n => _num(n),
        _ => '$v'
            .trim()
            .replaceAll(r'\', r'\\')
            .replaceAll('|', r'\|')
            .replaceAll(RegExp(r'\s*[\r\n]+\s*'), '; '),
      };
}

// ==================================================================== Excel

/// Báo cáo dạng Excel (.xlsx): mỗi bảng một trang tính, số và ngày đúng kiểu,
/// dòng đầu đứng yên và lọc được.
abstract final class ReportXlsx {
  static const _ns = 'http://schemas.openxmlformats.org';
  static const _head = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';

  // Thứ tự khớp cellXfs trong styles.xml.
  static const _sText = 1, _sHead = 2, _sMoney = 3, _sNumber = 4, _sDate = 5;

  static Uint8List build(ExportReport r) {
    final names = _sheetNames([for (final s in r.sheets) s.name]);
    final n = r.sheets.length;
    final a = Archive()
      ..addFile(ArchiveFile.string('[Content_Types].xml', '$_head'
          '<Types xmlns="$_ns/package/2006/content-types">'
          '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
          '<Default Extension="xml" ContentType="application/xml"/>'
          '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
          '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
          '${[
            for (var i = 1; i <= n; i++)
              '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
          ].join()}</Types>'))
      ..addFile(ArchiveFile.string('_rels/.rels', '$_head'
          '<Relationships xmlns="$_ns/package/2006/relationships">'
          '<Relationship Id="rId1" Type="$_ns/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
          '</Relationships>'))
      ..addFile(ArchiveFile.string('xl/workbook.xml', '$_head'
          '<workbook xmlns="$_ns/spreadsheetml/2006/main" xmlns:r="$_ns/officeDocument/2006/relationships"><sheets>'
          '${[
            for (var i = 1; i <= n; i++)
              '<sheet name="${_esc(names[i - 1])}" sheetId="$i" r:id="rId$i"/>',
          ].join()}</sheets></workbook>'))
      ..addFile(ArchiveFile.string('xl/_rels/workbook.xml.rels', '$_head'
          '<Relationships xmlns="$_ns/package/2006/relationships">'
          '${[
            for (var i = 1; i <= n; i++)
              '<Relationship Id="rId$i" Type="$_ns/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>',
          ].join()}'
          '<Relationship Id="rId${n + 1}" Type="$_ns/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
          '</Relationships>'))
      ..addFile(ArchiveFile.string('xl/styles.xml', _styles));
    for (var i = 0; i < n; i++) {
      a.addFile(ArchiveFile.string(
          'xl/worksheets/sheet${i + 1}.xml', _sheet(r.sheets[i])));
    }
    return ZipEncoder().encodeBytes(a);
  }

  static const _styles = '$_head'
      '<styleSheet xmlns="$_ns/spreadsheetml/2006/main">'
      '<numFmts count="1"><numFmt numFmtId="164" formatCode="dd/mm/yyyy"/></numFmts>'
      '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts>'
      '<fills count="3"><fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FF2E7D32"/><bgColor indexed="64"/></patternFill></fill></fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      '<cellXfs count="6">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>'
      '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment vertical="top"/></xf>'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment vertical="top"/></xf>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyAlignment="1"><alignment horizontal="left" vertical="top"/></xf>'
      '</cellXfs></styleSheet>';

  static String _sheet(ExportSheet s) {
    final last = column(s.columns.length - 1);
    final b = StringBuffer('$_head'
        '<worksheet xmlns="$_ns/spreadsheetml/2006/main">'
        '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
        '<cols>');
    for (var i = 0; i < s.columns.length; i++) {
      b.write('<col min="${i + 1}" max="${i + 1}" width="${_width(s, i)}" customWidth="1"/>');
    }
    b.write('</cols><sheetData><row r="1">');
    for (var i = 0; i < s.columns.length; i++) {
      b.write(_text('${column(i)}1', s.columns[i].name, _sHead));
    }
    b.write('</row>');
    for (var y = 0; y < s.rows.length; y++) {
      b.write('<row r="${y + 2}">');
      for (var x = 0; x < s.rows[y].length; x++) {
        final ref = '${column(x)}${y + 2}';
        switch (s.rows[y][x]) {
          case null:
            break;
          case final DateTime d:
            b.write('<c r="$ref" s="$_sDate"><v>${serial(d)}</v></c>');
          case final num v:
            final st = s.columns[x].type == ExportType.money && v == v.roundToDouble()
                ? _sMoney : _sNumber;
            b.write('<c r="$ref" s="$st"><v>${_num(v)}</v></c>');
          case final v:
            b.write(_text(ref, '$v', _sText));
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData><autoFilter ref="A1:$last${s.rows.length + 1}"/></worksheet>');
    return b.toString();
  }

  static String _text(String ref, String v, int style) => v.isEmpty
      ? ''
      : '<c r="$ref" s="$style" t="inlineStr"><is><t xml:space="preserve">${_esc(v)}</t></is></c>';

  static int _width(ExportSheet s, int i) {
    if (s.columns[i].type == ExportType.date) return 13;
    var w = s.columns[i].name.length;
    for (final r in s.rows) {
      final v = r[i];
      final n = v is num ? _num(v).length + 3 : '${v ?? ''}'.length;
      if (n > w) w = n;
    }
    return (w + 3).clamp(10, 48);
  }

  /// 0 → A, 26 → AA.
  static String column(int i) {
    var n = i + 1;
    var s = '';
    while (n > 0) {
      n--;
      s = String.fromCharCode(65 + n % 26) + s;
      n ~/= 26;
    }
    return s;
  }

  /// Số ngày kiểu Excel (1/1/1900 = 1).
  static int serial(DateTime d) => DateTime.utc(d.year, d.month, d.day)
      .difference(DateTime.utc(1899, 12, 30))
      .inDays;

  /// Tên trang tính: tối đa 31 ký tự, không có ký tự cấm, không trùng.
  static List<String> _sheetNames(List<String> raw) {
    final out = <String>[];
    for (final r in raw) {
      var s = r.replaceAll(RegExp(r'[\\/*?:\[\]]'), ' ').trim();
      if (s.length > 31) s = s.substring(0, 31);
      final base = s;
      for (var i = 2; out.contains(s); i++) {
        s = '${base.length > 28 ? base.substring(0, 28) : base} $i';
      }
      out.add(s);
    }
    return out;
  }

  static String _esc(String s) {
    // Bỏ ký tự điều khiển (XML không nhận); ô Excel tối đa 32.767 ký tự.
    var t = s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]'), '');
    if (t.length > 32000) t = t.substring(0, 32000);
    return t
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }
}

// ================================================================ PDF ảnh

/// Tập ảnh PDF: hai ảnh một trang A4, dưới mỗi ảnh là mã + ngày + chú thích
/// không dấu (phông có sẵn của PDF không có chữ tiếng Việt; tên đầy đủ nằm ở
/// bảng Ảnh). Ảnh JPEG đưa thẳng vào, không nén lại.
class PhotoPdf {
  final _out = BytesBuilder(copy: false);
  final _offsets = <int>[];
  final _pages = <int>[];
  final _slots = <({int obj, double w, double h, String caption})>[];

  static const _w = 595.0, _h = 842.0, _margin = 30.0, _caption = 24.0;

  PhotoPdf() {
    _raw('%PDF-1.4\n%');
    _out.add(const [0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
    // 1 = Catalog, 2 = Pages (ghi cuối), 3 = phông.
    _offsets.addAll([0, 0, 0]);
    _offsets[2] = _out.length;
    _raw('3 0 obj\n<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>\nendobj\n');
  }

  bool get isEmpty => _pages.isEmpty && _slots.isEmpty;

  void _raw(String s) => _out.add(latin1.encode(s));

  int _obj(String dict, [Uint8List? stream]) {
    _offsets.add(_out.length);
    final id = _offsets.length;
    _raw('$id 0 obj\n$dict\n');
    if (stream != null) {
      _raw('stream\n');
      _out.add(stream);
      _raw('\nendstream\n');
    }
    _raw('endobj\n');
    return id;
  }

  /// Thêm một ảnh JPEG; false nếu dữ liệu không phải JPEG đọc được.
  bool add(Uint8List jpg, String caption) {
    final info = jpegSize(jpg);
    if (info == null) return false;
    final space = switch (info.channels) {
      1 => '/DeviceGray',
      4 => '/DeviceCMYK',
      _ => '/DeviceRGB',
    };
    final id = _obj(
        '<</Type/XObject/Subtype/Image/Width ${info.width}/Height ${info.height}'
        '/ColorSpace$space/BitsPerComponent 8/Filter/DCTDecode/Length ${jpg.length}>>',
        jpg);
    _slots.add((
      obj: id,
      w: info.width.toDouble(),
      h: info.height.toDouble(),
      caption: caption,
    ));
    if (_slots.length == 2) _flush();
    return true;
  }

  void _flush() {
    if (_slots.isEmpty) return;
    const boxW = _w - 2 * _margin;
    const boxH = (_h - 2 * _margin) / 2 - _caption;
    final c = StringBuffer();
    for (var i = 0; i < _slots.length; i++) {
      final s = _slots[i];
      final k = boxW / s.w < boxH / s.h ? boxW / s.w : boxH / s.h;
      final w = s.w * k, h = s.h * k;
      final top = _h - _margin - i * (boxH + _caption);
      final x = (_w - w) / 2, y = top - h;
      c
        ..write('q ${w.toStringAsFixed(2)} 0 0 ${h.toStringAsFixed(2)} '
            '${x.toStringAsFixed(2)} ${y.toStringAsFixed(2)} cm /Im$i Do Q\n')
        ..write('BT /F1 10 Tf $_margin ${(y - 13).toStringAsFixed(2)} Td '
            '(${_ascii(s.caption)}) Tj ET\n');
    }
    final body = latin1.encode(c.toString());
    final content = _obj('<</Length ${body.length}>>', body);
    _pages.add(_obj('<</Type/Page/Parent 2 0 R/MediaBox[0 0 $_w $_h]'
        '/Resources<</Font<</F1 3 0 R>>/XObject<<${[
      for (var i = 0; i < _slots.length; i++) '/Im$i ${_slots[i].obj} 0 R',
    ].join()}>>>>/Contents $content 0 R>>'));
    _slots.clear();
  }

  Uint8List finish() {
    _flush();
    _offsets[0] = _out.length;
    _raw('1 0 obj\n<</Type/Catalog/Pages 2 0 R>>\nendobj\n');
    _offsets[1] = _out.length;
    _raw('2 0 obj\n<</Type/Pages/Count ${_pages.length}/Kids['
        '${_pages.map((p) => '$p 0 R').join(' ')}]>>\nendobj\n');
    final xref = _out.length;
    _raw('xref\n0 ${_offsets.length + 1}\n0000000000 65535 f \n');
    for (final o in _offsets) {
      _raw('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    _raw('trailer\n<</Size ${_offsets.length + 1}/Root 1 0 R>>\n'
        'startxref\n$xref\n%%EOF\n');
    return _out.takeBytes();
  }

  static String _ascii(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      final c = String.fromCharCode(r);
      final f = c == ' ' ? c : VnText.fold(c);
      b.write(c == c.toLowerCase() ? f : f.toUpperCase());
    }
    var t = b.toString().replaceAll(RegExp(r'[^\x20-\x7E]'), '');
    if (t.length > 95) t = '${t.substring(0, 92)}...';
    return t
        .replaceAll(r'\', r'\\')
        .replaceAll('(', r'\(')
        .replaceAll(')', r'\)');
  }

  /// Kích thước và số kênh màu ghi trong JPEG; null nếu không phải JPEG.
  static ({int width, int height, int channels})? jpegSize(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2;
    while (i + 9 < b.length) {
      if (b[i] != 0xFF) return null;
      final m = b[i + 1];
      if (m == 0xFF) {
        i++;
        continue;
      }
      // SOF0…SOF15 trừ DHT, JPG, DAC.
      if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
        final h = b[i + 5] << 8 | b[i + 6], w = b[i + 7] << 8 | b[i + 8];
        return w == 0 || h == 0 ? null : (width: w, height: h, channels: b[i + 9]);
      }
      i += 2 + (b[i + 2] << 8 | b[i + 3]);
    }
    return null;
  }
}
