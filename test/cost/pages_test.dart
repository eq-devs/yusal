import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_heat.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../funnel_test.dart' show recordEvents;
import '../storage_test.dart' show MemoryFiles;
import '../ui_shots/editor_shots_test.dart' show loadFont, shotKey;

/// Answers when the test lets it, the last asked last or first.
class SlowPrices implements PriceRepository {
  final asked = <(String, void Function(PriceBook?))>[];
  @override
  Future<PriceBook?> book(String region, Currency currency) {
    PriceBook? answer;
    var done = false;
    asked.add((
      region,
      (b) {
        answer = b;
        done = true;
      }
    ));
    return Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return !done;
    }).then((_) => answer);
  }

  @override
  Future<void> report(String r, Currency c, List<PriceReport> p) async {}
}

/// The pages behind the cost: what they say follows the design, and what is
/// done on them can be undone. With SHOTS_OUT set each is also drawn to a
/// file for a look.
void main() {
  // These are the pages before the price became one page: kept whole to
  // go back to, and tested as they were.
  setUp(() => priceWorkFirst = false);
  tearDown(() => priceWorkFirst = true);

  final out = Platform.environment['SHOTS_OUT'];
  final lang =
      AppLang.values.byName(Platform.environment['SHOTS_LANG'] ?? 'zh');
  final width = double.parse(Platform.environment['SHOTS_WIDTH'] ?? '390');
  final text = double.parse(Platform.environment['SHOTS_TEXT'] ?? '1');
  final dark = Platform.environment['SHOTS_DARK'] != null;

  if (out != null) {
    setUpAll(() async {
      await loadFont('Inter', [
        for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
      ]);
      await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
      const cjk = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
      if (File(cjk).existsSync()) await loadFont('Noto Sans SC', [cjk]);
    });
  }

  late HouseEditorState editor;
  Future<void> open(WidgetTester t,
      {PriceRepository? prices, Size? size, MemoryFiles? files}) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    t.view.physicalSize = size ?? Size(width, 844);
    t.view.devicePixelRatio = 1;
    // The size above is the usable test area. Physical system bars and
    // IME insets belong to the emulator's original pixel ratio.
    t.view.padding = FakeViewPadding.zero;
    t.view.viewPadding = FakeViewPadding.zero;
    t.view.viewInsets = FakeViewPadding.zero;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createKazakhTemplate('2026-11-17T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        overrides: [
          if (prices != null) priceRepositoryProvider.overrideWithValue(prices)
        ],
        child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildTheme(dark ? Tokens.night : Tokens.light),
                home: HouseEditor(
                    entry: ProjectEntry('project', doc),
                    store: ProjectStore(fileSystem: files ?? MemoryFiles()),
                    initialTab: 'cost')))));
    await t.pumpAndSettle();
    editor = t.state<HouseEditorState>(find.byType(HouseEditor));
  }

  Future<void> snap(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final wrong = t.takeException();
    if (wrong is FlutterError) debugPrint(wrong.toStringDeep());
    expect(wrong, isNull);
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(shotKey));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Finder at(String k) => find.byKey(Key(k));
  Future<void> tapNow(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> to(WidgetTester t, Finder f) async {
    final scroll = find
        .descendant(
            of: find.byWidgetPredicate(
                (w) => w is ScrollView && w.key is PageStorageKey ||
                    w is SingleChildScrollView && w.key is PageStorageKey),
            matching: find.byType(Scrollable))
        .first;
    // A fling on a live device can move an entire sheet instead of
    // its nested list. Walk the list until the lazy row is mounted.
    final position = t.state<ScrollableState>(scroll).position;
    if (f.evaluate().isEmpty && position.pixels > position.minScrollExtent) {
      position.jumpTo(position.minScrollExtent);
      await t.pumpAndSettle();
    }
    for (var i = 0; i < 50 && f.evaluate().isEmpty; i++) {
      final next = math.min(position.pixels + 200, position.maxScrollExtent);
      if (next <= position.pixels) break;
      position.jumpTo(next);
      await t.pumpAndSettle();
    }
    await Scrollable.ensureVisible(f.evaluate().first, alignment: 0.5);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f, {bool settle = true}) async {
    // Clear of the house, which stays over the top of the rows.
    await Scrollable.ensureVisible(f.evaluate().first, alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(f);
    settle ? await t.pumpAndSettle() : await t.pump();
  }

  // What the total is made of, whose prices it stands on and how it is
  // worked out are on the sheet behind it.
  Future<void> openScope(WidgetTester t) async {
    await to(t, at('cost-scope-open'));
    await tap(t, at('cost-scope-open'));
    expect(at('cost-scope-sheet'), findsOneWidget);
  }

  Future<void> shut(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  void gable() => editor.action('SetRoof', {
        'roof': {
          'type': 'gable',
          'ridgeDir': 'H',
          'pitchDeg': 30,
          'overhang': 500
        }
      });

  CostDetails details() => editor.history.present.extras.cost.details;

  testWidgets('prices to check: from the total, and back in one',
      (t) async {
    await open(t);
    await snap(t, '01_cost');
    await openScope(t);
    await tap(t, at('sure-example'));
    expect(editor.costOpen, 'gaps');
    expect(at('source-bar'), findsOneWidget);
    await snap(t, '02_gaps');
    editor.costBackStep();
    await t.pumpAndSettle();
    expect(editor.costOpen, isNull);
    await end(t);
  });

  testWidgets('whose prices the total stands on, and the five to price first',
      (t) async {
    await open(t);
    final e = editor.estimate;
    double from(PriceSource s) => e.lines.fold(0.0, (a, l) => a + l.from(s));
    // One source is said once, and no amount carries a mark.
    expect(from(PriceSource.example), e.lines.fold(0.0, (a, l) => a + l.total));
    await openScope(t);
    expect(at('sure-example'), findsOneWidget);
    expect(at('sure-own'), findsNothing);
    expect(at('price-example'), findsNothing);
    await shut(t);
    editor.action('SetCost', {'priceKey': 'concrete', 'price': 99000});
    await t.pumpAndSettle();
    await openScope(t);
    // With a price of the user's among them, each kind is counted, and
    // every product is of one kind.
    final goods = quoteGoods(editor.estimate);
    var counted = 0;
    for (final s in [PriceSource.example, PriceSource.own]) {
      final n = goods.where((g) => g.first.source == s).length;
      expect(n, greaterThan(0));
      expect(
          t.widget<QuoteRow>(at('sure-${s.name}')).value, contains('$n'));
      counted += n;
    }
    expect(counted, goods.length);
    await shut(t);
    editor.undo();
    await t.pumpAndSettle();
    await openScope(t);
    await tap(t, at('sure-example'));
    expect(find.text('金额最大的 5 项还在用示例价'), findsOneWidget);
    // The dearest comes first and takes a price on the spot.
    final biggest = [
      for (final c in e.purchases)
        if (c.price != null && c.source == PriceSource.example) c.total + 0.0,
      for (final l in e.lines)
        if (!l.custom && l.kit.isEmpty && l.source == PriceSource.example)
          l.total + 0.0,
    ].reduce((a, b) => a > b ? a : b);
    final rows = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('gap-'));
    expect(
        find.descendant(
            of: rows.first,
            matching: find.text(editor.costCash(biggest.round(), e.currency))),
        findsOneWidget);
    await tap(t, rows.first);
    await t.enterText(find.byType(TextField).first, '7');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    final after = editor.estimate;
    expect(after.lines.fold(0.0, (a, l) => a + l.from(PriceSource.own)),
        greaterThan(0));
    await end(t);
  });

  testWidgets('how far to build and who does it change the sum at once',
      (t) async {
    await open(t);
    await openScope(t);
    final whole = editor.estimate.total;
    await snap(t, 'scope');
    Future<void> pick(String key, int i) async {
      await tap(t,
          find.descendant(of: at(key), matching: find.byType(InkWell)).at(i));
    }

    await pick('cost-scope', 0);
    expect(details().scope, CostScope.shell);
    final shell = editor.estimate.total;
    expect(shell, lessThan(whole));
    await pick('cost-who', 1);
    expect(editor.estimate.labour, 0);
    expect(editor.estimate.total, lessThan(shell));
    editor
      ..undo()
      ..undo();
    await t.pumpAndSettle();
    expect(editor.estimate.total, whole);
    await end(t);
  });

  testWidgets('the roof sheets: count, layout, a size changed and undone',
      (t) async {
    await open(t);
    gable();
    await t.pumpAndSettle();
    final c = editor.estimate.purchases.firstWhere(
        (c) => {'roofSheet', 'profiledSheet', 'seamSheet'}.contains(c.line.key),
        orElse: () => throw StateError('no sheets'));
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    expect(at('layout-sheets'), findsOneWidget);
    await snap(t, '03_sheets');
    final before = editor.estimate.total;
    await to(t, at('spec-cover'));
    await snap(t, '04_sheet_sizes');
    await tap(t, at('spec-cover'));
    await t.enterText(find.byType(TextField).last, '1000');
    await tap(t, find.text(okText));
    await t.pumpAndSettle();
    expect(details().sheet!.cover, 1000);
    expect(editor.estimate.total, isNot(before));
    editor.undo();
    await t.pumpAndSettle();
    expect(editor.estimate.total, before);
    await end(t);
  });

  testWidgets('E10: from a sum to the plan and back, wall by wall', (t) async {
    await open(t);
    editor.action(
        'CopyFloor', {'floorId': editor.history.present.floors.first.id});
    await t.pumpAndSettle();
    final upstairs = editor.history.present.floors.last.id;
    editor.openCostPage('part:outerWalls');
    await t.pumpAndSettle();
    // All of the walls is on the page of their stage.
    expect(editor.costOpen, 'stage:walls');
    final walls = houseWalls(editor.history.present, editor.derived,
        inner: false);
    final wall = walls.firstWhere((w) => w.ref.floorId == upstairs);
    void touch() => t
        .widget<SceneView>(at('cost-model'))
        .onPick!(WallSource(wall.ref));
    touch();
    await t.pumpAndSettle();
    expect(at('wall-sheet'), findsOneWidget);
    // It counts the blocks the estimate lays there.
    expect(
        t.widget<Text>(at('wall-blocks')).textSpan!.toPlainText(),
        contains(groupDigits(editor.quoteWallCost(wall).blocks)));
    await snap(t, '13_wall');
    await tapNow(t, at('cost-wall-plan'));
    // The floor above is on the plan, the whole wall marked, however many
    // pieces it is in.
    expect(editor.tab, 'plan');
    expect(editor.floor.id, upstairs);
    expect(editor.highlights, hasLength(wall.rects.length));

    // A wall in hand on the plan opens the walls.
    editor.update(() => editor.selectedWall = editor
        .derived.floors.first.base.wallSegments
        .firstWhere((w) => editor.costFor(w.ref).cost != null));
    editor.showTab('cost');
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:walls');
    // A sheet over a wall whose floor is gone says nothing of another.
    touch();
    await t.pumpAndSettle();
    expect(at('wall-sheet'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    editor.action('DeleteFloor', {'floorId': upstairs});
    await t.pumpAndSettle();
    expect(at('cost-model'), findsOneWidget);
    touch();
    await t.pumpAndSettle();
    expect(at('wall-sheet'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await end(t);
  });

  testWidgets('money for the house: what is left, and one tap to save',
      (t) async {
    await open(t);
    gable();
    final total = editor.estimate.total.round();
    editor.action('SetCost', {'target': total + 1000000});
    await t.pumpAndSettle();
    expect(editor.houseRoom!.room, 1000000);
    // The price page says what the house costs, not what they have.
    expect(at('cost-budget'), findsNothing);
    editor.openCostPage('savings');
    await t.pumpAndSettle();
    expect(at('cost-budget'), findsOneWidget);
    expect(at('cost-room'), findsOneWidget);
    await snap(t, '14_budget_left');
    editor
      ..costBackStep()
      ..action('SetCost', {'target': total - 1000000});
    await t.pumpAndSettle();
    expect(editor.houseRoom!.over, true);
    await snap(t, '15_budget_over');
    editor.openCostPage('savings');
    await snap(t, '16_savings');
    final saving = find
        .byWidgetPredicate((w) =>
            w.key is ValueKey &&
            '${(w.key! as ValueKey).value}'.startsWith('saving-choice-'))
        .first;
    await tap(t, saving);
    expect(editor.estimate.total, lessThan(total));
    editor.undo();
    await t.pumpAndSettle();
    expect(editor.estimate.total.round(), total);
    await end(t);
  });

  testWidgets('saving for the house: the year the roof is on, year by year',
      (t) async {
    await open(t);
    editor.action('SetCost', {'currency': Currency.kzt});
    await t.pumpAndSettle();
    editor.openCostPage('savings');
    await t.pumpAndSettle();
    await tap(t, at('cost-saving-plan'));
    // Nothing is said about money nobody has named.
    expect(at('saving-roofed'), findsNothing);
    await tap(t, at('saving-monthly'));
    await t.enterText(find.byType(TextField).last, '500000');
    await tap(t, find.text(okText));
    await t.pumpAndSettle();
    expect(at('saving-roofed'), findsOneWidget);
    await snap(t, '18_saving_plan');
    await to(t, at('saving-step-walls'));
    expect(at('saving-step-walls'), findsOneWidget);
    await to(t, at('saving-step-finish'));
    await snap(t, '19_saving_plan_end');
    // It is theirs, not the design's: a shared house does not carry it.
    expect(encodeHouse(editor.history.present), isNot(contains('500000')));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('saving_pace_project'), contains('500000'));
    // Opened again, it is read back.
    editor
      ..savingPace = null
      ..savingPaceRead = false
      ..costBackStep();
    await t.pumpAndSettle();
    expect(editor.pace!.monthly, 500000);
    expect(at('cost-saving-plan'), findsOneWidget);
    await end(t);
  });

  testWidgets('what the figure is, and how the reserve and forms count',
      (t) async {
    await open(t);
    final e = editor.estimate;
    expect(t.widget<Text>(at('cost-scope-line')).data, startsWith('简装'));
    await openScope(t);
    expect(t.widget<Text>(at('cost-left-out')).data,
        e.missing.isEmpty ? contains('/ ㎡') : isNot(contains('/ ㎡')));
    await shut(t);
    editor.openCost('basis');
    await t.pumpAndSettle();
    await to(t, find.text('只算材料'));
    await snap(t, '17_basis');
    await tap(t, find.text('只算材料'));
    expect(details().reserveOnMaterials, isTrue);
    expect(editor.estimate.contingency, lessThan(e.contingency));
    await to(t, at('basis-form-uses'));
    await tap(t, at('basis-form-uses'));
    await t.enterText(find.byType(TextField).last, '3');
    await tap(t, find.text('确定'));
    expect(details().formUses, 3);
    editor
      ..undo()
      ..undo();
    expect(editor.estimate.total, e.total);
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('E10: the house coloured by money, the same as a list',
      (t) async {
    await open(t);
    await openScope(t);
    await tap(t, at('cost-open-heat'));
    expect(editor.costOpen, 'heat');
    await snap(t, '19_heat_list');
    // Dearest first, each part its sum; by the metre, what has no area is
    // said to have none and is not given a colour of the scale.
    final heat = editor.heatParts();
    expect(heat.first.value, heat.map((h) => h.value ?? 0).reduce(math.max));
    editor.update(() => editor.costHeatBy = HeatBy.area);
    await snap(t, '20_heat_area');
    expect(
        editor.heatParts().firstWhere((h) => h.part == 'foundation').level, 0);
    await tap(t, find.byKey(const ValueKey('heat-roof')));
    expect(editor.costOpen, 'stage:roof');
    editor.costBackStep();
    await t.pumpAndSettle();
    expect(editor.costOpen, 'heat');
    await end(t);
  });

  testWidgets('timber and blocks show how they are cut and laid', (t) async {
    await open(t);
    gable();
    await t.pumpAndSettle();
    for (final (key, name) in [
      ('timber', '05_timber'),
      ('blockAerated', '06_blocks'),
    ]) {
      final c = editor.estimate.purchases.firstWhere((c) => c.line.key == key);
      editor.openCostPage(editor.buyId(c));
      await t.pumpAndSettle();
      await snap(t, name);
      if (key == 'timber') {
        // The rafters are longer than the boards sold: said, not joined.
        if (lang == AppLang.zh) {
          expect(find.textContaining('8.08'), findsOneWidget);
        }
        await tap(t, at('timber-3'));
        await snap(t, '05_timber_battens');
      } else {
        expect(at('layout-blocks'), findsOneWidget);
      }
    }
    await end(t);
  });

  testWidgets('goods: ordered, come and used; the list asks for the rest',
      (t) async {
    await open(t);
    final c = editor.estimate.purchases
        .firstWhere((c) => c.line.key == 'cement' || c.line.packs != null);
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    await tap(t, at('buy-record'));
    // Nothing put in yet: it cannot be written.
    expect(t.widget<FilledButton>(at('form-ok')).onPressed, isNull);
    await t.enterText(at('form-quantity'), '2');
    await t.pumpAndSettle();
    await snap(t, '07_record');
    await tap(t, at('form-ok'));
    expect(details().events.single.kind, SiteEventKind.order);
    expect(at('buy-still'), findsOneWidget);
    await snap(t, '08_buy_with_stock');

    editor.openCostPage('site');
    await t.pumpAndSettle();
    final seen = recordEvents();
    await tap(t, at('site-pay'));
    await t.enterText(at('form-amount'), '200 000');
    await t.pumpAndSettle();
    await tap(t, at('form-ok'));
    expect(seen, ['first_payment_recorded']);
    final book = SiteLedger.of(details().events);
    expect(book.paid, 200000);
    await snap(t, '09_site');
    // Taken back: the money is not counted, the entry stays.
    final pay = details().events.last;
    await to(t, at('entry-back-${pay.id}'));
    await tap(t, at('entry-back-${pay.id}'));
    expect(SiteLedger.of(details().events).paid, 0);
    expect(at('entry-${pay.id}'), findsOneWidget);
    // The next one is not the first, even with that one taken back.
    await to(t, at('site-pay'));
    await tap(t, at('site-pay'));
    await t.enterText(at('form-amount'), '5000');
    await t.pumpAndSettle();
    await tap(t, at('form-ok'));
    expect(SiteLedger.of(details().events).paid, 5000);
    expect(seen, hasLength(1));
    await end(t);
  });

  testWidgets('an entry is on disk when the form closes, or the form says not',
      (t) async {
    final files = MemoryFiles();
    await open(t, files: files);
    editor.openCostPage('site');
    await t.pumpAndSettle();
    int onDisk() =>
        SiteLedger.of(loadHouse(utf8.encode(files.documents['project'] ?? ''))
                    .document
                    ?.extras
                    .cost
                    .details
                    .events ??
                const [])
            .paid;
    await tap(t, at('site-pay'));
    await t.enterText(at('form-amount'), '1000');
    await t.pump();
    files.failWrites = true;
    final seen = recordEvents();
    await tap(t, at('form-ok'), settle: false);
    await t.pump(const Duration(milliseconds: 100));
    // Not written: the form stays with what was put in, and says so.
    expect(at('form-ok'), findsOneWidget);
    expect(find.textContaining('没记上'), findsOneWidget);
    expect(find.text('1000'), findsOneWidget);
    expect(details().events, isEmpty);
    expect(seen, isEmpty);
    files.failWrites = false;
    // The same entry, once.
    await tap(t, at('form-ok'), settle: false);
    await t.pump(const Duration(milliseconds: 100));
    expect(onDisk(), 1000);
    expect(details().events, hasLength(1));
    await t.pumpAndSettle();
    expect(at('form-ok'), findsNothing);
    // Taking back is kept at once too.
    final pay = details().events.single;
    await to(t, at('entry-back-${pay.id}'));
    await tap(t, at('entry-back-${pay.id}'), settle: false);
    await t.pump(const Duration(milliseconds: 100));
    expect(onDisk(), 0);
    await end(t);
  });

  testWidgets('a supplier quote: gaps said, used only after a yes', (t) async {
    await open(t);
    final c = editor.estimate.purchases
        .firstWhere((c) => c.line.key == 'cement' || c.line.packs != null);
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    await to(t, at('offer-add'));
    await tap(t, at('offer-add'));
    // What is seldom said waits behind "More".
    expect(at('form-pack'), findsNothing);
    await t.enterText(at('form-vendor'), 'ТОО Мастер');
    await t.enterText(at('form-price'), '${c.price! ~/ 2}');
    await t.pumpAndSettle();
    await snap(t, '10_offer');
    await tap(t, at('form-ok'));
    expect(editor.history.present.extras.cost.prices, isEmpty);
    await tap(t, at('offer-use'));
    // It is that of this product, not of its other sizes.
    expect(editor.history.present.extras.cost.prices[c.line.id], c.price! ~/ 2);
    await to(t, at('offer-${details().offers.single.id}'));
    await snap(t, '11_offers');
    await end(t);
  });

  testWidgets('a quote with several price steps keeps them all when edited',
      (t) async {
    await open(t);
    final c = editor.estimate.purchases
        .firstWhere((c) => c.line.key == 'cement' || c.line.packs != null);
    final asked = Offer(
        id: 'steps',
        vendor: 'Yard',
        item: c.line.key,
        detail: c.line.detail,
        unit: c.unit,
        prices: const {0: 2000, 1000: 1900, 5000: 1800, 20050: 1700},
        delivery: 0,
        taxIncluded: true,
        days: 3);
    editor.patchCost({
      'offers': [asked.toJson()]
    });
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    Future<void> edit() async {
      await to(t, at('offer-steps'));
      expect(find.textContaining('3 天送到'), findsOneWidget);
      await tap(t, at('offer-steps'));
    }

    Future<void> put(String field, String v) async {
      await t.ensureVisible(at('form-$field'));
      await t.enterText(at('form-$field'), v);
      await t.pumpAndSettle();
    }

    Future<void> save() async {
      await t.ensureVisible(at('form-ok'));
      await tap(t, at('form-ok'));
      if (at('offer-use').evaluate().isNotEmpty) {
        await tap(t, find.text(cancelText).last);
      }
    }

    // Only the seller's name is changed: nothing else is.
    t.view.padding = const FakeViewPadding(top: 50);
    t.view.viewPadding = const FakeViewPadding(top: 50);
    await edit();
    // As long as it is, the form stays clear of the clock.
    expect(t.getTopLeft(find.byType(BottomSheet)).dy, greaterThanOrEqualTo(50));
    await put('vendor', 'Yard 2');
    await save();
    expect(details().offers.single.toJson(),
        {...asked.toJson(), 'vendor': 'Yard 2'});

    // A step is changed, one is taken out and one is added.
    await edit();
    await put('bulk0', '1950');
    await put('from1', '');
    await put('bulk1', '');
    expect(at('form-from4'), findsNothing);
    await put('from3', '10');
    await put('bulk3', '1600');
    // The same quantity twice cannot be kept.
    expect(find.byKey(const Key('form-problem')), findsOneWidget);
    await put('from3', '300');
    expect(find.byKey(const Key('form-problem')), findsNothing);
    expect(at('form-from4'), findsOneWidget);
    await save();
    expect(details().offers.single.prices,
        {0: 2000, 1000: 1950, 20050: 1700, 30000: 1600});
    expect(details().offers.single.days, 3);
    await end(t);
  });

  testWidgets('a stage: given whole to a contractor, held to a limit',
      (t) async {
    await open(t);
    await to(t, at('cost-stage-mep'));
    await tap(t, at('cost-stage-mep'));
    await to(t, at('cost-stage-more'));
    await tap(t, at('cost-stage-more'));
    await to(t, at('stage-limit'));
    await tap(t, at('stage-limit'));
    await t.enterText(find.byType(TextField).last, '1000');
    await tap(t, find.text(okText));
    await t.pumpAndSettle();
    expect(details().limits['mep'], 1000);
    await to(t, at('service-electric'));
    await snap(t, '12_stage');
    await tap(t, at('service-electric'));
    await tap(t, at('service-state-none'));
    expect(details().service(ServiceKind.electric), ServiceState.none);
    await end(t);
  });

  testWidgets('E02: the slow answer of the city left behind is not used',
      (t) async {
    final prices = SlowPrices();
    PriceBook book(String region, int cement, {bool cached = false}) =>
        PriceBook(
            region: region,
            currency: Currency.kzt,
            cached: cached,
            prices: {
              'cement': PriceQuote(cement, source: 'stat', date: '2026-10-01')
            });
    await open(t, prices: prices);
    editor.action('SetCost', {'region': 'almaty'});
    await t.pump();
    editor.action('SetCost', {'region': 'astana'});
    await t.pump();
    expect([for (final a in prices.asked) a.$1], ['almaty', 'astana']);
    prices.asked[1].$2(book('astana', 61000));
    await t.pump(const Duration(milliseconds: 20));
    prices.asked[0].$2(book('almaty', 99000));
    await t.pump(const Duration(milliseconds: 20));
    await t.pump();
    expect(editor.priceBook!.region, 'astana');
    expect(editor.priceBook!.prices['cement']!.price, 61000);
    expect(at('cost-prices-old'), findsNothing);

    // E01: last time's list is used and said to be; a tap asks again.
    editor.retryPrices();
    prices.asked[2].$2(book('astana', 61000, cached: true));
    await t.pump(const Duration(milliseconds: 20));
    await t.pumpAndSettle();
    expect(at('cost-prices-old'), findsOneWidget);
    await snap(t, '13_old_prices');
    await tap(t, at('cost-prices-old'));
    prices.asked[3].$2(book('astana', 62000));
    await t.pump(const Duration(milliseconds: 20));
    await t.pumpAndSettle();
    expect(at('cost-prices-old'), findsNothing);
    expect(editor.priceBook!.prices['cement']!.price, 62000);
    await end(t);
  });

  testWidgets('the city picked says what the walls are usually laid from',
      (t) async {
    final prices = SlowPrices();
    PriceBook book(String region, int brick) => PriceBook(
            region: region,
            currency: Currency.kzt,
            prices: {
              'brick': PriceQuote(brick, regional: true),
              'blockAerated': const PriceQuote(60000, regional: true),
            });
    CostSpec spec() => editor.history.present.extras.cost;
    Future<void> pick(String region, PriceBook answer) async {
      // ignore: unawaited_futures
      editor.pickRegion();
      await t.pumpAndSettle();
      await t.ensureVisible(find.text(priceRegionName(region)));
      await t.pumpAndSettle();
      await t.tap(find.text(priceRegionName(region)));
      await t.pump(const Duration(milliseconds: 400));
      prices.asked.last.$2(answer);
      await t.pump(const Duration(milliseconds: 20));
      await t.pump();
    }

    await open(t, prices: prices);
    await pick('taraz', book('taraz', 8));
    expect((spec().outerUnit, spec().innerUnit),
        (MasonryUnit.brick, MasonryUnit.brick));
    expect(find.textContaining('更便宜，墙改用它'), findsOneWidget);
    await snap(t, '17_usual_wall');
    // The next city has its own say.
    await pick('aktau', book('aktau', 1200));
    expect(spec().outerUnit, MasonryUnit.aerated);
    await t.pumpAndSettle();
    // One undo takes the walls back and leaves the city.
    editor.undo();
    await t.pumpAndSettle();
    expect((spec().region, spec().outerUnit), ('aktau', MasonryUnit.brick));
    // What the person chose stays wherever they go.
    editor.action('SetCost', {'outerUnit': MasonryUnit.cinder});
    await t.pumpAndSettle();
    await pick('almaty', book('almaty', 8));
    expect(spec().outerUnit, MasonryUnit.cinder);
    await t.pumpAndSettle();
    await end(t);
  });

  testWidgets('no city is assumed: market prices ask for it first', (t) async {
    await open(t);
    expect(editor.history.present.extras.cost.region, isNull);
    // ignore: unawaited_futures
    editor.reviewMarketPrices();
    await t.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsOneWidget);
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(editor.history.present.extras.cost.region, isNull);
    await end(t);
  });

  testWidgets('a plan kept is compared line by line and taken back', (t) async {
    await open(t);
    await editor.storeCostPlans([
      SavedPlan.of('A', editor.history.present, editor.costParts(),
          design: encodeHouse(editor.history.present))
    ]);
    editor
      ..action('SetCost', {'outerUnit': MasonryUnit.brick})
      ..openCostPage('compare:A');
    await t.pumpAndSettle();
    expect(at('compare-delta'), findsOneWidget);
    await snap(t, '14_compare');
    final brick = editor.estimate.total;
    await to(t, at('compare-take'));
    await tap(t, at('compare-take'));
    expect(editor.estimate.total, isNot(brick));
    editor.undo();
    await t.pumpAndSettle();
    expect(editor.estimate.total, brick);
    await end(t);
  });

  testWidgets('a wide screen opens the same pages in place of the budget',
      (t) async {
    await open(t, size: const Size(1280, 900));
    editor.openCostPage('gaps');
    await t.pumpAndSettle();
    expect(at('source-bar'), findsOneWidget);
    await snap(t, '15_wide');
    await tap(t, at('cost-page-back'));
    expect(editor.costOpen, isNull);
    await end(t);
  });

  // One sum, cut three ways: what a page shows is found again on the next.
  testWidgets('the head says what the total is made of and leaves out',
      (t) async {
    await open(t);
    editor.patchCost({'scope': 'shell'});
    await t.pumpAndSettle();
    final e = editor.estimate;
    final m = costMakeup(e);
    expect((m.total - e.total).abs(), lessThan(1));
    // What is not bought stands at the foot of its stage.
    for (final (k, v) in [
      ('labour', costMakeup(e, stageCosts['walls']).labour),
      ('reserve', costMakeup(e, stageCosts['walls']).reserve)
    ]) {
      editor.openCostPage('stage:walls');
      await t.pumpAndSettle();
      expect(
          t.widget<StageFact>(at('cost-stage-$k')).value, editor.itemMoney(v));
    }
    editor.openCost(null);
    await t.pumpAndSettle();
    expect(quoteGoods(e).fold(0.0, (a, g) => a + g.total),
        closeTo(m.materials, 1));
    await openScope(t);
    expect(t.widget<Text>(at('cost-left-out')).data,
        matches(RegExp('^不含门窗、水电、装修、院子、外墙保温、外墙饰面、水电气接入与手续、'
            '设计和审批、.*、家具')));
    // The choices are there too, each with what it comes to.
    final finished = editor.totalIf('SetCostDetails', {
      'details': {'scope': 'simple'}
    })!;
    expect(
        find.descendant(
            of: at('cost-scope'),
            matching: find.text(editor.shortCash(finished))),
        findsOneWidget);
    await tap(
        t,
        find
            .descendant(of: at('cost-scope'), matching: find.byType(InkWell))
            .at(2));
    expect((editor.estimate.total - finished).abs(), lessThan(1));
    // The sheet and the page behind it say the new sum at once.
    expect(t.widget<QuoteRow>(at('cost-plan-total')).value,
        editor.costCash(editor.estimate.total.round(), e.currency));
    // It is an estimate, and the headline says so.
    expect(t.widget<Text>(at('cost-total')).data!.replaceAll('\u00a0', ' '),
        '≈ ${roughFigures(editor.estimate.total)} ${currencySymbol(e.currency)}'
            .replaceAll('\u00a0', ' '));
    await shut(t);
    editor.undo();
    await t.pumpAndSettle();
    await end(t);
  });

  testWidgets('a stage is the same four, and its works open into the list',
      (t) async {
    await open(t);
    editor.patchCost({'scope': 'shell'});
    await t.pumpAndSettle();
    // The step carries its number and its name.
    await to(t, at('cost-stage-found'));
    expect(
        find.descendant(
            of: at('cost-stage-found'),
            matching: find.text(editor.costStageName('found'))),
        findsOneWidget);
    expect(
        find.descendant(of: at('cost-stage-found'), matching: find.text('2')),
        findsOneWidget);
    await tap(t, at('cost-stage-found'));
    final e = editor.estimate;
    final m = costMakeup(e, stageCosts['found']);
    // Its goods, its hands and its reserve are the sum at its head.
    final goods = quoteGoods(e, 'found').fold(0.0, (a, g) => a + g.total);
    expect(goods, closeTo(m.materials, 1));
    expect(goods + m.labour + m.services + m.reserve, closeTo(m.total, 1));
    expect(t.widget<Text>(at('cost-inside-amount')).data,
        editor.itemMoney(m.total));
    await to(t, at('cost-stage-reserve'));
    expect(t.widget<StageFact>(at('cost-stage-reserve')).value,
        editor.itemMoney(m.reserve));
    await to(t, at('cost-stage-more'));
    await tap(t, at('cost-stage-more'));
    // A work made of several products opens into them, written as the
    // list writes them.
    final line = e.lines.firstWhere((l) =>
        kitShares(l).length > 1 && stageCosts['found']!.contains(l.stage));
    final row = find.byKey(ValueKey('cost-line-${line.key}'));
    await to(t, row);
    await tap(t, row);
    final shares = kitShares(line);
    expect(
        shares.fold(0.0, (a, k) => a + k.amount),
        closeTo(
            math.min(line.total, shares.fold(0.0, (a, k) => a + k.amount)), 1));
    for (final k in shares) {
      final product =
          find.byKey(ValueKey('cost-kit-${line.key}-${k.product.line.id}'));
      await to(t, product);
      expect(
          find.descendant(
              of: product, matching: find.text(groupDigits(k.amount))),
          findsOneWidget);
    }
    // Before the reserve it is what the parts show; the reserve is said.
    await to(t, at('cost-stage-before'));
    expect(
        find.descendant(
            of: at('cost-stage-before'),
            matching: find.text(editor.costCash(m.before.round(), e.currency))),
        findsOneWidget);
    await to(t, at('cost-stage-reserve-share'));
    expect(
        find.descendant(
            of: at('cost-stage-reserve-share'),
            matching:
                find.text(editor.costCash(m.reserve.round(), e.currency))),
        findsOneWidget);
    // Its materials are the list narrowed to it.
    editor.costBackStep();
    await t.pumpAndSettle();
    await to(t, at('cost-stage-materials'));
    await tap(t, at('cost-stage-materials'));
    expect(editor.costOpen, 'list');
    expect(editor.shoppingStage, 'found');
    expect(t.widget<Text>(at('cost-sum')).data,
        editor.costShort(m.materials.round(), e.currency));
    await end(t);
  });

  testWidgets('a product bought for several stages is one row of the list',
      (t) async {
    await open(t);
    editor.patchCost({'scope': 'shell'});
    await t.pumpAndSettle();
    await tap(t, at('cost-lens-list'));
    await tap(t, at('shopping-all'));
    final e = editor.estimate;
    final groups = mergePurchases(e.purchases);
    expect(t.widget<Text>(at('cost-sum')).data,
        editor.costShort(costMakeup(e).materials.round(), e.currency));
    final g = groups.firstWhere((g) => g.first.line.id == 'rebar/Ø12');
    expect(g.rows.length, 3);
    final row = find.byKey(const ValueKey('buy-all-rebar-Ø12'));
    await to(t, row);
    expect(
        find.descendant(of: row, matching: find.text(groupDigits(g.total))),
        findsOneWidget);
    // Loaded as it is sold: one count for all three stages.
    final bars = g.rows.fold(0, (a, c) => a + c.line.packs!);
    expect(
        find.descendant(of: row, matching: find.textContaining('$bars 根')),
        findsOneWidget);
    // The stages it is for are not rows of the list.
    expect(find.byKey(const ValueKey('buy-found-rebar-Ø12')), findsNothing);
    await tap(t, find.descendant(of: row, matching: find.text('$bars 根')));
    expect(editor.costOpen, editor.buyId(g.first));
    // Its page counts the same bars, and says where each length goes.
    expect(t.widget<Text>(at('buy-count')).data, contains('$bars 根'));
    expect(t.widget<Text>(at('buy-amount')).data,
        editor.costCash(g.total, e.currency));
    for (final c in g.rows) {
      for (final p in c.line.parts.entries.where((p) => p.value > 0)) {
        final place =
            find.byKey(ValueKey('buy-for-${c.line.stage}-${p.key}'));
        await to(t, place);
        expect(
            find.descendant(
                of: place,
                matching: find.text(editor.goodsQuantity(p.value, 'm'))),
            findsOneWidget);
      }
    }
    // Opened from one stage, it is the same page of the same product.
    editor.openCostPage(editor.buyId(g.rows.last));
    await t.pumpAndSettle();
    expect(t.widget<Text>(at('buy-count')).data, contains('$bars 根'));
    // The stages bought for add up to the row of the list.
    editor.openCost(null);
    var sum = 0.0;
    for (final c in g.rows) {
      editor.openList(c.line.stage);
      await t.pumpAndSettle();
      final part = find.byKey(ValueKey('buy-${c.line.stage}-rebar-Ø12'));
      await to(t, part);
      expect(
          find.descendant(of: part, matching: find.text(groupDigits(c.total))),
          findsOneWidget);
      sum += c.total;
    }
    expect(sum, closeTo(g.total, 0.01));
    await end(t);
  });

  testWidgets('a tick on the list writes down the goods, and takes it back',
      (t) async {
    final files = MemoryFiles();
    await open(t, files: files);
    await tap(t, at('cost-lens-list'));
    // The list opens on what is bought first.
    expect(editor.shoppingStage, editor.nextStageToBuy());
    await tap(t, at('shopping-found'));
    bool bought() => boughtAll(
        mergePurchases([
          for (final c in editor.estimate.purchases)
            if (c.line.stage == 'found') c
        ]).firstWhere((g) => g.first.line.id == 'rebar/Ø12'),
        editor.goodsGot);
    expect(bought(), isFalse);
    final tick = find.byKey(const ValueKey('got-rebar/Ø12'));
    final total = editor.estimate.total;
    await to(t, tick);
    await tap(t, tick);
    expect(bought(), isTrue);
    expect(t.widget<Text>(at('shopping-left')).data, contains('买了 1 / '));
    // The goods are in the site book for this stage and no other, and the
    // price of the house is what it was.
    expect(details().events.single.stage, 'found');
    expect(details().events.single.kind, SiteEventKind.receive);
    expect(editor.estimate.total, total);
    // The seller is not asked for it any more.
    expect(editor.sellerText('found'), isNot(contains('Ø12')));
    expect(editor.sellerText('roof'), contains('Ø12'));
    await tap(t, tick);
    expect(bought(), isFalse);
    // Taken back, not wiped: both entries stay in the book.
    expect(details().events, hasLength(2));
    expect(editor.sellerText('found'), contains('Ø12'));
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('a part of the bars bought leaves the rest on the list',
      (t) async {
    await open(t);
    await tap(t, at('cost-lens-list'));
    await tap(t, at('shopping-found'));
    final c = editor.estimate.purchases.firstWhere(
        (c) => c.line.id == 'rebar/Ø12' && c.line.stage == 'found');
    final all = editor.groupOf(c);
    final bars = leftToBuy(all, const {}).all.round();
    final here = c.line.packs!;
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    await tap(t, at('buy-bought'));
    await t.enterText(find.byType(TextField).first, '20');
    await t.pumpAndSettle();
    await tap(t, find.text('记下'));
    expect(
        find.descendant(
            of: at('buy-bought'), matching: find.textContaining('20 / $bars')),
        findsOneWidget);
    await shut(t);
    expect(editor.costOpen, 'list');
    final row = find.byKey(const ValueKey('buy-found-rebar-Ø12'));
    expect(
        find.descendant(
            of: row, matching: find.textContaining('还要 ${here - 20} 根')),
        findsOneWidget);
    // The seller is asked for the rest alone.
    expect(editor.sellerText('found'), contains('Ø12 — ${here - 20} 根'));
    // Corrected to fewer, the book has the fewer.
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    await tap(t, at('buy-bought'));
    await t.enterText(find.byType(TextField).first, '12');
    await t.pumpAndSettle();
    await tap(t, find.text('记下'));
    expect(
        find.descendant(
            of: at('buy-bought'), matching: find.textContaining('12 / $bars')),
        findsOneWidget);
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('one shop is sent what is bought there and nothing else',
      (t) async {
    await open(t);
    await tap(t, at('cost-lens-list'));
    await tap(t, at('shopping-found'));
    final shop = find.byKey(const ValueKey('shop-send-metal'));
    await to(t, shop);
    await tap(t, shop);
    final text = t.widget<Text>(at('send-preview')).data!;
    expect(text, contains('Ø12'));
    expect(text, isNot(contains(buyName('concrete'))));
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('the roof is one sum on the house and one with its reserve, and '
      'each says which', (t) async {
    await open(t);
    final e = editor.estimate;
    final part = editor.costParts().of('roof')!;
    final made = costMakeup(e, stageCosts['roof']);
    expect(made.before, closeTo(part.budget, 1));
    editor.openStop('roof');
    await t.pumpAndSettle();
    // At its head with the reserve, among its works without it.
    expect(t.widget<Text>(at('cost-inside-amount')).data,
        editor.itemMoney(made.total));
    editor.openCostPage('works:roof');
    await t.pumpAndSettle();
    await to(t, at('cost-stage-before'));
    expect(
        find.descendant(
            of: at('cost-stage-before'),
            matching: find.text(
                editor.costCash(part.budget.round(), e.currency))),
        findsOneWidget);
    // The roof asked for as a part is the same page and the same sum.
    editor.openCost('part:roof');
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:roof');
    expect(t.widget<Text>(at('cost-inside-amount')).data,
        editor.itemMoney(made.total));
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('where the bars go is shown on the house', (t) async {
    await open(t);
    final c = editor.estimate.purchases
        .firstWhere((c) => c.line.id == 'rebar/Ø12');
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    SceneView scene() => t.widget<SceneView>(find.byKey(const Key('buy-model')));
    expect(scene().cost!.focus, isNull);
    final roof = find.byKey(const ValueKey('buy-for-roof-roof'));
    await to(t, roof);
    await tap(t, roof);
    expect(scene().cost!.focus, 'roof');
    // A second tap shows all of it again.
    await tap(t, roof);
    expect(scene().cost!.focus, isNull);
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('the list is found by name', (t) async {
    await open(t);
    await tap(t, at('cost-lens-list'));
    await tap(t, at('shopping-all'));
    await tap(t, at('shopping-search'));
    await t.enterText(at('shopping-find'), '钢筋');
    await t.pumpAndSettle();
    final rows = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('buy-'));
    expect(rows, findsWidgets);
    for (final e in rows.evaluate()) {
      expect((e.widget.key! as ValueKey<String>).value, contains('rebar'));
    }
    await t.enterText(at('shopping-find'), 'xyz');
    await t.pumpAndSettle();
    expect(find.text('没找到'), findsOneWidget);
    await tap(t, at('shopping-search'));
    expect(rows, findsWidgets);
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('what goes to a seller is shown first, with no price of ours',
      (t) async {
    await open(t);
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tap(t, at('cost-lens-list'));
    await tap(t, at('shopping-found'));
    await tap(t, at('editor-send'));
    String preview() => t.widget<Text>(at('send-preview')).data!;
    expect(preview(), contains('Ø12'));
    expect(preview(), isNot(contains('₸')));
    final found = preview();
    await tap(
        t,
        find
            .descendant(of: at('send-what'), matching: find.byType(InkWell))
            .last);
    expect(preview().length, greaterThan(found.length));
    // For the family it is a picture: there is no list to read.
    await tap(t, at('send-family'));
    expect(at('send-preview'), findsNothing);
    await tap(t, at('send-seller'));
    final shown = preview();
    await tap(t, at('send-copy'));
    expect(copied, shown);
    await end(t);
  });

  testWidgets('a price typed says at once what it does to the house',
      (t) async {
    await open(t);
    final bar = editor.estimate.purchases
        .firstWhere((c) => c.line.id == 'rebar/Ø12');
    editor.openCostPage(editor.buyId(bar));
    await t.pumpAndSettle();
    final before = editor.estimate.total;
    await to(t, at('buy-price'));
    await tap(t, at('buy-price'));
    expect(at('price-effect'), findsOneWidget);
    expect(at('price-effect-delta'), findsNothing);
    await t.enterText(find.byType(TextField).last, '350 000');
    await t.pumpAndSettle();
    final said = t.widget<Text>(at('price-effect-delta')).data!;
    expect(said, startsWith('−'));
    // Nothing is kept until it is.
    expect(editor.estimate.total, before);
    await tap(t, find.text('保存'));
    final less = before - editor.estimate.total;
    expect(less, greaterThan(0));
    expect(int.parse(said.replaceAll(RegExp(r'\D'), '')), closeTo(less, 1));
    editor.undo();
    await t.pumpAndSettle();
    expect(editor.estimate.total, before);
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('a change says what it did, stage by stage, and goes back',
      (t) async {
    await open(t);
    final was = editor.estimate.total;
    editor.openStop('roof');
    await t.pumpAndSettle();
    await to(t, at('cost-self'));
    await tap(t, at('cost-self'));
    final less = was - editor.estimate.total;
    expect(less, greaterThan(0));
    // A tap on what it came to says where, and the way back is there too.
    await t.tap(at('change-note'));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'change');
    expect(t.widget<Text>(at('quote-delta')).data,
        contains(editor.quoteCash(less)));
    expect(at('cost-delta-roof'), findsOneWidget);
    expect(at('cost-delta-walls'), findsNothing);
    // The bar would say it twice.
    expect(at('change-note'), findsNothing);
    await to(t, at('quote-revert'));
    await tap(t, at('quote-revert'));
    expect(editor.estimate.total, closeTo(was, 0.5));
    expect(editor.costOpen, 'stage:roof');
    await end(t);
  });

  testWidgets('a price nobody knows is not nought: the total is at least',
      (t) async {
    await open(t);
    expect(editor.estimate.missing, isEmpty);
    expect(at('cost-gaps'), findsNothing);
    // Every product has an example price today, so one is taken away.
    final e = editor.estimate;
    final short = CostEstimate(
        currency: e.currency,
        labourPct: 0,
        contingencyPct: 0,
        buildingArea: e.buildingArea,
        lines: const [
          CostLine(
              key: 'concrete',
              stage: 'found',
              quantity: 10,
              unit: 'm3',
              price: 35000),
          CostLine(
              key: 'boiler',
              stage: 'mep',
              quantity: 1,
              unit: 'pcs',
              price: 0,
              missing: ['boiler']),
        ]);
    // ignore: unawaited_futures
    showDialog<void>(
        context: editor.context,
        builder: (_) => Dialog(
            child: SingleChildScrollView(
                child: StageScope(
                    look: StageLook.home,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: editor.priceHead(short, StageLook.home))))));
    await t.pumpAndSettle();
    Finder here(Finder f) =>
        find.descendant(of: find.byType(Dialog), matching: f);
    // In words, not in a sign: at least, with no range that pretends to
    // know, and how many products are to blame.
    expect(t.widget<Text>(here(at('cost-total'))).data, startsWith('至少'));
    expect(t.widget<Text>(here(at('cost-scope-line'))).data,
        isNot(matches(r'\d')));
    expect(here(find.textContaining('1 种材料没有价格')), findsOneWidget);
    await snap(t, '21_no_price');
    await tap(t, here(at('cost-gaps')));
    expect(editor.costOpen, 'gaps');
    await end(t);
  }, skip: lang != AppLang.zh);
}
