import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/saving_plan.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// Building out of monthly savings, over the years, the roof on before the
/// winter.
void main() {
  // Usual lengths, days: prep 14, found 21, walls 30, roof 21, openings 7.
  List<JourneyStop> stops(Map<String, double> left) => [
        for (final e in left.entries)
          JourneyStop(
              step: BuildStep(
                  stage: e.key, parts: const {}, amount: e.value, due: 0),
              fresh: const {},
              left: e.value,
              paid: 0,
              funded: false,
              missing: const {})
      ];
  final house = stops({
    'prep': 100,
    'found': 1000,
    'walls': 2000,
    'roof': 1000,
    'openings': 500,
  });
  DateTime day(int y, int m, [int d = 1]) => DateTime.utc(y, m, d);
  SavingStep step(SavingPlan p, String s) =>
      p.steps.firstWhere((x) => x.stage == s);

  /// Holds for every plan: money first, outdoors in season, no walls left
  /// open for a winter.
  void sound(SavingPlan p, DateTime today, int monthly, int funds) {
    var due = 0.0;
    var free = today;
    for (final s in p.steps) {
      due += s.amount;
      final months =
          (s.start.year - today.year) * 12 + s.start.month - today.month;
      expect(funds + monthly * months, greaterThanOrEqualTo(due - 0.5),
          reason: '${s.stage} is not paid for on ${s.start}');
      expect(s.start.isBefore(free), isFalse, reason: s.stage);
      free = s.end;
      if (const {'found', 'walls', 'roof', 'site'}.contains(s.stage)) {
        expect(s.start.isBefore(day(s.start.year, 4)), isFalse,
            reason: '${s.stage} ${s.start}');
        expect(s.end.isAfter(day(s.start.year, 11)), isFalse,
            reason: '${s.stage} ${s.end}');
      }
    }
    if (p.roofed != null) {
      expect(p.roofed!.year, step(p, 'walls').start.year);
    }
  }

  test('all the money in hand in spring: built in one season', () {
    final p = savingPlan(house, monthly: 0, funds: 4600, today: day(2027, 4));
    expect(p.steps.map((s) => s.start.year).toSet(), {2027});
    expect(p.roofed, day(2027, 6, 26));
    expect(p.done, day(2027, 7, 3));
    expect(p.foundationWinters, isFalse);
    sound(p, day(2027, 4), 0, 4600);
  });

  test('built over the years as the money comes', () {
    // 100 a month: the foundation is paid for after 11 months, the walls
    // after 31, the roof after 41, the windows after 46.
    final today = day(2027, 1);
    final p = savingPlan(house, monthly: 100, today: today);
    sound(p, today, 100, 0);
    expect(step(p, 'found').start, day(2028, 4));
    // The walls are paid for in August 2029, the roof only in June 2030:
    // the walls wait for 2030 rather than stand a winter open.
    expect(step(p, 'walls').start, day(2030, 4));
    expect(step(p, 'roof').start, day(2030, 6));
    expect(p.roofed!.year, 2030);
    expect(p.foundationWinters, isTrue);
    expect(p.years.keys, [2027, 2028, 2030]);
    expect(p.complete, isTrue);
  });

  test('money for the roof too late in the autumn waits for the spring', () {
    final two = stops({'walls': 1000, 'roof': 1000});
    // The roof is paid for on 20 October: 21 days do not fit.
    final today = day(2027, 4, 20);
    final p =
        savingPlan(two, monthly: 1000 ~/ 6 + 1, funds: 1000, today: today);
    expect(step(p, 'walls').start, day(2028, 4));
    sound(p, today, 1000 ~/ 6 + 1, 1000);
  });

  test('begun in winter, only the papers are done before spring', () {
    final p =
        savingPlan(house, monthly: 0, funds: 9999, today: day(2026, 12, 30));
    expect(step(p, 'prep').start, day(2026, 12, 30));
    expect(step(p, 'found').start, day(2027, 4));
  });

  test('money that never comes: what it reaches, and no roof', () {
    final p = savingPlan(house, monthly: 0, funds: 1500, today: day(2027, 4));
    expect(p.steps.map((s) => s.stage), ['prep', 'found']);
    expect((p.complete, p.roofed, p.done), (false, null, null));
    // Enough for the walls and not for the roof: the walls are not begun.
    expect(
        savingPlan(house, monthly: 0, funds: 3500, today: day(2027, 4))
            .steps
            .last
            .stage,
        'found');
    expect(
        savingPlan(house, monthly: 1, today: day(2027, 4)).complete, isFalse);
  });

  test('stages finished are neither built nor paid for again', () {
    final p = savingPlan(house,
        monthly: 0,
        funds: 3500,
        today: day(2027, 5),
        schedule: [
          for (final s in defaultSchedule())
            s.key == 'prep' || s.key == 'found'
                ? s.copyWith(status: StageStatus.done)
                : s
        ]);
    expect(p.steps.map((s) => s.stage), ['walls', 'roof', 'openings']);
    expect(p.steps.first.start, day(2027, 5));
  });

  test('work longer than a season says the walls winter open', () {
    final p = savingPlan(house,
        monthly: 0,
        funds: 9999,
        today: day(2027, 4),
        schedule: [
          for (final s in defaultSchedule())
            s.key == 'walls' ? s.copyWith(days: 200) : s
        ]);
    expect(p.openWinter, isTrue);
    expect(p.complete, isTrue);
    expect(
        step(p, 'roof').start.year, greaterThan(step(p, 'walls').start.year));
  });

  test('every pace, start and sum in hand gives a sound plan; more is sooner',
      () {
    for (final month in [1, 3, 4, 7, 10, 12]) {
      for (final funds in [0, 900, 3000]) {
        DateTime? before;
        for (final monthly in [20, 50, 90, 130, 400, 2500]) {
          final today = day(2027, month, 15);
          final p =
              savingPlan(house, monthly: monthly, funds: funds, today: today);
          sound(p, today, monthly, funds);
          expect(p.complete, isTrue);
          if (before != null) expect(p.roofed!.isAfter(before), isFalse);
          before = p.roofed;
        }
      }
    }
  });

  test('the real house: its steps are what is left to pay', () {
    var n = 0;
    final doc = createKazakhTemplate('2026-12-30T00:00:00Z', () => 's${n++}');
    final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
    final today = day(2026, 12, 30);
    final road = costJourney(e, paid: const {'found': 500000});
    final p = savingPlan(road.stops, monthly: 500000, today: today);
    sound(p, today, 500000, 0);
    expect(p.steps.fold(0.0, (v, s) => v + s.amount), closeTo(road.toPay, 1));
    expect(p.years.length, greaterThan(1));
  });

  test('what was said is kept with its money', () {
    const p = SavingPace(monthly: 300000, funds: 5, currency: Currency.kzt);
    final back = SavingPace.fromJson(p.toJson())!;
    expect(
        (back.monthly, back.funds, back.currency), (300000, 5, Currency.kzt));
    expect(SavingPace.fromJson({'monthly': 'x'}), isNull);
    expect(SavingPace.fromJson(null), isNull);
  });
}
