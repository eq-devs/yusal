import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';

void main() {
  var n = 0;
  String next() => 'cc${n++}';
  const stamp = '2026-12-03T00:00:00Z';
  HouseDocument kz() => createKazakhTemplate(stamp, next);
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand(kind, args),
        CommandContext(newId: next, now: () => stamp));
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  test('each choice says what the house would cost, and applying it does',
      () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final now = estimateCost(doc, derived, currency: Currency.kzt).total;
    final choices = costChoices(doc, derived);
    expect({for (final c in choices) c.group},
        containsAll(['outerUnit', 'facade']));
    for (final g in {for (final c in choices) c.group}) {
      final current = choices.where((c) => c.group == g && c.current);
      expect(current.length, 1);
      expect(current.single.delta, 0);
      expect(current.single.houseTotal, closeTo(now, 1e-6));
    }
    for (final c in choices.where((c) => !c.current)) {
      final (kind, args) = c.command;
      final changed = run(doc, kind, args);
      expect(
          estimateCost(changed, deriveHouse(changed), currency: Currency.kzt)
              .total,
          closeTo(c.houseTotal, 1),
          reason: '${c.group} ${c.value.name}');
      expect(c.houseTotal - now, closeTo(c.delta, 1e-6));
    }
  });

  test('saving ideas: the cheapest of each group, the biggest first', () {
    final doc = run(kz(), 'SetExterior', {'facade': FacadeFinish.stone});
    final derived = deriveHouse(doc);
    final ideas = savingIdeas(costChoices(doc, derived));
    expect(ideas, isNotEmpty);
    expect(ideas.map((c) => c.group).toSet().length, ideas.length);
    expect(ideas.every((c) => c.delta < 0), true);
    for (var i = 1; i < ideas.length; i++) {
      expect(ideas[i - 1].delta, lessThanOrEqualTo(ideas[i].delta));
    }
    expect(ideas.any((c) => c.group == 'facade'), true);
  });

  test('a budget target is kept, saved and taken away', () {
    final doc = run(kz(), 'SetCost', {'target': 20000000});
    expect(doc.extras.cost.target, 20000000);
    expect(doc.extras.cost.toJson()['target'], 20000000);
    final again = CostSpec.fromJson(
        jsonDecode(jsonEncode(doc.extras.cost.toJson())), 'cost',
        JsonReader((c, p, m) => fail('$c $p $m')));
    expect(again.target, 20000000);
    expect(run(doc, 'SetCost', {'target': null}).extras.cost.target, null);
    // Another setting leaves it alone.
    expect(run(doc, 'SetCost', {'labourPct': 30}).extras.cost.target,
        20000000);
  });

  test('having part of a material lowers the spend by that part', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final before = costBreakdown(doc, derived);
    final row = before.of('outerWalls')!.rows.first;
    final need = before.parts
        .expand((p) => p.rows)
        .where((r) => r.key == row.key)
        .fold(0.0, (s, r) => s + r.quantity);
    final half = run(doc, 'SetCost',
        {'ownedKey': row.key, 'ownedQty': (need * 50).round()});
    expect(half.extras.cost.owned, isEmpty);
    final b = costBreakdown(half, derived);
    expect(b.ownedShare[row.key], closeTo(0.5, 0.01));
    expect(b.owned, isEmpty);
    expect(b.estimate.total, before.estimate.total);
    expect(b.purchase + b.ownedAmount, closeTo(before.purchase, 1e-6));
    expect(b.ownedAmount, greaterThan(0));
    // More than the house needs is all of it.
    final much = run(doc, 'SetCost',
        {'ownedKey': row.key, 'ownedQty': (need * 500).round()});
    expect(costBreakdown(much, derived).owned, {row.key});
    // All of it, then none.
    final all = run(half, 'SetCost', {'ownedKey': row.key});
    expect(all.extras.cost.owned, [row.key]);
    expect(all.extras.cost.ownedQty, isEmpty);
    final none = run(half, 'SetCost', {'ownedKey': row.key, 'owned': false});
    expect(none.extras.cost.ownedQty, isEmpty);
    expect(costBreakdown(none, derived).ownedAmount, 0);
  });

  test('the building steps end at the total and only add parts', () {
    final doc = run(kz(), 'AddCostItem', {'name': 'Well', 'price': 500000});
    final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
    final steps = buildSteps(e);
    expect(steps.last.due, closeTo(e.total, 1e-3));
    expect(steps.first.parts, isEmpty);
    for (var i = 1; i < steps.length; i++) {
      expect(steps[i].due, greaterThanOrEqualTo(steps[i - 1].due));
      expect(steps[i].parts.containsAll(steps[i - 1].parts), true);
    }
    expect(steps.firstWhere((s) => s.stage == 'found').parts, {'foundation'});
    expect(steps.last.parts, containsAll(['roof', 'openings', 'outerWalls']));
  });

  test('a saved plan remembers the choices and leads back to them', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final plan = SavedPlan.of('A', doc, costBreakdown(doc, derived));
    final read = SavedPlan.fromJson(jsonDecode(jsonEncode(plan.toJson())))!;
    expect(read.total, plan.total);
    expect(read.choices, plan.choices);
    expect(read.parts.keys, plan.parts.keys);
    expect(read.commandsFor(doc), isEmpty);
    var changed = run(doc, 'SetCost', {'outerUnit': MasonryUnit.brick});
    changed = run(changed, 'SetExterior', {'roof': RoofCovering.clayTile});
    final back = read.commandsFor(changed);
    expect(back.length, 2);
    for (final (kind, args) in back) {
      changed = run(changed, kind, args);
    }
    expect(changed.extras.cost.outerUnit, doc.extras.cost.outerUnit);
    expect(changed.extras.exterior.roof, doc.extras.exterior.roof);
    expect(SavedPlan.fromJson('nonsense'), null);
  });

  test('a plan says what its figures were of: the money and the size', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final b = costBreakdown(doc, derived);
    final e = b.estimate;
    final plan = SavedPlan.fromJson(
        jsonDecode(jsonEncode(SavedPlan.of('A', doc, b).toJson())))!;
    expect(plan.currency, e.currency);
    expect(plan.area, closeTo(e.buildingArea, 1e-9));
    expect(plan.comparable(e), true);
    expect(plan.resized(e), false);
    // In other money its total is not set against the house's.
    final other = Currency.values.firstWhere((c) => c != e.currency);
    final moved = run(doc, 'SetCost', {'currency': other});
    expect(plan.comparable(costBreakdown(moved, derived).estimate), false);
    // A house that has changed size is told from the one the plan was of.
    final bigger = SavedPlan(
        name: 'B',
        total: plan.total,
        parts: plan.parts,
        choices: plan.choices,
        currency: plan.currency,
        area: e.buildingArea + 12);
    expect(bigger.resized(e), true);
    // A plan kept before these were recorded still reads and compares.
    final old = SavedPlan.fromJson(
        {'name': 'old', 'total': 1.0, 'parts': {}, 'choices': {}})!;
    expect(old.currency, null);
    expect(old.comparable(e), true);
    expect(old.resized(e), false);
  });

  test("going back to a plan brings the whole house back, keeping today's prices",
      () {
    final doc = run(kz(), 'SetCost', {'currency': Currency.kzt});
    final b = costBreakdown(doc, deriveHouse(doc));
    final plan = SavedPlan.fromJson(jsonDecode(jsonEncode(
        SavedPlan.of('A', doc, b, design: encodeHouse(doc)).toJson())))!;
    // Since then: another roof, another wall material, a price typed in
    // and a target set.
    var now = HouseDocument(
        meta: doc.meta,
        mainEntranceOpeningId: doc.mainEntranceOpeningId,
        defaults: doc.defaults,
        footprint: doc.footprint,
        axes: doc.axes,
        floors: doc.floors,
        roof: const Roof.flat(400),
        extras: doc.extras);
    now = run(now, 'SetCost', {'outerUnit': MasonryUnit.brick});
    now = run(now, 'SetCost', {'target': 20000000});
    final was = loadHouse(utf8.encode(plan.design!)).document!;
    final back = SavedPlan.restored(was, now);
    expect(back.roof.type, doc.roof.type);
    expect(back.extras.cost.outerUnit, doc.extras.cost.outerUnit);
    expect(back.extras.cost.target, 20000000);
    expect(back.extras.cost.currency, Currency.kzt);
    // With the same prices the house costs what the plan said.
    final again = SavedPlan.restored(was, doc);
    expect(costBreakdown(again, deriveHouse(again)).estimate.total,
        closeTo(plan.total, 0.5));
    // An older plan has no house in it.
    expect(SavedPlan.fromJson(jsonDecode(jsonEncode(
            SavedPlan.of('B', doc, b).toJson())))!
        .design, null);
  });

  test('a cheaper material that is colder or weaker says so', () {
    final doc = kz();
    // What the house is built from now has nothing against it.
    expect(choiceCautions(doc, 'outerUnit', doc.extras.cost.outerUnit), isEmpty);
    // Cinder block for aerated: colder, with the insulation to make up.
    final cinder = choiceCautions(doc, 'outerUnit', MasonryUnit.cinder);
    final cold = cinder.firstWhere((c) => c.risk == ChoiceRisk.colder);
    expect(cold.to, greaterThan(cold.from));
    expect(cold.extra, greaterThan(0));
    expect(cold.extra % 10, 0);
    // That much insulation does bring the wall back.
    final thicker = [
      for (final l in doc.extras.wallLayers)
        l.material == LayerMaterial.ins
            ? Layer(l.name, l.nameKk, l.thickness + cold.extra, l.material)
            : l.material == LayerMaterial.block
                ? Layer(l.name, l.nameKk, l.thickness, l.material,
                    lambda: unitLambda[MasonryUnit.cinder])
                : l
    ];
    expect(wallU(thicker), lessThanOrEqualTo(cold.from + 1e-9));
    // Inside walls lose no heat to the street.
    expect(
        choiceCautions(doc, 'innerUnit', MasonryUnit.brick)
            .any((c) => c.risk == ChoiceRisk.colder),
        false);
    // Clay tiles are heavy, and every covering has a least pitch.
    if (doc.roof.pitched) {
      final clay = choiceCautions(doc, 'roof', RoofCovering.clayTile);
      expect(clay.any((c) => c.risk == ChoiceRisk.roofWeight), true);
      expect(clay.any((c) => c.risk == ChoiceRisk.roofPitch),
          doc.roof.pitchDeg! < coveringMinPitch[RoofCovering.clayTile]!);
    }
    // Of two savings in a group, the one with nothing against it leads.
    CostChoice c(Enum v, double d) => CostChoice(
        group: 'outerUnit', value: v, current: false, houseTotal: 0, delta: d);
    final from = run(doc, 'SetCost', {'outerUnit': MasonryUnit.aerated});
    final list = [c(MasonryUnit.cinder, -900), c(MasonryUnit.brick, -100)];
    expect(savingIdeas(list).single.value, MasonryUnit.cinder);
    final safe = choiceCautions(from, 'outerUnit', MasonryUnit.brick).isEmpty;
    if (!safe) return;
    expect(savingIdeas(list, doc: from).single.value, MasonryUnit.brick);
  });

  test('the heat the walls lose follows what they are laid from', () {
    final doc = kz();
    final aerated = run(doc, 'SetCost', {'outerUnit': MasonryUnit.aerated});
    final brick = run(doc, 'SetCost', {'outerUnit': MasonryUnit.brick});
    // Aerated block is the build-up's own figure: nothing changes.
    expect(outerWallU(aerated), wallU(aerated.extras.wallLayers));
    expect(heatLoss(aerated, deriveHouse(aerated)).wallU,
        wallU(aerated.extras.wallLayers));
    // Brick lets more heat through, and the heat page says so too.
    final a = heatLoss(aerated, deriveHouse(aerated));
    final b = heatLoss(brick, deriveHouse(brick));
    expect(b.wallU, greaterThan(a.wallU));
    expect(b.wallU, outerWallU(aerated, MasonryUnit.brick));
    expect(b.walls, greaterThan(a.walls));
    // A conductivity typed in for the block layer is kept.
    final typed = withExtras(
        brick,
        brick.extras.copyWith(wallLayers: [
          for (final l in brick.extras.wallLayers)
            l.material == LayerMaterial.block
                ? Layer(l.name, l.nameKk, l.thickness, l.material, lambda: 180)
                : l
        ]));
    expect(outerWallU(typed), wallU(typed.extras.wallLayers));
  });

  test('several savings together: what they say they save is what is saved',
      () {
    // Brick walls, clinker facade and clay tiles: something to save in
    // every group.
    var doc = run(kz(), 'SetCost', {'currency': Currency.kzt});
    doc = run(doc, 'SetCost', {'outerUnit': MasonryUnit.brick});
    doc = run(doc, 'SetCost', {'innerUnit': MasonryUnit.brick});
    doc = run(doc, 'SetExterior', {'facade': FacadeFinish.brickTile});
    final derived = deriveHouse(doc);
    final now = estimateCost(doc, derived).total;
    final choices = costChoices(doc, derived);
    // Everything that can be saved, taken together.
    double together(List<CostChoice> set) {
      var next = doc;
      for (final c in set) {
        next = withChoice(next, c.group, c.value);
      }
      return estimateCost(next, derived).total - now;
    }

    final all = bestCombination(choices, 1e12, together: together)!;
    expect(all.reaches, false);
    expect(all.changes.length, greaterThan(1));
    var next = doc;
    for (final c in all.changes) {
      next = run(next, c.command.$1, c.command.$2);
    }
    expect(estimateCost(next, deriveHouse(next)).total,
        closeTo(now + all.delta, 1));
    // A small overrun takes one change, not all of them.
    final one = bestCombination(choices, 1000)!;
    expect(one.reaches, true);
    expect(one.changes.length, 1);
    // With the house known, a set with nothing against it is chosen over
    // a cheaper one that has.
    final safe = bestCombination(choices, 1000, doc: doc)!;
    expect(safe.reaches, true);
    expect(safe.cautioned, false);
    // Nothing to save: nothing to offer.
    expect(bestCombination(const [], 1000), null);
  });

  test('the money in hand: how far it builds, and what the next stage wants',
      () {
    final doc = run(kz(), 'SetCost', {'currency': Currency.kzt});
    final e = estimateCost(doc, deriveHouse(doc));
    final steps = buildSteps(e);
    expect(fundedStep(steps, 0).$1, lessThan(1));
    expect(fundedStep(steps, e.total + 1), (steps.length - 1, 0.0));
    final k = steps.indexWhere((s) => s.amount > 0 && s != steps.last);
    final (last, short) = fundedStep(steps, steps[k].due + 1);
    expect(last, greaterThanOrEqualTo(k));
    expect(short, closeTo(steps[last + 1].due - steps[k].due - 1, 1e-6));
    // Kept with the design, and not carried into other money.
    final kept = run(doc, 'SetCost', {'funds': 5000000});
    expect(kept.extras.cost.funds, 5000000);
    expect(loadHouse(utf8.encode(encodeHouse(kept))).document!.extras.cost.funds,
        5000000);
    expect(run(kept, 'SetCost', {'funds': null}).extras.cost.funds, null);
    final other = Currency.values.firstWhere((c) => c != Currency.kzt);
    expect(run(kept, 'SetCost', {'currency': other}).extras.cost.funds, null);
  });

  test('what was paid: kept by stage, set against the estimate and the money',
      () {
    final doc = run(kz(), 'SetCost', {'currency': Currency.kzt});
    final e = estimateCost(doc, deriveHouse(doc));
    final steps = buildSteps(e);
    // Nothing written down: all of it is still to pay.
    final none = spentSoFar(steps, const {});
    expect(none.paid, 0);
    expect(none.left, closeTo(e.total, 1));
    expect(identical(stepsLeft(steps, const {}), steps), isTrue);
    final a = steps.firstWhere((s) => s.amount > 1000);
    final b = steps.lastWhere((s) => s.amount > 1000);
    // One stage paid in part, another over its estimate.
    var kept = run(doc, 'SetCost',
        {'paidStage': a.stage, 'paid': (a.amount / 2).round()});
    kept = run(kept, 'SetCost',
        {'paidStage': b.stage, 'paid': b.amount.round() + 700});
    final paid = kept.extras.cost.paid;
    expect(paid, hasLength(2));
    // Writing it down changes no estimate.
    expect(estimateCost(kept, deriveHouse(kept)).total, closeTo(e.total, 1e-6));
    final spent = spentSoFar(steps, paid);
    expect(spent.paid, closeTo(a.amount / 2 + b.amount + 700, 2));
    expect(spent.over, closeTo(700, 1));
    expect(spent.left, closeTo(e.total - a.amount / 2 - b.amount, 2));
    // The money in hand is set against what is left: with exactly that
    // much the whole house is paid for.
    final left = stepsLeft(steps, paid);
    expect(left.last.due, closeTo(spent.left, 1e-6));
    expect(fundedStep(left, spent.left + 1).$1, steps.length - 1);
    expect(fundedStep(steps, spent.left + 1).$1, lessThan(steps.length - 1));
    // Kept with the design; taken away again; not carried into other
    // money.
    expect(loadHouse(utf8.encode(encodeHouse(kept))).document!.extras.cost.paid,
        paid);
    expect(
        run(kept, 'SetCost', {'paidStage': a.stage, 'paid': null})
            .extras
            .cost
            .paid
            .keys,
        [b.stage]);
    // Payments are in the old money: the switch waits until they are dealt
    // with.
    final other = Currency.values.firstWhere((c) => c != Currency.kzt);
    expect(
        executeCommand(
            extractDesignState(kept),
            DesignCommand('SetCost', {'currency': other}),
            CommandContext(newId: next, now: () => stamp)),
        isA<Rejected>());
  });

  test('what to buy for each stage adds up to the shopping list', () {
    final doc = kz();
    final b = costBreakdown(doc, deriveHouse(doc));
    expect(b.stages, isNotEmpty);
    final byStage = b.stages.values
        .expand((l) => l)
        .fold(0.0, (s, m) => s + m.amount * b.buyShare(m.key));
    expect(byStage, closeTo(b.purchase, 1));
    // Every stage's products are bought in a stage the house is built in.
    final known = {for (final l in stageCosts.values) ...l};
    expect(b.stages.keys.every(known.contains), true,
        reason: '${b.stages.keys}');
  });

  test('a target does not outlive the money it was set in', () {
    const cur = Currency.kzt;
    final doc = run(
        run(kz(), 'SetCost', {'currency': cur}), 'SetCost', {'target': 20000000});
    final other = Currency.values.firstWhere((c) => c != cur);
    expect(run(doc, 'SetCost', {'currency': other}).extras.cost.target, null);
    expect(run(doc, 'SetCost', {'currency': cur}).extras.cost.target,
        20000000);
  });

  test('the parts and the contingency are the total; nothing is negative', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final b = costBreakdown(doc, derived);
    final e = b.estimate;
    expect(b.parts.fold(0.0, (s, p) => s + p.budget) + e.contingency,
        closeTo(e.total, 1e-3));
    expect(e.low, lessThanOrEqualTo(e.total));
    expect(e.high, greaterThanOrEqualTo(e.total));
    // Far more of every material than the house needs.
    var all = doc;
    for (final key in {for (final p in b.parts) for (final r in p.rows) r.key}) {
      all = run(all, 'SetCost', {'ownedKey': key, 'ownedQty': 1 << 30});
    }
    final owned = costBreakdown(all, derived);
    expect(owned.estimate.total, closeTo(e.total, 1e-6));
    expect(owned.purchase, greaterThanOrEqualTo(0));
    for (final p in owned.parts) {
      expect(owned.toBuy(p), greaterThanOrEqualTo(0));
    }
    expect(owned.ownedAmount, lessThanOrEqualTo(b.purchase + 1e-6));
    for (final share in owned.ownedShare.values) {
      expect(share, inInclusiveRange(0, 1));
    }
  });

  test('the cost scene lifts by degrees, greys what is not looked at', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final model = buildScene(doc, derived,
        const SceneOptions(foundation: true), (r) => r.name);
    double top(CostLook look) => costScene(model, doc, derived, look)
        .faces
        .expand((f) => f.points)
        .fold(-1e9, (m, p) => p.y > m ? p.y : m);
    final whole = top(const CostLook());
    final half = top(const CostLook(lift: 0.5));
    final full = top(const CostLook(lift: 1));
    expect(half, greaterThan(whole));
    expect(full, greaterThan(half));
    expect(full - whole, closeTo(2 * (half - whole), 1e-6));
    final focused =
        costScene(model, doc, derived, const CostLook(focus: 'roof'));
    final colours = {for (final f in focused.faces) f.color};
    expect(colours, {costShell, costPartColors['roof']});
    // A stage of the building: what is not built yet is a shell.
    final early = costScene(
        model, doc, derived, const CostLook(built: {'foundation'}));
    expect({for (final f in early.faces) f.color},
        {costShell, costPartColors['foundation']});
    expect(const CostLook(built: {'a', 'b'}),
        const CostLook(built: {'b', 'a'}));
    // A plan compared: the parts it differs in keep their colour, and a
    // part looked at still comes first.
    final compared = costScene(model, doc, derived,
        const CostLook(marked: {'roof', 'outerWalls'}));
    expect({for (final f in compared.faces) f.color},
        {costShell, costPartColors['roof'], costPartColors['outerWalls']});
    final looked = costScene(model, doc, derived,
        const CostLook(focus: 'foundation', marked: {'roof'}));
    expect({for (final f in looked.faces) f.color},
        {costShell, costPartColors['foundation']});
    expect(const CostLook(marked: {'a'}) == const CostLook(), isFalse);
    // Coloured by money: the parts take the colours given, the dearest
    // the deepest.
    final hot = costScene(model, doc, derived,
        CostLook(focus: 'roof', colors: {'roof': costHeat(1)}));
    expect({for (final f in hot.faces) f.color}, {costShell, costHeat(1)});
    expect(costHeat(1).computeLuminance(),
        lessThan(costHeat(0.5).computeLuminance()));
    expect(costHeat(0.5).computeLuminance(),
        lessThan(costHeat(0).computeLuminance()));
    expect(CostLook(colors: {'roof': costHeat(1)}),
        CostLook(colors: {'roof': costHeat(1)}));
    expect(CostLook(colors: {'roof': costHeat(1)}) == const CostLook(),
        isFalse);
    // Which part a face is of is worked out once for a model and a
    // design, and again when the design changes.
    final again = costScene(model, doc, derived, const CostLook(focus: 'roof'));
    expect([for (final f in again.faces) f.color],
        [for (final f in focused.faces) f.color]);
    final brick = run(doc, 'SetCost', {'outerUnit': MasonryUnit.brick});
    expect(
        costScene(model, brick, deriveHouse(brick), const CostLook())
            .faces
            .length,
        costScene(model, doc, derived, const CostLook()).faces.length);
    final box = partBounds(model, doc, derived, 'roof')!;
    final (lo, hi) = model.bounds;
    expect(box.$1.y, greaterThan(lo.y));
    expect(box.$2.y, lessThanOrEqualTo(hi.y + 1e-9));
    expect(partBounds(model, doc, derived, 'balcony'), null);
  });

  test('what is not built yet is a hologram; what is keeps its colours', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final model = buildScene(
        doc, derived, const SceneOptions(foundation: true), (r) => r.name);
    CostLook at(Set<String>? built, {Set<String> lit = const {}}) =>
        CostLook(natural: true, ghosts: true, built: built, lit: lit);
    final early =
        costScene(model, doc, derived, at({'foundation', 'outerWalls'}));
    expect(early.hasGhosts, isTrue);
    final ghosts = early.faces.where((f) => f.ghost);
    // It throws no shadow, is seen through and is the outer form alone.
    for (final f in ghosts) {
      expect(f.color, costGhost);
      expect(f.alpha, lessThan(0.3));
      expect(f.castsShadow, isFalse);
      expect(f.interior, isFalse);
    }
    // The walls that stand are the very walls of the 3D view.
    final walls = {
      for (final f in model.faces)
        if (f.source is WallSource && !f.interior && !f.enclosed) f.color
    };
    expect({for (final f in early.faces) if (!f.ghost) f.color},
        containsAll(walls));
    // Nothing built is all hologram; the house done is none.
    final none = costScene(model, doc, derived, at(const {}));
    expect(none.hasGhosts, isTrue);
    final own = model.faces.toSet();
    // The rest is the ground and what stands on it, no part of the cost.
    for (final f in none.faces) {
      expect(f.ghost || own.contains(f), isTrue);
      expect(f.source is WallSource && !f.ghost, isFalse);
    }
    expect(costScene(model, doc, derived, at(null)).hasGhosts, isFalse);
    // Without the look asked for, the old shell stays.
    expect(
        costScene(model, doc, derived, const CostLook(built: {'foundation'}))
            .hasGhosts,
        isFalse);
    // A part pointed out is warmer and the rest as it was.
    Set<Object?> colours(SceneModel m) =>
        {for (final f in m.faces) if (!f.ghost) f.color};
    final all = costPartColors.keys.toSet();
    final plain = costScene(model, doc, derived, at(all));
    final lit = costScene(model, doc, derived, at(all, lit: {'roof'}));
    expect(lit.faces.length, plain.faces.length);
    expect(colours(lit).difference(colours(plain)), isNotEmpty);
    expect(at(all, lit: {'roof'}) == at(all), isFalse);
    expect(at(all, lit: {'roof'}), at({...all}, lit: {'roof'}));
  });

  test('X-Ray exposes interiors and focus distinguishes individual openings',
      () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final model = buildScene(doc, derived, const SceneOptions(), (r) => r.name);
    final look =
        costScene(model, doc, derived, const CostLook(render: CostRender.xray));
    final roof =
        look.faces.where((face) => face.color == costPartColors['roof']);
    expect(roof, isNotEmpty);
    expect(
        roof.every((face) => face.alpha < 0.2 && face.source == null), isTrue);
    final ids =
        model.faces.map((f) => f.source).whereType<OpeningSource>().toSet();
    expect(ids.length, greaterThan(1));
    final source = ids.first;
    final focused = costScene(
        model, doc, derived, CostLook(focus: 'openings', source: source));
    expect(
        focused.faces
            .where((f) => f.source == source)
            .every((f) => f.color == costPartColors['openings']),
        isTrue);
    expect(
        focused.faces
            .where((f) => f.source != source)
            .every((f) => f.color == costShell),
        isTrue);
    final single = partBounds(model, doc, derived, 'openings', source: source)!;
    final group = partBounds(model, doc, derived, 'openings')!;
    expect(
        (single.$2 - single.$1).length, lessThan((group.$2 - group.$1).length));
  });

  test('a change is told part by part, and the parts add up to it', () {
    final doc = run(kz(), 'SetCost', {'currency': Currency.kzt});
    final derived = deriveHouse(doc);
    final before = costBreakdown(doc, derived);
    expect(costChanges(before, before), isEmpty);
    var told = 0;
    for (final c in costChoices(doc, derived).where((c) => !c.current)) {
      final (kind, args) = c.command;
      final changed = run(doc, kind, args);
      final after = costBreakdown(changed, deriveHouse(changed));
      final total = after.estimate.total - before.estimate.total;
      final changes = costChanges(before, after);
      expect(changes.fold(0.0, (s, x) => s + x.delta), closeTo(total, 1),
          reason: '${c.group} ${c.value.name}');
      if (total.abs() < 1) continue;
      told++;
      // The part the choice is about is where most of it comes from.
      expect(changes.first.part, c.part, reason: '${c.group} ${c.value.name}');
      for (var i = 1; i < changes.length; i++) {
        expect(changes[i - 1].delta.abs() >= changes[i].delta.abs(), isTrue);
      }
    }
    expect(told, greaterThan(3));
  });

  test('a change in another money is not told as a change', () {
    final doc = run(kz(), 'SetCost', {'currency': Currency.kzt});
    final derived = deriveHouse(doc);
    final a = costBreakdown(doc, derived);
    final b = costBreakdown(doc, derived, currency: Currency.cny);
    expect(costChanges(a, b), isEmpty);
  });

  test("a kept plan is set against the house at today's prices", () {
    final doc = run(kz(), 'SetCost', {'currency': Currency.kzt});
    final b = costBreakdown(doc, deriveHouse(doc));
    final plan = SavedPlan.of('A', doc, b, design: encodeHouse(doc));
    final was = loadHouse(utf8.encode(plan.design!)).document!;
    // Nothing moved: the plan comes to what it was kept at.
    expect(plan.repriced(was, doc).total, closeTo(plan.total, 0.5));
    // Labour got dearer and the walls changed: the plan's house at the
    // new rate differs from the house now by the walls alone.
    var now = run(
        doc, 'SetCost', {'labourKey': 'finishArea', 'labourPrice': 30000});
    final dearer = costBreakdown(now, deriveHouse(now));
    final same = plan.repriced(was, now);
    expect(same.total, closeTo(dearer.estimate.total, 0.5));
    expect(same.total, greaterThan(plan.total));
    now = run(now, 'SetCost', {'outerUnit': MasonryUnit.brick});
    final walls = costBreakdown(now, deriveHouse(now));
    final then = plan.repriced(was, now);
    final off = {
      for (final p in walls.parts)
        if (((then.parts[p.part] ?? 0) - p.budget).abs() >= 0.5) p.part
    };
    // Bags shared with the inner walls and the lorries move with them.
    expect(off, contains('outerWalls'));
    expect(off.difference({'outerWalls', 'innerWalls', 'general'}), isEmpty);
    expect(then.choices['outerUnit'], plan.choices['outerUnit']);
  });
}
