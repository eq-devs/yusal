import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/util/image_pdf.dart';

/// A [width] x [height] picture whose pixel n is (n, n + 1, n + 2), opaque.
Uint8List picture(int width, int height) {
  final rgba = Uint8List(width * height * 4);
  for (var n = 0; n < width * height; n++) {
    rgba[n * 4] = n % 256;
    rgba[n * 4 + 1] = (n + 1) % 256;
    rgba[n * 4 + 2] = (n + 2) % 256;
    rgba[n * 4 + 3] = 255;
  }
  return rgba;
}

void main() {
  test('every cross-reference entry points at its object', () {
    final pdf = (ImagePdf.a4Landscape(title: 'Үй', creator: 'House design')
          ..addPage(picture(4, 3), 4, 3)
          ..addPage(picture(2, 2), 2, 2))
        .save();
    final text = latin1.decode(pdf);
    expect(text, startsWith('%PDF-1.4\n'));
    expect(text, endsWith('%%EOF\n'));

    final xref = int.parse(
        RegExp(r'startxref\n(\d+)\n%%EOF').firstMatch(text)!.group(1)!);
    expect(text.substring(xref), startsWith('xref\n0 10\n'));
    // Catalog, page tree, info, then three objects for each of two pages.
    final entries = RegExp(r'(\d{10}) 00000 n \n')
        .allMatches(text.substring(xref))
        .map((m) => int.parse(m.group(1)!))
        .toList();
    expect(entries, hasLength(9));
    for (var i = 0; i < entries.length; i++) {
      expect(text.substring(entries[i]), startsWith('${i + 1} 0 obj\n'));
    }
    expect(RegExp(r'/Type\s*/Page\b').allMatches(text), hasLength(2));
    expect(text, contains('/Count 2'));
    // "Үй" in UTF-16.
    expect(text, contains('/Title <FEFF04AE0439>'));
  });

  test('the image stream holds the pixels as RGB', () {
    final pdf = (ImagePdf.a4Landscape()..addPage(picture(4, 3), 4, 3)).save();
    final text = latin1.decode(pdf);
    final header = RegExp('/Width 4 /Height 3 /ColorSpace /DeviceRGB '
            r'/BitsPerComponent 8 /Filter /FlateDecode /Length (\d+) >>\nstream\n')
        .firstMatch(text)!;
    final length = int.parse(header.group(1)!);
    final stream = pdf.sublist(header.end, header.end + length);
    expect(text.substring(header.end + length), startsWith('\nendstream\n'));
    expect(const ZLibDecoder().decodeBytes(stream), [
      for (var n = 0; n < 12; n++) ...[n, n + 1, n + 2]
    ]);
  });

  test('a picture is scaled to fit the page and centred', () {
    final pdf = (ImagePdf(pageWidth: 200, pageHeight: 100)
          ..addPage(picture(10, 10), 10, 10))
        .save();
    // Ten pixels square on a 200 x 100 page: 100 points square, 50 in.
    expect(latin1.decode(pdf),
        contains('q 100.00 0 0 100.00 50.00 0.00 cm /Im Do Q'));
  });

  test('pixel data of the wrong size is refused', () {
    expect(() => ImagePdf.a4Landscape().addPage(Uint8List(10), 4, 3),
        throwsArgumentError);
  });
}
