import 'package:yusal/features/editor/engine/core/analysis/structure_gaps.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';

/// The money as a road: the stages of the building one after another, each
/// with what it costs, and how far along them the money in hand goes. The
/// sums are those of [buildSteps]; nothing is estimated here. Pure Dart.

/// One stop of the road.
class JourneyStop {
  const JourneyStop(
      {required this.step,
      required this.fresh,
      required this.left,
      required this.paid,
      required this.funded,
      required this.missing,
      this.gaps = const {}});

  /// The stage with its amount, what the house has cost by its end and
  /// what stands by then.
  final BuildStep step;

  /// The parts of the house this stage itself builds.
  final Set<String> fresh;

  /// What is still to pay for it, and what was paid already.
  final double left;
  final int paid;

  /// The money in hand finishes it.
  final bool funded;

  /// Products of this stage nobody has a price for: its amount is short
  /// of them.
  final Set<String> missing;

  /// What of it holds the house up and is not counted.
  final Map<String, StructureGap> gaps;

  bool get complete => missing.isEmpty && gaps.isEmpty;

  String get stage => step.stage;
}

/// The road, and where the money in hand stops on it.
class CostJourney {
  const CostJourney(
      {required this.stops,
      required this.last,
      required this.short,
      required this.over,
      required this.toPay});
  final List<JourneyStop> stops;

  /// The last stop the money finishes, -1 for none.
  final int last;

  /// What the next stop still wants, 0 when there is none.
  final double short;

  /// What is left over once the house is done, 0 before that.
  final double over;

  /// What the whole house still has to be paid.
  final double toPay;

  bool get done => stops.isNotEmpty && last == stops.length - 1;
  JourneyStop? get next => done || stops.isEmpty ? null : stops[last + 1];

  /// The parts standing where the money stops.
  Set<String> get standing => last < 0 ? const {} : stops[last].step.parts;

  JourneyStop? of(String stage) {
    for (final s in stops) {
      if (s.stage == stage) return s;
    }
    return null;
  }
}

/// The road of [e] with [funds] in hand. What was [paid] for a stage is
/// not asked for again.
CostJourney costJourney(CostEstimate e,
    {num funds = 0, Map<String, int> paid = const {}}) {
  final all = buildSteps(e);
  final missing = {
    for (final s in all)
      s.stage: {
        for (final l in e.lines)
          if ((stageCosts[s.stage] ?? const []).contains(l.stage)) ...l.missing
      }
  };
  final gaps = {
    for (final s in all)
      s.stage: {
        for (final k in stageCosts[s.stage] ?? const <String>[]) ...e.gapsIn(k)
      }
  };
  // A stage nothing is spent on is no stop, unless its price is what is
  // not known.
  final steps = [
    for (final s in all)
      if (s.amount > 0 ||
          missing[s.stage]!.isNotEmpty ||
          gaps[s.stage]!.isNotEmpty)
        s
  ];
  final left = stepsLeft(steps, paid);
  final (last, short) = fundedStep(left, funds);
  final toPay = left.isEmpty ? 0.0 : left.last.due;
  final done = steps.isNotEmpty && last == steps.length - 1;
  var before = const <String>{};
  final stops = <JourneyStop>[];
  for (final (i, s) in steps.indexed) {
    stops.add(JourneyStop(
        step: s,
        fresh: s.parts.difference(before),
        left: left[i].amount,
        paid: paid[s.stage] ?? 0,
        funded: i <= last,
        missing: missing[s.stage]!,
        gaps: gaps[s.stage]!));
    before = s.parts;
  }
  return CostJourney(
      stops: stops,
      last: last,
      short: short,
      over: done && funds > toPay ? funds - toPay : 0,
      toPay: toPay);
}
