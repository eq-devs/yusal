// The adjacent strings are pieces of XML: a space between them would be data.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;

/// One sheet of a workbook: cells are text, numbers or nothing.
class XlsxSheet {
  XlsxSheet(this.name, this.rows, {this.head = 1});
  final String name;
  final List<List<Object?>> rows;

  /// How many of the first rows are headings: bold, and always in view.
  final int head;
}

/// A workbook Excel, Numbers and LibreOffice open. Text is written as text,
/// so nothing anyone typed can become a formula.
/// [onEachPage] is printed at the top of every page of every sheet.
Uint8List writeXlsx(List<XlsxSheet> sheets, {String onEachPage = ''}) {
  final names = <String>{};
  final titles = [for (final s in sheets) _title(s.name, names)];
  final files = <String, String>{
    '[Content_Types].xml':
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
            '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
            '<Default Extension="xml" ContentType="application/xml"/>'
            '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
            '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
            '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
            '</Types>',
    '_rels/.rels': '<Relationships xmlns="$_package">'
        '<Relationship Id="rId1" Type="$_office/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
    'xl/workbook.xml': '<workbook xmlns="$_main" xmlns:r="$_office"><sheets>'
        '${[for (final (i, t) in titles.indexed) '<sheet name="${_escape(t)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
    'xl/_rels/workbook.xml.rels': '<Relationships xmlns="$_package">'
        '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="$_office/worksheet" Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="$_office/styles" Target="styles.xml"/>'
        '</Relationships>',
    // 0 plain, 1 heading, 2 whole number, 3 number with a fraction.
    'xl/styles.xml': '<styleSheet xmlns="$_main">'
        '<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.00##"/></numFmts>'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border/></borders>'
        '<cellStyleXfs count="1"><xf/></cellStyleXfs>'
        '<cellXfs count="4"><xf xfId="0"/>'
        '<xf xfId="0" fontId="1" applyFont="1"/>'
        '<xf xfId="0" numFmtId="3" applyNumberFormat="1"/>'
        '<xf xfId="0" numFmtId="164" applyNumberFormat="1"/></cellXfs>'
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
        '</styleSheet>',
    for (final (i, s) in sheets.indexed)
      'xl/worksheets/sheet${i + 1}.xml': _sheet(s, onEachPage),
  };
  final archive = Archive();
  for (final f in files.entries) {
    archive.add(ArchiveFile.bytes(
        f.key,
        utf8.encode(
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n${f.value}')));
  }
  return ZipEncoder().encodeBytes(archive);
}

const _main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
const _office =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _package = 'http://schemas.openxmlformats.org/package/2006/relationships';

String _sheet(XlsxSheet s, String onEachPage) {
  final columns = s.rows.fold(0, (m, r) => r.length > m ? r.length : m);
  int width(int c) {
    var w = 8;
    for (final r in s.rows) {
      if (c >= r.length || r[c] == null) continue;
      // Chinese characters are two wide.
      final n = '${r[c]}'.runes.fold(0, (a, x) => a + (x > 0x2e80 ? 2 : 1)) + 2;
      if (n > w) w = n;
    }
    return w > 60 ? 60 : w;
  }

  final out = StringBuffer('<worksheet xmlns="$_main">');
  if (s.head > 0) {
    out.write('<sheetViews><sheetView workbookViewId="0">'
        '<pane ySplit="${s.head}" topLeftCell="A${s.head + 1}" activePane="bottomLeft" state="frozen"/>'
        '</sheetView></sheetViews>');
  }
  if (columns > 0) {
    out.write('<cols>');
    for (var c = 0; c < columns; c++) {
      out.write(
          '<col min="${c + 1}" max="${c + 1}" width="${width(c)}" customWidth="1"/>');
    }
    out.write('</cols>');
  }
  out.write('<sheetData>');
  for (final (r, row) in s.rows.indexed) {
    out.write('<row r="${r + 1}">');
    for (final (c, v) in row.indexed) {
      final at = '${_column(c)}${r + 1}';
      if (v == null || v == '') continue;
      if (v is num && v.isFinite) {
        final whole = v == v.roundToDouble();
        out.write(
            '<c r="$at" s="${whole ? 2 : 3}"><v>${whole ? v.round() : v}</v></c>');
      } else {
        out.write('<c r="$at" t="inlineStr"${r < s.head ? ' s="1"' : ''}>'
            '<is><t xml:space="preserve">${_escape('$v')}</t></is></c>');
      }
    }
    out.write('</row>');
  }
  out.write('</sheetData>');
  if (onEachPage.isNotEmpty) {
    // "&" starts a code in a header, "&&" is the sign itself.
    out.write('<headerFooter><oddHeader>'
        '${_escape('&C${onEachPage.replaceAll('&', '&&')}')}'
        '</oddHeader></headerFooter>');
  }
  out.write('</worksheet>');
  return out.toString();
}

String _column(int c) =>
    (c >= 26 ? _column(c ~/ 26 - 1) : '') + String.fromCharCode(65 + c % 26);

/// A sheet name Excel takes: no reserved marks, 31 characters, no two the
/// same.
String _title(String name, Set<String> taken) {
  final clean = name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
  final base = clean.isEmpty ? 'Sheet' : clean;
  var title = base.length > 31 ? base.substring(0, 31) : base;
  for (var n = 2; !taken.add(title.toLowerCase()); n++) {
    final end = ' $n';
    final room = 31 - end.length;
    title = (base.length > room ? base.substring(0, room) : base) + end;
  }
  return title;
}

String _escape(String s) => s
    // What XML 1.0 cannot hold at all.
    .replaceAll(RegExp('[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
