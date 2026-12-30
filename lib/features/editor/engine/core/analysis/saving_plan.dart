import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// Building out of what a family puts aside each month: a stage starts when
/// the money for it is there, over as many years as it takes. Work outdoors
/// waits for the warm months, and the walls are not begun unless the roof
/// can be on before the winter. At today's prices. Pure Dart.

/// Months laying, pouring and roofing are done in, the last one included.
const buildingSeason = (from: 4, to: 10);

/// Stages worked outdoors.
const _outdoors = {'found', 'walls', 'roof', 'site'};

/// Past this many years a plan says nothing.
const _tooManyYears = 60;

class SavingStep {
  const SavingStep(
      {required this.stage,
      required this.amount,
      required this.start,
      required this.end});
  final String stage;

  /// What is still to pay for it.
  final double amount;
  final DateTime start;

  /// The day it is finished by.
  final DateTime end;
}

class SavingPlan {
  const SavingPlan(
      {required this.steps, required this.complete, this.openWinter = false});
  final List<SavingStep> steps;

  /// Whether the money ever reaches the end of the house. When not, [steps]
  /// are those it does reach.
  final bool complete;

  /// The walls and the roof take longer than one season, so the walls stand
  /// a winter without a roof.
  final bool openWinter;

  DateTime? _endOf(String stage) =>
      steps.where((s) => s.stage == stage).firstOrNull?.end;

  /// The day the roof is on; null when it is on already or never will be.
  DateTime? get roofed => _endOf('roof');
  DateTime? get done => complete ? steps.lastOrNull?.end : null;

  /// The foundation waits at least one winter for its walls.
  bool get foundationWinters {
    final found = _endOf('found');
    final walls = steps.where((s) => s.stage == 'walls').firstOrNull?.start;
    return found != null && walls != null && walls.year > found.year;
  }

  /// The steps by the year they start in.
  Map<int, List<SavingStep>> get years {
    final out = <int, List<SavingStep>>{};
    for (final s in steps) {
      (out[s.start.year] ??= []).add(s);
    }
    return out;
  }
}

/// [stops] built from [today] on, with [funds] put aside already and
/// [monthly] more each month. [schedule] says how long each stage takes and
/// which are finished: those are neither built nor paid for again.
SavingPlan savingPlan(List<JourneyStop> stops,
    {required int monthly,
    required DateTime today,
    int funds = 0,
    List<BuildStage> schedule = const []}) {
  final stages = {for (final s in schedule) s.key: s};
  int days(String stage) => stages[stage]?.days ?? stageDays[stage] ?? 14;
  final todo = [
    for (final s in stops)
      if (stages[s.stage]?.status != StageStatus.done) s
  ];

  /// The first day [sum] has been put aside.
  DateTime? saved(double sum) {
    final short = sum - funds;
    if (short <= 0.5) return today;
    if (monthly <= 0) return null;
    final months = (short / monthly).ceil();
    if (months > _tooManyYears * 12) return null;
    return DateTime.utc(
        today.year, today.month + months, today.day > 28 ? 28 : today.day);
  }

  DateTime later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
  DateTime opens(int year) => DateTime.utc(year, buildingSeason.from);
  DateTime closes(int year) => DateTime.utc(year, buildingSeason.to + 1);

  /// The first day from [at] on that [length] days of work outdoors fit
  /// before the winter; work longer than a season starts with one.
  DateTime outdoors(DateTime at, int length) {
    final start = later(at, opens(at.year));
    return start.add(Duration(days: length)).isAfter(closes(at.year)) &&
            start != opens(at.year)
        ? opens(at.year + 1)
        : start;
  }

  final steps = <SavingStep>[];
  var due = 0.0;
  var free = today;
  var openWinter = false;
  SavingPlan plan(bool complete) => SavingPlan(
      steps: List.unmodifiable(steps),
      complete: complete,
      openWinter: openWinter);
  for (final (i, stop) in todo.indexed) {
    due += stop.left;
    final paid = saved(due);
    if (paid == null) return plan(false);
    final length = days(stop.stage);
    var start = later(free, paid);
    if (_outdoors.contains(stop.stage)) start = outdoors(start, length);
    final roof =
        i + 1 < todo.length && todo[i + 1].stage == 'roof' ? todo[i + 1] : null;
    if (stop.stage == 'walls' && roof != null) {
      final covering = days('roof');
      final money = saved(due + roof.left);
      // Walls nobody can put a roof on are not begun.
      if (money == null) return plan(false);
      bool covered(DateTime at) => !later(at.add(Duration(days: length)), money)
          .add(Duration(days: covering))
          .isAfter(closes(at.year));
      openWinter = opens(start.year)
          .add(Duration(days: length + covering))
          .isAfter(closes(start.year));
      while (!openWinter && !covered(start)) {
        start = opens(start.year + 1);
      }
    }
    free = start.add(Duration(days: length));
    steps.add(SavingStep(
        stage: stop.stage, amount: stop.left, start: start, end: free));
  }
  return plan(true);
}

/// What the family said it puts aside, in the money it said it in.
class SavingPace {
  const SavingPace(
      {required this.monthly, this.funds = 0, required this.currency});
  final int monthly;
  final int funds;
  final Currency currency;

  Map<String, Object?> toJson() =>
      {'monthly': monthly, 'funds': funds, 'currency': currency.name};

  static SavingPace? fromJson(Object? v) {
    if (v is! Map || v['monthly'] is! int || v['funds'] is! int) return null;
    final c = Currency.values.where((c) => c.name == v['currency']).firstOrNull;
    return c == null
        ? null
        : SavingPace(
            monthly: v['monthly'] as int,
            funds: v['funds'] as int,
            currency: c);
  }
}
