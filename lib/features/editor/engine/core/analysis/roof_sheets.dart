import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/linear_cut.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// Every sheet of a metal roof: which slope it lies on, which row, how
/// long to order it. Sheets run up the slope side by side; one that would
/// be longer than can be made is laid in two or more with a lap. Laps and
/// cuts are in the lengths, so nothing is added for waste afterwards. Pure
/// Dart; millimetres.

class RoofSheet {
  const RoofSheet(
      {required this.number,
      required this.face,
      required this.row,
      required this.u,
      required this.width,
      required this.v,
      required this.length,
      required this.net,
      required this.cut});

  /// The number written on the sheet, 1 up through the whole roof.
  final int number;
  final String face;

  /// Its row along the eaves, from 1.
  final int row;

  /// Where its cover starts along the eaves and up the slope, and what of
  /// the eaves it covers.
  final double u;
  final double width;
  final double v;

  /// As ordered.
  final int length;

  /// Slope it covers that no other sheet does, mm².
  final double net;

  /// It is trimmed to a slant, a hole or the end of the slope.
  final bool cut;
}

class FaceSheets {
  const FaceSheets(
      {required this.face, required this.sheets, required this.fromEnd});
  final RoofFace face;
  final List<RoofSheet> sheets;

  /// Laying starts from the far end of the eaves.
  final bool fromEnd;
}

class SheetPlan {
  const SheetPlan(this.spec, this.faces);
  final SheetSpec spec;
  final List<FaceSheets> faces;
  Iterable<RoofSheet> get sheets => faces.expand((f) => f.sheets);
  int get count => faces.fold(0, (s, f) => s + f.sheets.length);

  /// Total length of the sheets, mm, and what they measure by their
  /// overall width and by the width they cover, m².
  int get length => sheets.fold(0, (s, p) => s + p.length);
  double get gross => length * spec.total / 1e6;
  double get covered => length * spec.cover / 1e6;

  /// What is paid for, m²: by one width or the other, as it is priced.
  double get priced => spec.byCover ? covered : gross;

  /// The slopes themselves, chimneys taken out, m².
  double get net =>
      faces.fold(0.0, (s, f) => s + f.face.area - f.face.holeArea) / 1e6;

  /// Steel in side and end laps, and cut away, m².
  double get lapped => gross - covered + _endLaps * spec.cover / 1e6;
  double get wasted => math.max(0, gross - lapped - net);
  double get _endLaps {
    // A sheet that starts above another in its row laps over it.
    var joints = 0;
    for (final f in faces) {
      for (final (i, p) in f.sheets.indexed) {
        if (i > 0 &&
            f.sheets[i - 1].row == p.row &&
            (f.sheets[i - 1].v + f.sheets[i - 1].length - spec.lap - p.v)
                    .abs() <
                1) {
          joints++;
        }
      }
    }
    return joints * spec.lap.toDouble();
  }

  /// How many of each length to order, longest first.
  Map<int, int> get order {
    final out = <int, int>{};
    for (final p in sheets) {
      out[p.length] = (out[p.length] ?? 0) + 1;
    }
    return {
      for (final l in out.keys.toList()..sort((a, b) => b - a)) l: out[l]!
    };
  }
}

/// Rows of sheets it takes to cover [width] along the eaves.
int sheetRows(double width, double cover, {double? first}) {
  final w1 = first ?? cover;
  if (width <= 0) return 0;
  return width <= w1 + 0.01 ? 1 : 1 + ((width - w1) / cover - 1e-5).ceil();
}

/// Lengths that cover a slope [length] long, each at most [SheetSpec.longest]
/// with the lap over the one below, going up by the maker's step.
List<int> sheetLengths(double length, SheetSpec s) {
  if (s.problem != null) throw ArgumentError.value(s.toJson(), 'spec');
  final limit = s.longest ~/ s.step * s.step;
  if (length <= 0) return [0];
  final n = segmentCount(length.ceil(), limit, s.lap);
  final required = length + (n - 1) * s.lap;
  return List.filled(n, (required / (n * s.step)).ceil() * s.step);
}

/// Lays [faces] with [spec]. Each slope is tried from both ends and, when
/// it is not a plain rectangle, shifted along; the one that takes least
/// steel wins, then the one with fewer sheets.
SheetPlan laySheets(List<RoofFace> faces, SheetSpec spec) {
  if (spec.problem != null) {
    throw ArgumentError.value(spec.toJson(), 'spec', 'not a sheet');
  }
  final out = <FaceSheets>[];
  var number = 0;
  for (final face in faces) {
    final cover = spec.cover.toDouble();
    final plain = face.pieces.length == 1 &&
        (face.area - face.width * face.rise).abs() < 1;
    final rows = sheetRows(face.width, cover);
    final spare = rows * cover - face.width;
    List<(int, double, double, int, double, bool)>? best;
    var bestLength = 0;
    var bestEnd = false;
    for (final end in [false, true]) {
      for (var k = 0; k < (plain || spare < 1 ? 1 : 5); k++) {
        // The first row may hang over its end by part of what is spare.
        final shift = spare * k / 4;
        final laid = <(int, double, double, int, double, bool)>[];
        for (var i = 0; i < rows; i++) {
          final a = i * cover - shift;
          final u0 = end ? face.width - a - cover : a;
          final spans = face.between(u0, u0 + cover);
          for (final (v0, v1) in spans) {
            final lengths = sheetLengths(v1 - v0, spec);
            final box = cover * (v1 - v0);
            final part = face.clipped(u0, u0 + cover, v0, v1);
            final holed = face.holes.any((h) =>
                h.any((q) => q.u > u0 && q.u < u0 + cover) &&
                h.any((q) => q.v > v0 && q.v < v1));
            var v = v0;
            for (final (j, l) in lengths.indexed) {
              final top = math.min(v1, v + l);
              final from = j == 0 ? v0 : v + spec.lap;
              laid.add((
                i + 1,
                u0,
                v,
                l,
                face.clipped(u0, u0 + cover, from, top),
                holed || part < box - 1 || v + l > v1 + spec.step
              ));
              v += l - spec.lap;
            }
          }
        }
        final length = laid.fold(0, (s, p) => s + p.$4);
        if (best == null ||
            length < bestLength ||
            (length == bestLength && laid.length < best.length)) {
          best = laid;
          bestLength = length;
          bestEnd = end;
        }
      }
    }
    out.add(FaceSheets(face: face, fromEnd: bestEnd, sheets: [
      for (final (row, u, v, l, net, cut) in best!)
        RoofSheet(
            number: ++number,
            face: face.id,
            row: row,
            u: u,
            width: cover,
            v: v,
            length: l,
            net: net,
            cut: cut)
    ]));
  }
  return SheetPlan(spec, List.unmodifiable(out));
}

/// The sheets of [doc]'s roof, or null when it is not laid with sheets.
SheetPlan? roofSheets(HouseDocument doc) {
  final c = doc.extras.exterior.roof;
  if (c != RoofCovering.metalTile &&
      c != RoofCovering.profiled &&
      c != RoofCovering.seam) {
    return null;
  }
  final shape = roofShape(doc);
  if (shape == null) return null;
  final spec = doc.extras.cost.details.sheet ?? SheetSpec.usual(c);
  final kept = _laid[shape];
  if (kept != null && kept.spec == spec) return kept;
  return _laid[shape] = laySheets(shape.faces, spec);
}

/// The sheets last laid on each roof.
final _laid = Expando<SheetPlan>('roofSheets');
