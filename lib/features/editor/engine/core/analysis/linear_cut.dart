import 'dart:math' as math;

/// Cutting lengths out of the lengths a yard sells: rafters out of 6 m
/// timber, roof sheets out of stock sheets. Every mother piece is
/// accounted for to the millimetre, a length that cannot be had in one
/// piece is said to be impossible rather than joined, and the answer says
/// whether it is known to be the least or only a good one. Pure Dart; all
/// lengths are whole millimetres.

/// One finished length. [splice] says the length may be joined from
/// shorter ones (a wall plate, a batten); without it it comes whole.
class CutNeed {
  const CutNeed(this.id, this.length, {this.splice = false, this.from = ''});
  final String id;
  final int length;
  final bool splice;

  /// The part of the house it goes to: a roof face, a wall.
  final String from;
}

/// One finished length on a mother piece, [at] from its start.
typedef Cut = ({String id, int at, int length, String from});

/// A mother piece as bought and what is cut from it.
class CutBar {
  const CutBar(
      {required this.number,
      required this.stock,
      required this.cuts,
      required this.kerf,
      required this.offcut,
      required this.scrap});
  final int number;
  final int stock;
  final List<Cut> cuts;

  /// Lost to the saw, mm.
  final int kerf;

  /// Left over long enough to use again, or too short to.
  final int offcut;
  final int scrap;
  int get used => cuts.fold(0, (s, c) => s + c.length);
}

class CutPlan {
  const CutPlan(
      {required this.bars, required this.impossible, required this.proven});
  final List<CutBar> bars;

  /// Needs longer than any stock that may not be joined: they wait for a
  /// longer length or a designer's word.
  final List<CutNeed> impossible;

  /// No plan can buy less length; false when it is only a good plan.
  final bool proven;
  bool get feasible => impossible.isEmpty;
  int get bought => bars.fold(0, (s, b) => s + b.stock);
  int get used => bars.fold(0, (s, b) => s + b.used);
  int get offcut => bars.fold(0, (s, b) => s + b.offcut);

  /// How many of each stock length to order.
  Map<int, int> get order {
    final out = <int, int>{};
    for (final b in bars) {
      out[b.stock] = (out[b.stock] ?? 0) + 1;
    }
    return out;
  }
}

/// How many joined lengths of at most [longest] with [lap] over each other
/// make up [length].
int segmentCount(int length, int longest, int lap) {
  if (length <= 0 || lap < 0 || longest <= lap) {
    throw ArgumentError('No joining $length from $longest with a lap of $lap');
  }
  return length <= longest
      ? 1
      : ((length - lap) / (longest - lap) - 1e-9).ceil();
}

/// Members at most [step] apart along [run], one at each end.
int membersAlong(num run, num step) {
  if (run <= 0 || step <= 0) return 0;
  return (run / step - 1e-9).ceil() + 1;
}

/// Cuts [needs] out of [stocks]. [kerf] is lost at each saw cut; a mother
/// piece used to its very end needs no last cut. Leftovers of [keep] and
/// more are offcuts to use again. The same input always gives the same
/// plan; [cancelled] stops the search for a better one and leaves the good
/// one it has.
CutPlan cutLengths(List<CutNeed> needs, List<int> stocks,
    {int kerf = 0, int keep = 500, bool Function()? cancelled}) {
  if (stocks.isEmpty || stocks.any((s) => s <= 0) || kerf < 0) {
    throw ArgumentError('No stock to cut from');
  }
  final sizes = {...stocks}.toList()..sort();
  final longest = sizes.last;
  final impossible = <CutNeed>[];
  final pieces = <CutNeed>[];
  for (final n in needs) {
    if (n.length <= 0) continue;
    if (n.length <= longest) {
      pieces.add(n);
    } else if (!n.splice) {
      impossible.add(n);
    } else {
      var left = n.length;
      for (var i = 1; left > 0; i++) {
        final l = math.min(left, longest);
        pieces.add(CutNeed('${n.id}.$i', l, splice: true, from: n.from));
        left -= l;
      }
    }
  }
  final order = [for (var i = 0; i < pieces.length; i++) i]..sort((a, b) =>
      pieces[a].length != pieces[b].length
          ? pieces[b].length.compareTo(pieces[a].length)
          : a.compareTo(b));
  final sorted = [for (final i in order) pieces[i]];

  // A first plan: longest piece first into the fullest mother piece that
  // still takes it.
  List<List<CutNeed>> fill(int stock) {
    final bins = <List<CutNeed>>[];
    final room = <int>[];
    for (final p in sorted) {
      var best = -1;
      for (var i = 0; i < bins.length; i++) {
        final after = room[i] - kerf - p.length;
        if (after >= 0 && (best < 0 || room[i] < room[best])) best = i;
      }
      if (best < 0) {
        bins.add([p]);
        room.add(stock - p.length);
      } else {
        bins[best].add(p);
        room[best] -= kerf + p.length;
      }
    }
    return bins;
  }

  int length(List<CutNeed> bin) =>
      bin.fold(0, (s, p) => s + p.length) + kerf * (bin.length - 1);
  int shortestFor(List<CutNeed> bin) =>
      sizes.firstWhere((s) => s >= length(bin));
  int cost(List<List<CutNeed>> bins) =>
      bins.fold(0, (s, b) => s + shortestFor(b));

  var best = <List<CutNeed>>[];
  if (sorted.isNotEmpty) {
    for (final s in sizes.reversed) {
      if (sorted.first.length > s) continue;
      final plan = fill(s);
      if (best.isEmpty ||
          cost(plan) < cost(best) ||
          (cost(plan) == cost(best) && plan.length < best.length)) {
        best = plan;
      }
    }
  }

  // The least length any plan can buy: with one stock length, whole
  // pieces of it; a piece over half the stock never shares with another.
  final net = sorted.fold(0, (s, p) => s + p.length);
  int least() {
    if (sorted.isEmpty) return 0;
    if (sizes.length > 1) return net;
    final s = sizes.single;
    final byLength = ((net + kerf * sorted.length) / (s + kerf) - 1e-12).ceil();
    final lonely = sorted.where((p) => 2 * p.length + kerf > s).length;
    return math.max(byLength, lonely) * s;
  }

  var proven = cost(best) <= least();
  if (!proven && sorted.length <= 12) {
    // Few enough to try every way, leaving out what is already dearer.
    var steps = 0;
    var stopped = false;
    final bins = <List<CutNeed>>[];
    void place(int i) {
      if (stopped) return;
      if (++steps > 400000 ||
          (steps & 1023) == 0 && cancelled?.call() == true) {
        stopped = true;
        return;
      }
      if (cost(bins) >= cost(best)) return;
      if (i == sorted.length) {
        best = [
          for (final b in bins) [...b]
        ];
        return;
      }
      final p = sorted[i];
      final tried = <int>{};
      for (final b in [...bins]) {
        final l = length(b);
        if (l + kerf + p.length > longest || !tried.add(l)) continue;
        b.add(p);
        place(i + 1);
        b.removeLast();
      }
      bins.add([p]);
      place(i + 1);
      bins.removeLast();
    }

    place(0);
    proven = !stopped;
  }

  final bars = <CutBar>[];
  for (final bin in best) {
    final stock = shortestFor(bin);
    final cuts = <Cut>[];
    var at = 0;
    for (final (i, p) in bin.indexed) {
      if (i > 0) at += kerf;
      cuts.add((id: p.id, at: at, length: p.length, from: p.from));
      at += p.length;
    }
    final after = stock - at;
    // The last cut frees the leftover, if there is one to free.
    final last = math.min(after, kerf);
    final left = after - last;
    bars.add(CutBar(
        number: bars.length + 1,
        stock: stock,
        cuts: List.unmodifiable(cuts),
        kerf: kerf * (bin.length - 1) + last,
        offcut: left >= keep ? left : 0,
        scrap: left >= keep ? 0 : left));
  }
  return CutPlan(
      bars: List.unmodifiable(bars),
      impossible: List.unmodifiable(impossible),
      proven: proven);
}
