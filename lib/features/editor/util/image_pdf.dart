import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Writes a PDF in which every page is one picture, scaled to fit the page
/// and centred. That is all the drawing export needs, so the app does not
/// carry a general PDF library and the image decoders it brings.
class ImagePdf {
  ImagePdf(
      {required this.pageWidth,
      required this.pageHeight,
      this.title,
      this.creator});

  /// A4 on its side, in points.
  ImagePdf.a4Landscape({String? title, String? creator})
      : this(
            pageWidth: 841.89,
            pageHeight: 595.28,
            title: title,
            creator: creator);

  /// Page size in points (1/72 inch).
  final double pageWidth;
  final double pageHeight;
  final String? title;
  final String? creator;

  final _pages = <_Page>[];

  int get pageCount => _pages.length;

  /// Adds a page showing [rgba]: [width] x [height] pixels, four bytes each,
  /// as `ImageByteFormat.rawRgba` gives them. The picture must be opaque;
  /// alpha is dropped.
  void addPage(Uint8List rgba, int width, int height) {
    if (rgba.length != width * height * 4) {
      throw ArgumentError('rgba holds ${rgba.length} bytes, '
          'expected ${width * height * 4} for ${width}x$height');
    }
    final rgb = Uint8List(width * height * 3);
    for (var s = 0, d = 0; s < rgba.length; s += 4, d += 3) {
      rgb[d] = rgba[s];
      rgb[d + 1] = rgba[s + 1];
      rgb[d + 2] = rgba[s + 2];
    }
    // Compressed here so only one page of raw pixels is held at a time.
    _pages.add(_Page(const ZLibEncoder().encodeBytes(rgb), width, height));
  }

  Uint8List save() {
    final out = BytesBuilder(copy: false);
    final offsets = <int>[];
    void text(String s) => out.add(latin1.encode(s));
    void object(String body, [Uint8List? stream]) {
      offsets.add(out.length);
      text('${offsets.length} 0 obj\n$body\n');
      if (stream != null) {
        text('stream\n');
        out.add(stream);
        text('\nendstream\n');
      }
      text('endobj\n');
    }

    // Objects 1-3 are the catalog, the page tree and the info; each page
    // then takes three: the page, its content and its image.
    int pageObject(int i) => 4 + i * 3;

    text('%PDF-1.4\n');
    // A comment of high bytes tells tools the file is binary.
    out.add(const [0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
    object('<< /Type /Catalog /Pages 2 0 R >>');
    object('<< /Type /Pages /Count ${_pages.length} /Kids ['
        '${[for (var i = 0; i < _pages.length; i++) '${pageObject(i)} 0 R'].join(' ')}'
        '] >>');
    object('<<'
        '${title == null ? '' : ' /Title ${_textString(title!)}'}'
        '${creator == null ? '' : ' /Creator ${_textString(creator!)}'}'
        ' >>');
    for (var i = 0; i < _pages.length; i++) {
      final page = _pages[i];
      final scale =
          math.min(pageWidth / page.width, pageHeight / page.height);
      final w = page.width * scale;
      final h = page.height * scale;
      final content = latin1.encode('q ${_n(w)} 0 0 ${_n(h)} '
          '${_n((pageWidth - w) / 2)} ${_n((pageHeight - h) / 2)} cm '
          '/Im Do Q');
      object('<< /Type /Page /Parent 2 0 R '
          '/MediaBox [0 0 ${_n(pageWidth)} ${_n(pageHeight)}] '
          '/Resources << /XObject << /Im ${pageObject(i) + 2} 0 R >> >> '
          '/Contents ${pageObject(i) + 1} 0 R >>');
      object('<< /Length ${content.length} >>', content);
      object(
          '<< /Type /XObject /Subtype /Image '
          '/Width ${page.width} /Height ${page.height} '
          '/ColorSpace /DeviceRGB /BitsPerComponent 8 '
          '/Filter /FlateDecode /Length ${page.data.length} >>',
          page.data);
    }
    final xref = out.length;
    text('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
    for (final offset in offsets) {
      text('${offset.toString().padLeft(10, '0')} 00000 n \n');
    }
    text('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R /Info 3 0 R >>\n'
        'startxref\n$xref\n%%EOF\n');
    return out.takeBytes();
  }
}

class _Page {
  const _Page(this.data, this.width, this.height);
  final Uint8List data;
  final int width;
  final int height;
}

String _n(double v) => v.toStringAsFixed(2);

/// Any text as a PDF string: UTF-16, big end first, written in hex.
String _textString(String s) {
  final hex = StringBuffer('<FEFF');
  for (final unit in s.codeUnits) {
    hex.write(unit.toRadixString(16).padLeft(4, '0').toUpperCase());
  }
  hex.write('>');
  return hex.toString();
}
