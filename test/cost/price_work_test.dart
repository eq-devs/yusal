import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../ui_shots/editor_shots_test.dart' show loadFont, shotKey;
import 'dart:ui' as ui;

/// The price as one page: the house above, the whole or a stage under it,
/// and what is tried in sight on every page until it is taken. With
/// SHOTS_OUT set the pages are also drawn to files.
void main() {
  final out = Platform.environment['SHOTS_OUT'];
  final lang =
      AppLang.values.byName(Platform.environment['SHOTS_LANG'] ?? 'kk');
  final dark = Platform.environment['SHOTS_DARK'] != null;
  final width = double.parse(Platform.environment['SHOTS_WIDTH'] ?? '390');
  final height = double.parse(Platform.environment['SHOTS_HEIGHT'] ?? '844');

  if (out != null) {
    setUpAll(() async {
      await loadFont('Inter', [
        for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
      ]);
      await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
    });
  }

  late HouseEditorState e;
  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    t.view.physicalSize = Size(width, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createTemplate('two', '2026-12-31T00:00:00Z', () => 'w${n++}');
    await t.pumpWidget(ProviderScope(
        child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildTheme(dark ? Tokens.night : Tokens.light),
                home: HouseEditor(
                    entry: ProjectEntry('project', doc),
                    store: ProjectStore(fileSystem: MemoryFiles()),
                    initialTab: 'cost')))));
    await t.pumpAndSettle();
    e = t.state<HouseEditorState>(find.byType(HouseEditor));
  }

  Finder at(String k) => find.byKey(Key(k));

  Future<void> snap(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final wrong = t.takeException();
    if (wrong is FlutterError) debugPrint(wrong.toStringDeep());
    expect(wrong, isNull, reason: name);
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    final boundary =
        shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  testWidgets('the house stays above from the whole to a stage and back',
      (t) async {
    await open(t);
    expect(at('work-sheet'), findsOneWidget);
    expect(at('cost-model'), findsOneWidget);
    expect(at('cost-total'), findsOneWidget);
    // Nobody is asked for their money: the one slider takes the house apart.
    expect(t.widget<Slider>(find.byType(Slider)).key, const Key('work-lift'));
    for (final s in ['prep', 'found', 'walls', 'roof', 'openings', 'mep', 'finish']) {
      expect(at('work-tab-$s'), findsOneWidget, reason: s);
      expect(at('cost-stage-$s'), findsOneWidget, reason: s);
    }
    await snap(t, '01-whole');
    final house = t.getRect(at('cost-model'));
    final sheet = t.getRect(at('work-sheet'));
    // Two regions: neither is squeezed out by the other.
    expect(house.height, greaterThan(height * 0.3));
    expect(sheet.height, greaterThan(height * 0.4));

    await t.tap(at('work-tab-walls'));
    await t.pumpAndSettle();
    expect(e.quoteStage, 'walls');
    expect(at('cost-model'), findsOneWidget);
    expect(at('cost-inside-name'), findsOneWidget);
    await snap(t, '02-walls');

    await t.tap(at('work-tab-found'));
    await t.pumpAndSettle();
    expect(e.quoteStage, 'found');
    await snap(t, '03-found');

    await t.tap(at('work-tab-home'));
    await t.pumpAndSettle();
    expect(e.quoteStage, isNull);
    expect(at('cost-total'), findsOneWidget);
  });

  testWidgets('taken apart as far as the slider says, and looked through '
      'while the eye is held', (t) async {
    await open(t);
    expect(e.workLift.value, 1);
    await t.drag(at('work-lift'), const Offset(0, 200));
    await t.pumpAndSettle();
    expect(e.workLift.value, lessThan(0.2));
    await snap(t, '04-closed');
    final g = await t.startGesture(t.getCenter(at('work-glass')));
    await t.pump(const Duration(milliseconds: 50));
    expect(e.workGlass.value, isTrue);
    await g.up();
    await t.pumpAndSettle();
    expect(e.workGlass.value, isFalse);
  });

  testWidgets('what is tried is in sight on every page, read over, and '
      'taken in one step', (t) async {
    await open(t);
    final total = e.estimate.total;
    e.tryChange(DraftChange.choice('outerUnit', MasonryUnit.brick));
    await t.pumpAndSettle();
    expect(at('draft-bar'), findsOneWidget);
    await snap(t, '05-draft-whole');
    await t.tap(at('work-tab-found'));
    await t.pumpAndSettle();
    expect(at('draft-bar'), findsOneWidget);
    await t.tap(at('work-tab-walls'));
    await t.pumpAndSettle();
    await snap(t, '06-draft-walls');

    await t.tap(at('draft-bar'));
    await t.pumpAndSettle();
    expect(at('draft-alone-outerUnit'), findsOneWidget);
    expect(at('draft-stage-walls'), findsOneWidget);
    expect(at('draft-stage-prep'), findsOneWidget);
    expect(at('draft-warm'), findsOneWidget);
    // Every difference can be checked against the two sums beside it.
    final shown = e.draftSumNow!;
    expect(
        t.widget<Text>(at('draft-alone-outerUnit')).data,
        e.costSigned(
            (shown.after.total.round() - shown.before.total.round()) + 0.0,
            shown.after.currency));
    await snap(t, '07-review');

    await t.ensureVisible(at('draft-warm'));
    await t.pumpAndSettle();
    await t.tap(at('draft-warm'));
    await t.pumpAndSettle();
    expect([for (final c in e.priceDraft.changes) c.slot],
        ['outerUnit', DraftChange.insulationSlot]);
    expect(at('draft-together'), findsOneWidget);
    expect(at('draft-warm'), findsNothing);
    await snap(t, '08-review-warm');
    final sum = e.draftSumNow!;

    await t.ensureVisible(at('draft-take'));
    await t.pumpAndSettle();
    await t.tap(at('draft-take'));
    await t.pumpAndSettle();
    expect(e.priceDraft.isEmpty, isTrue);
    expect(e.estimate.total, closeTo(total + sum.together, 0.01));
    expect(e.history.present.extras.cost.outerUnit, MasonryUnit.brick);
    expect(at('draft-bar'), findsNothing);
    await snap(t, '09-taken');
    // One step back is the house as it was, and one forth the change.
    await t.tap(at('work-undo'));
    await t.pumpAndSettle();
    expect(e.estimate.total, closeTo(total, 0.01));
    await t.tap(at('work-redo'));
    await t.pumpAndSettle();
    expect(e.estimate.total, closeTo(total + sum.together, 0.01));
  });

  testWidgets('one change let go on the page of changes; the last one '
      'leaves nothing to read', (t) async {
    await open(t);
    e
      ..tryChange(DraftChange.choice('roof', RoofCovering.clayTile))
      ..tryChange(DraftChange.footing('width', 500));
    await t.pumpAndSettle();
    await t.tap(at('draft-bar'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('draft-caution-roof-roofWeight')),
        findsOneWidget);
    await t.tap(at('draft-drop-roof'));
    await t.pumpAndSettle();
    expect([for (final c in e.priceDraft.changes) c.slot], ['footing.width']);
    await t.tap(at('draft-drop-footing.width'));
    await t.pumpAndSettle();
    expect(at('draft-none'), findsOneWidget);
  });

  testWidgets('a block is set beside another before anything changes: '
      'plain words first, figures for who asks', (t) async {
    await open(t);
    final total = e.estimate.total;
    e.openStop('walls');
    await t.pumpAndSettle();
    e.openCostPage('beside:outerUnit');
    await t.pumpAndSettle();
    expect(at('try-same'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('try-pick-brick')));
    await t.pumpAndSettle();
    expect(at('try-now'), findsOneWidget);
    expect(at('try-then'), findsOneWidget);
    for (final k in ['try-delta', 'try-warmth', 'try-trips', 'try-checks']) {
      expect(at(k), findsOneWidget, reason: k);
    }
    expect(at('try-warm-cost'), findsOneWidget);
    expect(at('try-u'), findsNothing);
    await snap(t, '10-beside');
    // Looking is not changing.
    expect(e.priceDraft.isEmpty, isTrue);
    expect(e.estimate.total, total);
    await t.ensureVisible(at('try-more'));
    await t.pumpAndSettle();
    await t.tap(at('try-more'));
    await t.pumpAndSettle();
    expect(at('try-u'), findsOneWidget);
    await snap(t, '11-beside-more');

    await t.ensureVisible(at('try-add'));
    await t.pumpAndSettle();
    await t.tap(at('try-add'));
    await t.pumpAndSettle();
    expect([for (final c in e.priceDraft.changes) c.slot], ['outerUnit']);
    expect(e.quoteStage, 'walls');
    expect(at('draft-bar'), findsOneWidget);
    expect(e.estimate.total, total);
  });

  testWidgets('the footing is tried larger from its drawing, a step at a '
      'time, and never called sound', (t) async {
    await open(t);
    final was = e.history.present.extras.foundation.width;
    await t.tap(at('work-tab-found'));
    await t.pumpAndSettle();
    await t.ensureVisible(at('footing-size'));
    await t.tap(at('footing-size'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'beside:footing');
    expect(at('footing-caution'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('footing-width-more')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('footing-width-more')));
    await t.pumpAndSettle();
    expect(e.history.present.extras.foundation.width, was);
    expect(e.draftSumNow!.doc.extras.foundation.width, was + 100);
    expect(e.draftSumNow!.together, greaterThan(0));
    expect(at('try-delta'), findsOneWidget);
    await snap(t, '12-footing');
    // Pulled on its drawing: sideways wider, up taller, in whole steps.
    await t.ensureVisible(at('footing-drag'));
    await t.pumpAndSettle();
    await t.drag(at('footing-drag'), const Offset(80, 0));
    await t.pumpAndSettle();
    await t.drag(at('footing-drag'), const Offset(0, -80));
    await t.pumpAndSettle();
    final pulled = e.draftSumNow!.doc.extras.foundation;
    expect(pulled.width, greaterThan(was + 100));
    expect(pulled.width % 50, 0);
    expect(pulled.height,
        greaterThan(e.history.present.extras.foundation.height));
    expect(e.history.present.extras.foundation.width, was);
    await snap(t, '12-footing-pulled');
    await t.ensureVisible(at('footing-back'));
    await t.pumpAndSettle();
    await t.tap(at('footing-back'));
    await t.pumpAndSettle();
    expect(e.priceDraft.isEmpty, isTrue);
  });

  testWidgets('a draft kept as a plan is a house of its own: set against '
      'the house now, renamed, copied, let go', (t) async {
    await open(t);
    final total = e.estimate.total;
    e.tryChange(DraftChange.choice('outerUnit', MasonryUnit.brick));
    await t.pumpAndSettle();
    final more = e.draftSumNow!.together;
    await e.keepDraftAsPlan('Кірпіш');
    await t.pumpAndSettle();
    expect(e.priceDraft.isEmpty, isTrue);
    expect(e.estimate.total, total);

    await t.ensureVisible(at('work-plans'));
    await t.pumpAndSettle();
    await t.tap(at('work-plans'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'plans');
    expect(find.byKey(const ValueKey('plan-Кірпіш')), findsOneWidget);
    expect(e.costPlanToday(e.costPlans!.single).total,
        closeTo(total + more, 1));
    await snap(t, '13-plans');

    expect(await e.renamePlan(e.costPlans!.single, 'Қызыл кірпіш'), isTrue);
    await e.copyPlan(e.costPlans!.single);
    await t.pumpAndSettle();
    expect([for (final p in e.costPlans!) p.name],
        ['Қызыл кірпіш', 'Қызыл кірпіш 2']);
    // Two plans never share a name.
    expect(await e.renamePlan(e.costPlans!.last, 'Қызыл кірпіш'), isFalse);
    // They are kept beside the design, not only on screen.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(e.costPlansKey), contains('Қызыл кірпіш 2'));

    await t.tap(find.byKey(const ValueKey('plan-Қызыл кірпіш')));
    await t.pumpAndSettle();
    expect(e.costOpen, 'compare:Қызыл кірпіш');
    expect(at('compare-delta'), findsOneWidget);
    await snap(t, '14-compare');
    await t.ensureVisible(at('compare-take'));
    await t.pumpAndSettle();
    await t.tap(at('compare-take'));
    await t.pumpAndSettle();
    expect(e.history.present.extras.cost.outerUnit, MasonryUnit.brick);
    expect(e.estimate.total, closeTo(total + more, 1));
    e.undo();
    await t.pumpAndSettle();
    expect(e.estimate.total, closeTo(total, 0.01));

    await e.dropPlan(e.costPlans!.first);
    expect([for (final p in e.costPlans!) p.name], ['Қызыл кірпіш 2']);
  });

  testWidgets('a tap on the house opens what is tapped: a stage from the '
      'whole, the footing and the roof from their stages', (t) async {
    await open(t);
    e.pickOnHouse(const PartSource('roof'));
    await t.pumpAndSettle();
    expect(e.quoteStage, 'roof');
    e.pickOnStage('roof', const PartSource('roof'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'beside:roof');
    e.costBackStep();
    await t.pumpAndSettle();
    expect(e.quoteStage, 'roof');
    await t.tap(at('work-tab-found'));
    await t.pumpAndSettle();
    e.pickOnStage('found', const PartSource('foundation'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'beside:footing');
  });

  testWidgets('the sum in the bar is no finer than the headline, and '
      'buying and paying are one tap away', (t) async {
    await open(t);
    expect(e.estimate.examplesInTotal, isTrue);
    await t.ensureVisible(at('price-payments'));
    await t.pumpAndSettle();
    await snap(t, '13-payments');
    await t.tap(at('price-payments'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'site');
    e.costBackStep();
    await t.pumpAndSettle();
    await t.tap(at('work-tab-walls'));
    await t.pumpAndSettle();
    String bar() => t
        .widget<Text>(
            find.descendant(of: at('work-total'), matching: find.byType(Text)))
        .textSpan!
        .toPlainText();
    String headline(CostEstimate c) =>
        headlineTotal(c, (v) => e.costShort(v, c.currency));
    expect(bar(), headline(e.estimate));
    e.tryChange(DraftChange.choice('outerUnit', MasonryUnit.brick));
    await t.pumpAndSettle();
    expect(bar(), startsWith(headline(e.draftSumNow!.after)));
    expect(t.takeException(), isNull);
  });

  testWidgets('a footing tried smaller says an engineer decides, wherever '
      'its price is said', (t) async {
    await open(t);
    await t.tap(at('work-tab-found'));
    await t.pumpAndSettle();
    e
      ..tryChange(DraftChange.footing('height', 600))
      ..openCostPage('beside:footing');
    await t.pumpAndSettle();
    expect(e.draftSumNow!.together, lessThan(0));
    // Not "none that we found" over the line that an engineer decides.
    expect(at('try-delta'), findsOneWidget);
    expect(at('try-checks'), findsNothing);
    expect(at('footing-caution'), findsOneWidget);
    e.costBackStep();
    await t.pumpAndSettle();
    await t.tap(at('draft-bar'));
    await t.pumpAndSettle();
    expect(at('draft-caution-footing'), findsOneWidget);
    await t.ensureVisible(at('draft-caution-footing'));
    await snap(t, '14-review-footing');
    await t.ensureVisible(at('draft-drop-footing.height'));
    await t.pumpAndSettle();
    await t.tap(at('draft-drop-footing.height'));
    e.tryChange(DraftChange.choice('outerUnit', MasonryUnit.brick));
    await t.pumpAndSettle();
    expect(at('draft-caution-footing'), findsNothing);
  });

  testWidgets('the pages before it are still there', (t) async {
    await open(t);
    e.update(() => e.priceWorkOn = false);
    await t.pumpAndSettle();
    expect(at('work-sheet'), findsNothing);
    expect(at('cost-total'), findsOneWidget);
    e.openStop('walls');
    await t.pumpAndSettle();
    expect(at('stage-number-walls'), findsOneWidget);
  });
}
