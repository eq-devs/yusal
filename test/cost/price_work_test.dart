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
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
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
    final doc = createTemplate(
        'two', '2026-12-31T00:00:00Z', () => 'w${n++}',
        name: 'Алматыдағы үй');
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
    // Nobody is asked for their money.
    expect(find.byType(Slider), findsNothing);
    for (final s in ['prep', 'found', 'walls', 'roof', 'openings', 'mep', 'finish']) {
      expect(at('cost-stage-$s'), findsOneWidget, reason: s);
      // The number on the house is the one in the row.
      expect(
          find.descendant(
              of: at('cost-stage-$s'),
              matching: find.text('${stageNumber(s)}')),
          findsOneWidget,
          reason: s);
    }
    await snap(t, '01-whole');
    final house = t.getRect(at('cost-model'));
    final sheet = t.getRect(at('work-sheet'));
    // Two regions: neither is squeezed out by the other.
    expect(house.height, greaterThan(height * 0.3));
    expect(sheet.height, greaterThan(height * 0.4));

    await t.tap(at('cost-stage-walls'));
    await t.pumpAndSettle();
    expect(e.quoteStage, 'walls');
    expect(at('cost-model'), findsOneWidget);
    expect(at('cost-inside-name'), findsOneWidget);
    await snap(t, '02-walls');
    await t.drag(at('cost-inside-name'), const Offset(0, -300));
    await snap(t, '02-walls-down');

    expect(t.widget<Text>(at('work-at')).data, '3 / 7');

    await t.tap(at('work-prev'));
    await t.pumpAndSettle();
    expect(e.quoteStage, 'found');
    await snap(t, '03-found');

    await t.tap(at('work-all'));
    await t.pumpAndSettle();
    expect(e.quoteStage, isNull);
    expect(at('cost-stage-walls'), findsOneWidget);
  });

  testWidgets('the price is the third view of the house: the same bar, the '
      'same switch and the same foot as the drawing', (t) async {
    await open(t);
    Rect r(String k) => t.getRect(at(k));
    final voice = find.byType(VoiceSlot);
    final parts = ['editor-more', 'editor-send', 'floor-pill', 'quick-2d',
        'quick-3d', 'quick-cost'];
    final was = {for (final k in parts) k: r(k)};
    final mic = t.getRect(voice);
    // The sum is said once.
    expect(find.textContaining('≈'), findsOneWidget);
    await t.tap(at('quick-2d'));
    await t.pumpAndSettle();
    expect(e.tab, 'plan');
    for (final k in parts) {
      expect(r(k).topLeft.dy, closeTo(was[k]!.top, 0.5), reason: k);
      if (k != 'floor-pill') {
        expect(r(k).left, closeTo(was[k]!.left, 0.5), reason: k);
      }
    }
    expect(t.getRect(voice), mic);
  });

  testWidgets('back leaves a panel, then the stage, then the design as from '
      'the other views', (t) async {
    await open(t);
    e.openStop('walls');
    await t.pumpAndSettle();
    await t.tap(at('made-outerUnit'));
    await t.pumpAndSettle();
    expect(at('work-pick'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(at('work-pick'), findsNothing);
    expect(e.quoteStage, 'walls');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(e.quoteStage, isNull);
    expect(e.tab, 'cost');
  });

  testWidgets('what is not in the price is counted, and read a line to each',
      (t) async {
    await open(t);
    final names = leftOutNames(e.history.present, e.estimate);
    expect(find.text('$notInName ${names.length}'), findsOneWidget);
    await t.tap(at('cost-not-in'));
    await t.pumpAndSettle();
    expect(at('cost-not-in-sheet'), findsOneWidget);
    await snap(t, '15-not-in');
    await t.ensureVisible(at('cost-not-in-ok'));
    await t.tap(at('cost-not-in-ok'));
    await t.pumpAndSettle();
    expect(at('cost-not-in-sheet'), findsNothing);
  });

  testWidgets('the roof tapped on the house: a covering is seen on it, kept '
      'or set beside, and nothing changes by looking', (t) async {
    await open(t);
    final total = e.estimate.total;
    e.pickOnHouse(const PartSource('roof'));
    await t.pumpAndSettle();
    expect(at('work-pick'), findsOneWidget);
    expect(at('pick-mark'), findsOneWidget);
    expect(t.widget<FilledButton>(at('pick-compare')).onPressed, isNull);
    await snap(t, '16-pick-roof');
    await t.ensureVisible(find.byKey(const ValueKey('pick-clayTile')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pick-clayTile')));
    await t.pumpAndSettle();
    // The house on screen wears it; the design does not.
    expect(e.houseShown.extras.exterior.roof, RoofCovering.clayTile);
    expect(e.history.present.extras.exterior.roof, RoofCovering.metalTile);
    expect(e.priceDraft.isEmpty, isTrue);
    expect(e.estimate.total, total);
    // What the engine warns of is said, in its own words.
    expect(at('pick-caution'), findsWidgets);
    await snap(t, '17-pick-roof-tile');
    await t.ensureVisible(at('pick-compare'));
    await t.pumpAndSettle();
    await t.tap(at('pick-compare'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'beside:roof/clayTile');
    // The one looked at is whole on the screen, however far along the row.
    final chip = t.getRect(find.byKey(const ValueKey('try-pick-clayTile')));
    expect(chip.left, greaterThanOrEqualTo(0));
    expect(chip.right, lessThanOrEqualTo(t.view.physicalSize.width /
        t.view.devicePixelRatio));
    await t.ensureVisible(at('try-add'));
    await t.pumpAndSettle();
    await t.tap(at('try-add'));
    await t.pumpAndSettle();
    expect([for (final c in e.priceDraft.changes) c.slot], ['roof']);
    expect(at('work-pick'), findsNothing);
    expect(at('draft-bar'), findsOneWidget);
    expect(e.estimate.total, total);
  });

  testWidgets('a wall tapped: its blocks, its finish and its own page, and '
      'keeping it leaves all as it was', (t) async {
    await open(t);
    final wall = e.derived.floors.first.base.wallSegments
        .firstWhere((w) => w.kind == 'exterior')
        .ref;
    e.pickOnHouse(WallSource(wall));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pick-brick')));
    await t.pumpAndSettle();
    expect(e.houseShown.extras.cost.outerUnit, MasonryUnit.brick);
    await snap(t, '18-pick-brick');
    await t.tap(find.descendant(
        of: at('pick-group'), matching: find.byType(Text)).last);
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-siding')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('pick-brickTile')));
    await t.pumpAndSettle();
    await snap(t, '19-pick-facade');
    await t.ensureVisible(at('pick-keep'));
    await t.pumpAndSettle();
    await t.tap(at('pick-keep'));
    await t.pumpAndSettle();
    expect(e.houseShown, same(e.history.present));
    expect(e.priceDraft.isEmpty, isTrue);

    e.pickOnHouse(WallSource(wall));
    await t.pumpAndSettle();
    await t.ensureVisible(at('pick-wall'));
    await t.pumpAndSettle();
    await t.tap(at('pick-wall'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('the difference under a material is the one the draft then '
      'shows', (t) async {
    await open(t);
    for (final (group, value) in [
      ('roof', RoofCovering.seam as Enum),
      ('outerUnit', MasonryUnit.cinder),
      ('facade', FacadeFinish.stone),
    ]) {
      e.openPick(group);
      await t.pumpAndSettle();
      final shown = t
          .widget<Text>(find
              .descendant(
                  of: find.byKey(ValueKey('pick-${value.name}')),
                  matching: find.byType(Text))
              .last)
          .data;
      e
        ..closeWorkPanel()
        ..tryChange(DraftChange.choice(group, value));
      await t.pumpAndSettle();
      expect(t.widget<Text>(at('draft-bar-sum')).data, shown, reason: group);
      e.dropChange(group);
      await t.pumpAndSettle();
    }
  });

  testWidgets('the walls of two storeys: the whole, or one of them, on the '
      'house and in the rows', (t) async {
    await open(t);
    e.openStop('walls');
    await t.pumpAndSettle();
    expect(at('work-floors'), findsOneWidget);
    await t.ensureVisible(at('work-floors'));
    await t.pumpAndSettle();
    await t.tap(find
        .descendant(of: at('work-floors'), matching: find.byType(Text))
        .last);
    await t.pumpAndSettle();
    expect(e.workFloorNow, 1);
    final rows = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('storey-wall-'));
    expect(rows, findsWidgets);
    final id = e.history.present.floors[1].id;
    for (final w in t.widgetList(rows)) {
      expect((w.key! as ValueKey<String>).value, contains(id));
    }
    await snap(t, '20-storey');
  });

  testWidgets('the insulation is tried thicker a step at a time, from the '
      'stage whose sum it changes', (t) async {
    await open(t);
    e.openStop('openings');
    await t.pumpAndSettle();
    await t.ensureVisible(at('made-insulation'));
    await t.pumpAndSettle();
    await t.tap(at('made-insulation'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'beside:insulation');
    await t.tap(find.byKey(const ValueKey('insulation-more')));
    await t.pumpAndSettle();
    expect(e.draftSumNow!.together, greaterThan(0));
    await snap(t, '21-insulation');
    expect(e.draftSumNow!.stages['openings'], greaterThan(0));
    // The step back is the house as it is: nothing is tried.
    await t.tap(find.byKey(const ValueKey('insulation-less')));
    await t.pumpAndSettle();
    expect(e.priceDraft.isEmpty, isTrue);
  });

  testWidgets('how the house is shown is one button: apart as far as the '
      'slider says, looked through, and put back', (t) async {
    await open(t);
    expect(e.workLift.value, 1);
    await t.tap(at('work-show'));
    await t.pumpAndSettle();
    expect(t.widget<Slider>(find.byType(Slider)).key, const Key('work-lift'));
    await snap(t, '04-show');
    await t.drag(at('work-lift'), const Offset(-400, 0));
    await t.pumpAndSettle();
    expect(e.workLift.value, lessThan(0.2));
    await t.ensureVisible(at('work-glass'));
    await t.pumpAndSettle();
    await t.tap(at('work-glass'));
    await t.pumpAndSettle();
    expect(e.workGlass.value, isTrue);
    await snap(t, '04-closed');
    await t.ensureVisible(at('work-view-home'));
    await t.pumpAndSettle();
    await t.tap(at('work-view-home'));
    await t.pumpAndSettle();
    expect(e.workLift.value, 1);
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
    e.openStop('found');
    await t.pumpAndSettle();
    expect(at('draft-bar'), findsOneWidget);
    await t.tap(at('work-next'));
    await t.pumpAndSettle();
    expect(e.quoteStage, 'walls');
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
    await t.tap(at('phone-undo'));
    await t.pumpAndSettle();
    expect(e.estimate.total, closeTo(total, 0.01));
    await t.tap(at('phone-redo'));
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
    e.openStop('found');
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

  testWidgets('pulling the footing taller leaves a width between the steps '
      'as it is', (t) async {
    await open(t);
    for (final (field, value) in [('width', 625), ('height', 825)]) {
      e.action('SetFoundation', {'field': field, 'value': value});
    }
    await t.pumpAndSettle();
    e.openCostPage('beside:footing');
    await t.pumpAndSettle();
    Future<void> pull(Offset by) async {
      await t.ensureVisible(at('footing-drag'));
      await t.pumpAndSettle();
      await t.drag(at('footing-drag'), by);
      await t.pumpAndSettle();
    }

    await pull(const Offset(0, -80));
    expect([for (final c in e.priceDraft.changes) c.slot], ['footing.height']);
    var tried = e.draftSumNow!.doc.extras.foundation;
    expect(tried.width, 625);
    expect(tried.height, greaterThan(825));
    final height = tried.height;

    // Sideways the same, in the steps the buttons take.
    await pull(const Offset(80, 0));
    tried = e.draftSumNow!.doc.extras.foundation;
    expect(tried.height, height);
    expect(tried.width, greaterThan(625));
    expect((tried.width - 625) % 50, 0);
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

  testWidgets('a number on the house opens its stage; the roof and the '
      'footing are changed from theirs', (t) async {
    await open(t);
    await t.tap(find.byKey(const ValueKey('house-stage-roof')));
    await t.pumpAndSettle();
    expect(e.quoteStage, 'roof');
    e.pickOnStage('roof', const PartSource('roof'));
    await t.pumpAndSettle();
    expect(at('work-pick'), findsOneWidget);
    expect(e.quoteStage, 'roof');
    await snap(t, '22-stage-roof-pick');
    e.openStop('found');
    await t.pumpAndSettle();
    e.pickOnStage('found', const PartSource('foundation'));
    await t.pumpAndSettle();
    expect(e.costOpen, 'beside:footing');
  });

  testWidgets('the sum in the switch is no finer than the headline, and '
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
    e.openStop('walls');
    await t.pumpAndSettle();
    String bar() => t
        .widget<Text>(
            find.descendant(of: at('quick-cost'), matching: find.byType(Text)))
        .data!;
    String headline(CostEstimate c) =>
        headlineTotal(c, (v) => e.costShort(v, c.currency));
    expect(bar(), headline(e.estimate));
    e.tryChange(DraftChange.choice('outerUnit', MasonryUnit.brick));
    await t.pumpAndSettle();
    expect(bar(), headline(e.draftSumNow!.after));
    expect(t.takeException(), isNull);
  });

  testWidgets('a footing tried smaller says an engineer decides, wherever '
      'its price is said', (t) async {
    await open(t);
    e.openStop('found');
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
