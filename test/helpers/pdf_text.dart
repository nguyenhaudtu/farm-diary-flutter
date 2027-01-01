import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Đọc lại chữ trong PDF qua bảng ToUnicode, như khi chép chữ hay đưa cho AI.
/// [text] bỏ hết khoảng trắng (PDF đặt từng từ riêng).
class PdfText {
  PdfText(Uint8List bytes) {
    final raw = latin1.decode(bytes);
    pages = RegExp(r'/Type\s*/Page(?![a-zA-Z])').allMatches(raw).length;
    widePages = RegExp(r'/MediaBox\s*\[\s*0\s+0\s+([\d.]+)\s+([\d.]+)')
        .allMatches(raw)
        .where((m) => double.parse(m[1]!) > double.parse(m[2]!))
        .length;
    images = RegExp(r'/Subtype\s*/Image').allMatches(raw).length;

    // Số đối tượng → (từ điển, nội dung đã giải nén).
    final objs = <int, (String, String)>{};
    for (final m in RegExp(r'(\d+) 0 obj').allMatches(raw)) {
      final end = raw.indexOf('endobj', m.end);
      final st = raw.indexOf('stream', m.end);
      if (st < 0 || st > end) {
        objs[int.parse(m[1]!)] = (raw.substring(m.end, end), '');
        continue;
      }
      final dict = raw.substring(m.end, st);
      final len = RegExp(r'/Length\s+(\d+)').firstMatch(dict);
      if (len == null || dict.contains('/Image')) continue;
      var a = st + 6;
      if (raw[a] == '\r') a++;
      if (raw[a] == '\n') a++;
      var data = bytes.sublist(a, a + int.parse(len[1]!));
      if (dict.contains('FlateDecode')) {
        data = Uint8List.fromList(zlib.decode(data));
      }
      objs[int.parse(m[1]!)] = (dict, latin1.decode(data));
    }

    // Tên phông (/F12) → bảng mã → chữ.
    final fonts = <String, Map<int, String>>{};
    for (final o in objs.values) {
      for (final f in RegExp(r'/(F\d+)\s+(\d+) 0 R').allMatches(o.$1)) {
        final font = objs[int.parse(f[2]!)]?.$1 ?? '';
        final cmap = RegExp(r'/ToUnicode\s+(\d+) 0 R').firstMatch(font);
        if (cmap != null) {
          fonts[f[1]!] = _cmap(objs[int.parse(cmap[1]!)]!.$2);
        }
      }
    }
    final b = StringBuffer();
    for (final o in objs.values) {
      if (!o.$2.contains(' Tf')) continue;
      var map = const <int, String>{};
      for (final t in RegExp(r'/(F\d+)\s+[\d.]+\s+Tf|<([0-9A-Fa-f]+)>')
          .allMatches(o.$2)) {
        if (t[1] != null) {
          map = fonts[t[1]!] ?? const {};
        } else {
          for (var i = 0; i + 4 <= t[2]!.length; i += 4) {
            b.write(map[int.parse(t[2]!.substring(i, i + 4), radix: 16)] ?? '');
          }
        }
      }
    }
    text = b.toString().replaceAll(RegExp(r'\s'), '');
  }

  late final int pages;
  /// Số trang nằm ngang.
  late final int widePages;
  late final int images;
  late final String text;

  static Map<int, String> _cmap(String s) {
    String uni(String h) => String.fromCharCodes([
          for (var i = 0; i + 4 <= h.length; i += 4)
            int.parse(h.substring(i, i + 4), radix: 16),
        ]);
    final out = <int, String>{};
    for (final m in RegExp(r'^<([0-9A-Fa-f]{4})>\s*<([0-9A-Fa-f]+)>\s*$',
            multiLine: true)
        .allMatches(s)) {
      out[int.parse(m[1]!, radix: 16)] = uni(m[2]!);
    }
    return out;
  }
}
