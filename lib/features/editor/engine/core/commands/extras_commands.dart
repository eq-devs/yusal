import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/seven_stages.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/commands/cost_commands.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';

/// Default plan size, height and elevation of each furniture kind (mm).
const furnitureDefaults = <FurnitureKind, (int w, int d, int h, int z)>{
  FurnitureKind.bed: (2000, 1600, 500, 0),
  FurnitureKind.singleBed: (2000, 900, 500, 0),
  FurnitureKind.wardrobe: (1200, 600, 2200, 0),
  FurnitureKind.table: (1200, 800, 750, 0),
  FurnitureKind.diningTable: (2000, 900, 750, 0),
  FurnitureKind.chair: (450, 450, 900, 0),
  FurnitureKind.sofa: (2200, 900, 800, 0),
  FurnitureKind.desk: (1200, 600, 750, 0),
  FurnitureKind.tvStand: (1600, 450, 500, 0),
  FurnitureKind.shelf: (1000, 400, 1800, 0),
  FurnitureKind.rug: (3000, 2000, 15, 0),
  FurnitureKind.alasha: (1000, 2500, 12, 0),
  FurnitureKind.wallRug: (2000, 40, 1500, 700),
  FurnitureKind.korpe: (2000, 650, 80, 0),
  FurnitureKind.cushion: (250, 500, 300, 80),
  FurnitureKind.dastarkhan: (1400, 1400, 350, 0),
  FurnitureKind.sandyq: (1200, 580, 550, 0),
  FurnitureKind.bench: (2000, 350, 450, 0),
  FurnitureKind.hooks: (850, 60, 250, 1450),
  FurnitureKind.counter: (2400, 600, 900, 0),
  FurnitureKind.stove: (600, 600, 900, 0),
  FurnitureKind.sink: (800, 600, 900, 0),
  FurnitureKind.fridge: (700, 650, 1900, 0),
  FurnitureKind.pantry: (900, 600, 2200, 0),
  FurnitureKind.bathtub: (1700, 700, 550, 0),
  FurnitureKind.shower: (900, 900, 2000, 0),
  FurnitureKind.toilet: (400, 650, 420, 0),
  FurnitureKind.basin: (600, 450, 850, 0),
  FurnitureKind.washer: (600, 600, 850, 0),
  FurnitureKind.boiler: (450, 400, 800, 1000),
  FurnitureKind.shoeCabinet: (700, 350, 1000, 0),
  FurnitureKind.terrace: (4800, 2600, 100, 0),
  FurnitureKind.porch: (3000, 1600, 150, 0),
  FurnitureKind.custom: (1000, 600, 800, 0),
};

/// Default plan size of each plot item (mm).
const siteDefaults = <SiteKind, (int w, int d)>{
  SiteKind.barn: (6000, 4000),
  SiteKind.bathhouse: (4000, 3000),
  SiteKind.garage: (6000, 3500),
  SiteKind.toilet: (1200, 1500),
  SiteKind.shed: (3000, 2500),
  SiteKind.greenhouse: (6000, 3000),
  SiteKind.well: (1200, 1200),
  SiteKind.septic: (2000, 2000),
  SiteKind.garden: (8000, 6000),
  SiteKind.yard: (6000, 6000),
  SiteKind.gate: (4000, 300),
  SiteKind.custom: (3000, 3000),
};

/// A plot around [width] × [depth] house: room for outbuildings behind
/// and a 5 m front yard towards the street.
SitePlan defaultSitePlan(int width, int depth) {
  final w = ((width + 12000) / 1000).ceil() * 1000;
  final d = ((depth + 25000) / 1000).ceil() * 1000;
  return SitePlan(
      width: w, depth: d, houseX: ((w - width) / 2).round(), houseY: 5000);
}

HouseDocument _doc(UndoableDesignState state) => composeDocument(
    const Meta(
        name: '',
        createdAt: '1970-01-01T00:00:00Z',
        updatedAt: '1970-01-01T00:00:00Z'),
    state);

/// Why [f] cannot be where it is about to go, or null: its size when
/// [sized], then its place.
String? _furnitureProblem(UndoableDesignState state, FurnitureItem f,
    {required bool sized}) {
  final floor = state.floors.where((g) => g.id == f.floorId).firstOrNull;
  if (floor == null) return '找不到这一层';
  if (sized) {
    final size = furnitureSizeProblem(f, floorHeight: floor.height);
    if (size != null) return size;
  }
  return furniturePlaceProblem(_doc(state), f);
}

/// Edits to [HouseExtras]. Returns null when [kind] is not an extras command.
({UndoableDesignState? state, String? error})? executeExtrasCommand(
    UndoableDesignState state,
    String kind,
    Map<String, dynamic> args,
    String Function() newId) {
  var x = state.extras;
  ({UndoableDesignState? state, String? error}) ok(HouseExtras changed) {
    final next = markStages(x, changed);
    final problems = next.problems();
    if (problems.isNotEmpty) return (state: null, error: problems.first.$2);
    return (state: state.withExtras(next), error: null);
  }

  ({UndoableDesignState? state, String? error}) fail(String message) =>
      (state: null, error: message);
  int? i(String key) => (args[key] as num?)?.round();

  switch (kind) {
    case 'AddFurniture':
      final k = args['kind'] as FurnitureKind;
      final d = furnitureDefaults[k]!;
      final item = FurnitureItem(
          id: args['id'] as String? ?? newId(),
          floorId: args['floorId'] as String,
          kind: k,
          x: i('x') ?? 0,
          y: i('y') ?? 0,
          width: i('width') ?? d.$1,
          depth: i('depth') ?? d.$2,
          height: i('height') ?? d.$3,
          elevation: i('elevation') ?? d.$4,
          variant: i('variant') ?? 0,
          label: args['label'] as String?);
      if (x.furniture.any((f) => f.id == item.id)) return fail('家具 id 重复');
      final problem = _furnitureProblem(state, item, sized: true);
      if (problem != null) return fail(problem);
      return ok(x.copyWith(furniture: [...x.furniture, item]));
    // Several pieces at once, as one step: picked together, moved or
    // deleted together.
    case 'MoveFurnitureGroup' || 'DeleteFurnitureGroup':
      final ids = {
        ...(args['furnitureIds'] as List? ?? const []).cast<String>()
      };
      if (ids.isEmpty ||
          !ids.every((id) => x.furniture.any((f) => f.id == id))) {
        return fail('找不到要编辑的对象');
      }
      if (kind == 'DeleteFurnitureGroup') {
        return ok(x.copyWith(furniture: [
          for (final f in x.furniture)
            if (!ids.contains(f.id)) f
        ]));
      }
      final dx = i('dx') ?? 0;
      final dy = i('dy') ?? 0;
      final list = [
        for (final f in x.furniture)
          ids.contains(f.id) ? f.copyWith(x: f.x + dx, y: f.y + dy) : f
      ];
      for (final f in list.where((f) => ids.contains(f.id))) {
        final problem = _furnitureProblem(state, f, sized: false);
        if (problem != null) return fail(problem);
      }
      return ok(x.copyWith(furniture: list));
    case 'UpdateFurniture' || 'DeleteFurniture' || 'RotateFurniture':
      final id = args['furnitureId'] as String;
      final index = x.furniture.indexWhere((f) => f.id == id);
      if (index < 0) return fail('找不到要编辑的对象');
      final list = [...x.furniture];
      if (kind == 'DeleteFurniture') {
        list.removeAt(index);
      } else if (kind == 'RotateFurniture') {
        final f = list[index];
        final cx = f.x + f.width / 2;
        final cy = f.y + f.depth / 2;
        var turned = f.copyWith(
            width: f.depth,
            depth: f.width,
            x: (cx - f.depth / 2).round(),
            y: (cy - f.width / 2).round());
        // Turned against a wall it slides the least way clear of it.
        final doc = _doc(state);
        if (furniturePlaceProblem(doc, f) == null &&
            furniturePlaceProblem(doc, turned) != null) {
          final floor = furnitureFloor(doc, f.floorId);
          final moved = moveOntoFloor(turned, floor);
          if (moved == null ||
              (moved.x - turned.x).abs() + (moved.y - turned.y).abs() >
                  math.max(f.width, f.depth)) {
            return fail('这里转不开，先把它挪到空一点的地方');
          }
          turned = moved;
        }
        list[index] = turned;
      } else {
        final f = list[index];
        final label = args['label'];
        final newKind = args['kind'] as FurnitureKind?;
        final sized =
            ['width', 'depth', 'height', 'elevation'].any(args.containsKey) ||
                (newKind != null && newKind != f.kind);
        final placed =
            ['x', 'y', 'width', 'depth', 'floorId'].any(args.containsKey) ||
                sized;
        var next = f.copyWith(
            x: i('x'),
            y: i('y'),
            width: i('width'),
            depth: i('depth'),
            height: i('height'),
            elevation: i('elevation'),
            variant: i('variant'),
            kind: args['kind'] as FurnitureKind?,
            floorId: args['floorId'] as String?,
            label: label is String && label.isNotEmpty ? label : null,
            clearLabel:
                args.containsKey('label') && (label == null || label == ''));
        // A piece swapped for another kind takes that kind's sizes.
        if (newKind != null &&
            newKind != f.kind &&
            !['width', 'depth', 'height'].any(args.containsKey)) {
          next = clampFurnitureSize(next);
          if (furniturePlaceProblem(_doc(state), next) != null) {
            next = moveOntoFloor(
                    next, furnitureFloor(_doc(state), next.floorId)) ??
                next;
          }
        }
        if (placed) {
          final problem = _furnitureProblem(state, next, sized: sized);
          if (problem != null) return fail(problem);
        }
        list[index] = next;
      }
      return ok(x.copyWith(furniture: list));
    case 'SetRoomInfo':
      final id = args['roomId'] as String;
      final current = x.rooms[id] ?? const RoomInfo();
      final info = RoomInfo(
          note: args.containsKey('note')
              ? (args['note'] as String? ?? '')
              : current.note,
          labelArea: args.containsKey('labelArea')
              ? i('labelArea')
              : current.labelArea);
      return ok(x.copyWith(
          rooms: {
        ...x.rooms,
        id: info,
      }..removeWhere((_, v) => v.isEmpty)));
    case 'SetOpeningLabel':
      final id = args['openingId'] as String;
      final value = (args['value'] as String? ?? '').trim();
      return ok(x.copyWith(
          openingLabels: {...x.openingLabels, id: value}
            ..removeWhere((_, v) => v.isEmpty)));
    case 'SetFoundation':
      var spec = x.foundation;
      if (args['field'] != null) {
        final field = args['field'] as String;
        if (!FoundationSpec.fieldsInt.contains(field) &&
            !FoundationSpec.fieldsExtra.contains(field)) {
          return fail('操作参数无效');
        }
        spec = spec.withInt(field, i('value')!);
      }
      if (args['type'] != null) {
        spec = spec.copyWith(type: args['type'] as FoundationType);
      }
      if (args['partitions'] != null) {
        spec = spec.copyWith(partitions: args['partitions'] as bool);
      }
      if (args['concrete'] != null) {
        spec = spec.copyWith(concrete: args['concrete'] as String);
      }
      if (args['reset'] == true) spec = const FoundationSpec();
      return ok(x.copyWith(foundation: spec));
    case 'SetStructure':
      final next = patchStructure(
          x.structure, args['structure'] as Map<String, dynamic>);
      return next == null ? fail('承重结构设置无效') : ok(x.copyWith(structure: next));
    case 'SetLayers':
      final layers = List<Layer>.of(args['layers'] as List<Layer>);
      if (layers.isEmpty) return fail('至少保留一层构造');
      return ok(switch (args['group'] as String) {
        'wall' => x.copyWith(wallLayers: layers),
        'roof' => x.copyWith(roofLayers: layers),
        _ => x.copyWith(floorLayers: layers),
      });
    case 'AddIssue':
      final issue = UserIssue(
          id: args['id'] as String? ?? newId(),
          level: args['level'] as IssueLevel? ?? IssueLevel.chk,
          title: (args['title'] as String? ?? '').trim(),
          text: (args['text'] as String? ?? '').trim(),
          floorId: args['floorId'] as String?,
          areas: List.of(args['areas'] as List<(int, int, int, int)>? ?? []));
      if (issue.title.isEmpty) return fail('请填写标题');
      return ok(x.copyWith(issues: [...x.issues, issue]));
    case 'UpdateIssue' || 'DeleteIssue':
      final id = args['issueId'] as String;
      final index = x.issues.indexWhere((e) => e.id == id);
      if (index < 0) return fail('找不到要编辑的对象');
      final list = [...x.issues];
      if (kind == 'DeleteIssue') {
        list.removeAt(index);
      } else {
        final title = (args['title'] as String?)?.trim();
        if (title != null && title.isEmpty) return fail('请填写标题');
        list[index] = list[index].copyWith(
            level: args['level'] as IssueLevel?,
            title: title,
            text: (args['text'] as String?)?.trim(),
            floorId: args['floorId'] as String?,
            areas: args['areas'] as List<(int, int, int, int)>?);
      }
      return ok(x.copyWith(issues: list));
    case 'AddSleeve':
      return ok(x.copyWith(sleeves: [
        ...x.sleeves,
        Sleeve(
            id: args['id'] as String? ?? newId(),
            x: i('x')!,
            y: i('y')!,
            diameter: i('diameter') ?? 110,
            kind: args['kind'] as SleeveKind? ?? SleeveKind.sewer)
      ]));
    case 'UpdateSleeve' || 'DeleteSleeve':
      final id = args['sleeveId'] as String;
      final index = x.sleeves.indexWhere((s) => s.id == id);
      if (index < 0) return fail('找不到要编辑的对象');
      final list = [...x.sleeves];
      if (kind == 'DeleteSleeve') {
        list.removeAt(index);
      } else {
        final s = list[index];
        list[index] = Sleeve(
            id: s.id,
            x: i('x') ?? s.x,
            y: i('y') ?? s.y,
            diameter: i('diameter') ?? s.diameter,
            kind: args['kind'] as SleeveKind? ?? s.kind);
      }
      return ok(x.copyWith(sleeves: list));
    case 'SetNote':
      final key = args['key'] as String;
      final value = (args['value'] as String? ?? '').trim();
      return ok(x.copyWith(
          notes: {...x.notes, key: value}..removeWhere((_, v) => v.isEmpty)));

    // ------------------------------------------------------------ cost
    case 'SetCost':
      var cost = x.cost;
      final currency = args['currency'] as Currency?;
      if (currency != null && currency == (cost.currency ?? Currency.kzt)) {
        // Making the default explicit must preserve recorded payments.
        cost = cost.copyWith(currency: currency);
      } else if (currency != null) {
        if (cost.paid.isNotEmpty ||
            x.schedule.any((s) => s.spent > 0) ||
            cost.items.isNotEmpty ||
            cost.details.events.isNotEmpty ||
            cost.labourPrices.isNotEmpty) {
          return fail('请先处理原币种的付款记录、自定义项目和人工报价');
        }
        cost = cost.copyWith(
            currency: currency,
            marketSnapshot: () => null,
            prices: const {},
            labourPrices: const {},
            installedPrices: const [],
            target: () => null,
            details: cost.details.copyWith(
                contracts: const {}, limits: const {}, offers: const []),
            paid: const {});
      }
      if (args.containsKey('labourPct')) {
        cost = cost.copyWith(labourPct: i('labourPct'));
      }
      if (args.containsKey('contingencyPct')) {
        cost = cost.copyWith(contingencyPct: i('contingencyPct'));
      }
      if (args['priceKey'] != null) {
        final key = args['priceKey'] as String;
        final price = i('price');
        final included = args['includesLabour'] as bool? ??
            cost.installedPrices.contains(key);
        cost = cost.copyWith(
            installedPrices: [
              for (final k in cost.installedPrices)
                if (k != key) k,
              if (price != null && included) key,
            ],
            prices: {...cost.prices, key: price ?? 0}
              ..removeWhere((k, _) => k == key && price == null));
      }
      if (args['resetPrices'] == true) {
        cost = cost.copyWith(prices: const {}, installedPrices: const []);
      }
      if (args['outerUnit'] != null) {
        cost = withUnit(cost, outer: args['outerUnit'] as MasonryUnit);
      }
      if (args['innerUnit'] != null) {
        cost = withUnit(cost, inner: args['innerUnit'] as MasonryUnit);
      }
      if (args['outerUnit'] != null || args['innerUnit'] != null) {
        final region = args['usualUnit'] == true;
        cost = cost.copyWith(
            unitsBy: () => region ? UnitsBy.region : UnitsBy.person);
      }
      if (args['concreteOnSite'] != null) {
        cost = cost.copyWith(concreteOnSite: args['concreteOnSite'] as bool);
      }
      if (args['labourByWork'] != null) {
        cost = cost.copyWith(labourByWork: args['labourByWork'] as bool);
      }
      if (args['labourKey'] != null) {
        final key = args['labourKey'] as String;
        final price = i('labourPrice');
        cost = cost.copyWith(
            labourPrices: {...cost.labourPrices, key: price ?? 0}
              ..removeWhere((k, _) => k == key && price == null));
      }
      if (args['selfAll'] != null) {
        cost = cost.copyWith(selfBuild: [
          if (args['selfAll'] as bool)
            for (final s in costStages)
              if (s != 'general' && s != 'other') s
        ]);
      }
      if (args['selfStage'] != null) {
        final stage = args['selfStage'] as String;
        cost = cost.copyWith(selfBuild: [
          ...cost.selfBuild.where((s) => s != stage),
          if (args['self'] != false) stage
        ]);
      }
      if (args['ownedKey'] != null) {
        // A material the family has, or no longer has.
        final key = args['ownedKey'] as String;
        // With a quantity the family has that much of it; without one,
        // all the house needs.
        final qty = i('ownedQty');
        final part = qty != null && qty > 0 && args['owned'] != false;
        cost = cost.copyWith(owned: [
          ...cost.owned.where((k) => k != key),
          if (args['owned'] != false && !part) key
        ], ownedQty: {
          for (final e in cost.ownedQty.entries)
            if (e.key != key) e.key: e.value,
          if (part) key: qty
        });
      }
      if (args.containsKey('target')) {
        final target = i('target');
        cost = cost.copyWith(
            target: () => target == null || target <= 0 ? null : target);
      }
      if (args['paidStage'] != null) {
        // What has been paid for a stage so far; nothing takes it away.
        final stage = args['paidStage'] as String;
        final paid = i('paid');
        cost = cost.copyWith(paid: {
          for (final e in cost.paid.entries)
            if (e.key != stage) e.key: e.value,
          if (paid != null && paid > 0) stage: paid
        });
        // The schedule has a place for the same sum: only one is kept.
        if (x.schedule.any((s) => s.key == stage && s.spent != 0)) {
          x = x.copyWith(schedule: [
            for (final s in x.schedule)
              s.key == stage ? s.copyWith(spent: 0) : s
          ]);
        }
      }
      if (args.containsKey('region')) {
        final region = (args['region'] as String?)?.trim();
        cost = cost.copyWith(
            region: () => region == null || region.isEmpty ? null : region,
            marketSnapshot: region == cost.region ? null : () => null);
      }
      // Set last: a change of currency or region above clears it.
      if (args.containsKey('marketSnapshot')) {
        final snapshot = args['marketSnapshot'] as Map<String, dynamic>?;
        cost = cost.copyWith(marketSnapshot: () => snapshot);
      }
      return ok(x.copyWith(cost: cost));
    case 'SetCostDetails':
      final next =
          patchDetails(x.cost, args['details'] as Map<String, dynamic>);
      return next == null ? fail('造价设置无效') : ok(x.copyWith(cost: next));
    case 'RecordSite':
      final errors = <String>[];
      final list = args['events'] as List;
      final events = [
        for (final (i, e) in list.indexed)
          SiteEvent.fromJson(
              e, JsonPath.root / i, JsonReader((_, at, __) => errors.add(at)))
      ];
      if (errors.isNotEmpty || events.isEmpty) return fail('记录无法识别');
      final (book, problem) = recordEvents(x.cost, events);
      return book != null
          ? ok(x.copyWith(cost: book))
          : fail(switch (problem!) {
              EntryProblem.repeated => '这个编号已经用过',
              EntryProblem.nothing => '请填写数量或金额',
              EntryProblem.noDate => '日期无效',
              EntryProblem.notInStore => '库存没有这么多',
              EntryProblem.tooMuchBack => '退回的比付出的多',
              EntryProblem.noSuchEntry => '找不到要冲销或对应的记录',
              EntryProblem.needed => '后面的记录还用着它，请先冲销后面的',
            });
    case 'AddCostItem':
      final name = (args['name'] as String? ?? '').trim();
      if (name.isEmpty) return fail('请填写名称');
      final item = CostItem(
          id: args['id'] as String? ?? newId(),
          name: name,
          unit: (args['unit'] as String? ?? '').trim(),
          quantity: i('quantity') ?? 100,
          price: i('price') ?? 0);
      return ok(
          x.copyWith(cost: x.cost.copyWith(items: [...x.cost.items, item])));
    case 'UpdateCostItem' || 'DeleteCostItem':
      final id = args['itemId'] as String;
      final list = [...x.cost.items];
      final index = list.indexWhere((e) => e.id == id);
      if (index < 0) return fail('找不到要编辑的对象');
      if (kind == 'DeleteCostItem') {
        list.removeAt(index);
      } else {
        final name = (args['name'] as String?)?.trim();
        if (name != null && name.isEmpty) return fail('请填写名称');
        list[index] = list[index].copyWith(
            name: name,
            unit: (args['unit'] as String?)?.trim(),
            quantity: i('quantity'),
            price: i('price'));
      }
      return ok(x.copyWith(cost: x.cost.copyWith(items: list)));

    // ------------------------------------------------------------ heat
    case 'SetHeat':
      var heat = x.heat;
      if (args['field'] != null) {
        final field = args['field'] as String;
        if (!HeatSpec.fields.contains(field)) return fail('操作参数无效');
        heat = heat.withInt(field, i('value')!);
      }
      if (args['fuel'] != null) {
        final fuel = args['fuel'] as FuelKind;
        // A new fuel brings its usual efficiency unless one is given.
        heat = heat.withFuel(fuel);
        if (args['field'] != 'efficiency') {
          heat = heat.withInt('efficiency', fuelEfficiency[fuel]!);
        }
      }
      if (args['reset'] == true) heat = const HeatSpec();
      return ok(x.copyWith(heat: heat));

    case 'SetAreaBasis':
      final basis = args['basis'];
      if (basis is! AreaBasis) return fail('操作参数无效');
      return ok(x.copyWith(areaBasis: basis));

    case 'SetExterior':
      var e = x.exterior;
      if (args['facade'] != null) {
        final v = args['facade'];
        if (v is! FacadeFinish) return fail('操作参数无效');
        e = e.copyWith(facade: v);
      }
      if (args['roof'] != null) {
        final v = args['roof'];
        if (v is! RoofCovering) return fail('操作参数无效');
        e = e.copyWith(roof: v);
      }
      for (final key in const ['facadeColor', 'roofColor']) {
        if (!args.containsKey(key)) continue;
        final v = args[key];
        if (v != null && (v is! num || v < 0 || v > 0xffffff)) {
          return fail('颜色无效');
        }
        final c = (v as num?)?.round();
        e = key == 'facadeColor'
            ? e.copyWith(facadeColor: () => c)
            : e.copyWith(roofColor: () => c);
      }
      return ok(x.copyWith(exterior: e));

    case 'SetBasement':
      if (args['remove'] == true) {
        return ok(x.copyWith(clearBasement: true));
      }
      final fw = state.footprint.width;
      final fd = state.footprint.depth;
      var b = x.basement ?? BasementSpec(x0: 0, y0: 0, x1: fw, y1: fd);
      for (final key in const ['x0', 'y0', 'x1', 'y1', 'height']) {
        final v = args[key];
        if (v == null) continue;
        if (v is! num) return fail('操作参数无效');
        final n = v.round();
        b = switch (key) {
          'x0' => b.copyWith(x0: n),
          'y0' => b.copyWith(y0: n),
          'x1' => b.copyWith(x1: n),
          'y1' => b.copyWith(y1: n),
          _ => b.copyWith(height: n),
        };
      }
      if (args['insulated'] != null) {
        final v = args['insulated'];
        if (v is! bool) return fail('操作参数无效');
        b = b.copyWith(insulated: v);
      }
      if (b.x0 < 0 || b.y0 < 0 || b.x1 > fw || b.y1 > fd) {
        return fail('地下室要在房子下面，不能超出外墙');
      }
      if (b.x1 - b.x0 < BasementSpec.minSide ||
          b.y1 - b.y0 < BasementSpec.minSide) {
        return fail('地下室每边至少 ${BasementSpec.minSide} 毫米');
      }
      if (b.height < BasementSpec.minHeight ||
          b.height > BasementSpec.maxHeight) {
        return fail('地下室净高要在 ${BasementSpec.minHeight} 到 '
            '${BasementSpec.maxHeight} 毫米之间');
      }
      return ok(x.copyWith(basement: b));

    // ------------------------------------------------------- utilities
    case 'AddUtility' || 'AddUtilities':
      final raw = kind == 'AddUtility'
          ? [args]
          : (args['points'] as List).cast<Map<String, dynamic>>();
      final ids = {for (final u in x.utilities) u.id};
      final added = <UtilityPoint>[];
      for (final p in raw) {
        final point = UtilityPoint(
            id: p['id'] as String? ?? newId(),
            floorId: p['floorId'] as String? ?? args['floorId'] as String,
            kind: p['kind'] as UtilityKind,
            x: (p['x'] as num).round(),
            y: (p['y'] as num).round(),
            label: p['label'] as String?);
        if (!state.floors.any((f) => f.id == point.floorId)) {
          return fail('找不到要编辑的对象');
        }
        if (!ids.add(point.id)) return fail('点位 id 重复');
        if (!_inHouse(state, point)) return fail('水电点要在房子里面');
        added.add(point);
      }
      if (added.isEmpty) return fail('没有可以添加的点位');
      return ok(x.copyWith(utilities: [...x.utilities, ...added]));
    case 'UpdateUtility' || 'DeleteUtility':
      final id = args['utilityId'] as String;
      final list = [...x.utilities];
      final index = list.indexWhere((u) => u.id == id);
      if (index < 0) return fail('找不到要编辑的对象');
      if (kind == 'DeleteUtility') {
        list.removeAt(index);
      } else {
        final label = args['label'];
        list[index] = list[index].copyWith(
            x: i('x'),
            y: i('y'),
            kind: args['kind'] as UtilityKind?,
            label: label is String && label.isNotEmpty ? label : null,
            clearLabel:
                args.containsKey('label') && (label == null || label == ''));
        if (!_inHouse(state, list[index])) return fail('水电点要在房子里面');
      }
      return ok(x.copyWith(utilities: list));
    case 'ClearUtilities':
      final floorId = args['floorId'] as String?;
      final kinds = (args['kinds'] as List?)?.cast<UtilityKind>();
      final list = [
        for (final u in x.utilities)
          if ((floorId != null && u.floorId != floorId) ||
              (kinds != null && !kinds.contains(u.kind)))
            u
      ];
      if (list.length == x.utilities.length) return fail('没有可以清除的点位');
      return ok(x.copyWith(utilities: list));

    // -------------------------------------------------------- balconies
    case 'AddBalcony' || 'UpdateBalcony' || 'DeleteBalcony':
      final list = [...x.balconies];
      Balcony b;
      int index;
      if (kind == 'AddBalcony') {
        final k = args['kind'];
        if (k is! BalconyKind) return fail('操作参数无效');
        final canopy = k == BalconyKind.canopy;
        final floorId = args['floorId'] as String? ??
            (canopy || state.floors.length < 2
                ? state.floors.first.id
                : state.floors[1].id);
        final side = args['side'] as HouseSide? ?? HouseSide.front;
        final along = side == HouseSide.front || side == HouseSide.back
            ? state.footprint.width
            : state.footprint.depth;
        final length = i('length') ?? math.min(along, canopy ? 2000 : 3000);
        final id = args['id'] as String? ?? newId();
        if (list.any((e) => e.id == id)) return fail('阳台 id 重复');
        b = Balcony(
            id: id,
            kind: k,
            floorId: floorId,
            side: side,
            offset: i('offset') ?? ((along - length) / 2).round(),
            length: length,
            depth: i('depth') ?? (canopy ? 1500 : 1200));
        index = list.length;
        list.add(b);
      } else {
        index = list.indexWhere((e) => e.id == args['balconyId']);
        if (index < 0) return fail('找不到要编辑的对象');
        if (kind == 'DeleteBalcony') {
          list.removeAt(index);
          return ok(x.copyWith(balconies: list));
        }
        b = list[index] = list[index].copyWith(
            side: args['side'] as HouseSide?,
            offset: i('offset'),
            length: i('length'),
            depth: i('depth'));
      }
      final floor = state.floors.indexWhere((f) => f.id == b.floorId);
      if (floor < 0) return fail('找不到要编辑的对象');
      if (b.kind == BalconyKind.balcony && floor == 0) {
        return fail('阳台要挑在二层或更高的楼层；一层门口请用雨棚');
      }
      if (b.kind == BalconyKind.canopy && floor != 0) {
        return fail('雨棚只能加在一层门口');
      }
      final along = b.side == HouseSide.front || b.side == HouseSide.back
          ? state.footprint.width
          : state.footprint.depth;
      if (b.length < Balcony.minLength) {
        return fail('长度至少 ${Balcony.minLength} 毫米');
      }
      if (b.offset < 0 || b.offset + b.length > along) {
        return fail('超出了这面墙的长度 ($along 毫米)');
      }
      final most = Balcony.maxDepth[b.kind]!;
      if (b.depth < Balcony.minDepth || b.depth > most) {
        return fail('挑出深度要在 ${Balcony.minDepth} 到 $most 毫米之间');
      }
      list[index] = b;
      return ok(x.copyWith(balconies: list));

    // --------------------------------------------------------- chimneys
    case 'AddChimney' || 'UpdateChimney' || 'DeleteChimney':
      final list = [...x.chimneys];
      int index;
      if (kind == 'AddChimney') {
        final id = args['id'] as String? ?? newId();
        if (list.any((e) => e.id == id)) return fail('烟囱 id 重复');
        list.add(Chimney(
            id: id,
            x: i('x') ?? (state.footprint.width / 2).round(),
            y: i('y') ?? (state.footprint.depth / 2).round(),
            kind: args['kind'] as ChimneyKind? ?? ChimneyKind.brick,
            stove: args['stove'] as StoveKind? ?? StoveKind.none));
        index = list.length - 1;
      } else {
        index = list.indexWhere((e) => e.id == args['chimneyId']);
        if (index < 0) return fail('找不到要编辑的对象');
        if (kind == 'DeleteChimney') {
          list.removeAt(index);
          return ok(x.copyWith(chimneys: list));
        }
        list[index] = list[index].copyWith(
            x: i('x'),
            y: i('y'),
            kind: args['kind'] as ChimneyKind?,
            stove: args['stove'] as StoveKind?);
      }
      final c = list[index];
      final half = c.size / 2;
      if (c.x - half < 0 ||
          c.y - half < 0 ||
          c.x + half > state.footprint.width ||
          c.y + half > state.footprint.depth) {
        return fail('烟囱要在房子里面');
      }
      return ok(x.copyWith(chimneys: list));

    // ------------------------------------------------------------ site
    case 'SetSite':
      final current = x.site ??
          defaultSitePlan(state.footprint.width, state.footprint.depth);
      return ok(x.copyWith(
          site: current.copyWith(
              width: i('width'),
              depth: i('depth'),
              houseX: i('houseX'),
              houseY: i('houseY'),
              fence: args['fence'] as bool?)));
    case 'ClearSite':
      if (x.site == null) return fail('还没有宅基地');
      return ok(x.copyWith(clearSite: true));
    case 'AddSiteItem':
      final site = x.site ??
          defaultSitePlan(state.footprint.width, state.footprint.depth);
      final k = args['kind'] as SiteKind;
      final d = siteDefaults[k]!;
      final item = SiteItem(
          id: args['id'] as String? ?? newId(),
          kind: k,
          x: i('x') ?? 0,
          y: i('y') ?? 0,
          width: i('width') ?? d.$1,
          depth: i('depth') ?? d.$2,
          label: args['label'] as String?);
      if (site.items.any((e) => e.id == item.id)) return fail('附属设施 id 重复');
      return ok(x.copyWith(site: site.copyWith(items: [...site.items, item])));
    case 'UpdateSiteItem' || 'DeleteSiteItem' || 'RotateSiteItem':
      final site = x.site;
      if (site == null) return fail('找不到要编辑的对象');
      final id = args['siteItemId'] as String;
      final list = [...site.items];
      final index = list.indexWhere((e) => e.id == id);
      if (index < 0) return fail('找不到要编辑的对象');
      final item = list[index];
      if (kind == 'DeleteSiteItem') {
        list.removeAt(index);
      } else if (kind == 'RotateSiteItem') {
        final cx = item.x + item.width / 2;
        final cy = item.y + item.depth / 2;
        list[index] = item.copyWith(
            width: item.depth,
            depth: item.width,
            x: (cx - item.depth / 2).round(),
            y: (cy - item.width / 2).round());
      } else {
        final label = args['label'];
        list[index] = item.copyWith(
            x: i('x'),
            y: i('y'),
            width: i('width'),
            depth: i('depth'),
            kind: args['kind'] as SiteKind?,
            label: label is String && label.isNotEmpty ? label : null,
            clearLabel:
                args.containsKey('label') && (label == null || label == ''));
      }
      return ok(x.copyWith(site: site.copyWith(items: list)));

    // -------------------------------------------------------- schedule
    case 'SetStage':
      final key = args['stageKey'] as String;
      final stages = [...x.stages];
      final index = stages.indexWhere((s) => s.key == key);
      if (index < 0) return fail('找不到要编辑的对象');
      var stage = stages[index];
      if (args.containsKey('start')) {
        final start = (args['start'] as String? ?? '').trim();
        stage = start.isEmpty
            ? stage.copyWith(clearStart: true)
            : stage.copyWith(start: start);
      }
      if (args['toggleCheck'] != null) {
        final c = i('toggleCheck')!;
        stage = stage.copyWith(
            checks: stage.checks.contains(c)
                ? [
                    for (final e in stage.checks)
                      if (e != c) e
                  ]
                : [...stage.checks, c]);
      }
      final name = (args['name'] as String?)?.trim();
      if (name != null && name.isEmpty && stage.custom) {
        return fail('请填写名称');
      }
      stage = stage.copyWith(
          status: args['status'] as StageStatus?,
          days: i('days'),
          spent: i('spent'),
          note: (args['note'] as String?)?.trim(),
          name: name);
      stages[index] = stage;
      return ok(x.copyWith(
          schedule: stages,
          // Written down here last, so this is the sum paid for it.
          cost: args['spent'] != null && x.cost.paid.containsKey(key)
              ? x.cost.copyWith(paid: {
                  for (final e in x.cost.paid.entries)
                    if (e.key != key) e.key: e.value
                })
              : null));
    case 'AddStage':
      final name = (args['name'] as String? ?? '').trim();
      if (name.isEmpty) return fail('请填写名称');
      final stages = [...x.stages];
      final after = args['after'] as String?;
      final at = after == null
          ? stages.length
          : stages.indexWhere((s) => s.key == after) + 1;
      stages.insert(
          at <= 0 ? stages.length : at,
          BuildStage(
              key: 'own-${args['id'] as String? ?? newId()}',
              name: name,
              days: i('days') ?? 7));
      return ok(x.copyWith(schedule: stages));
    case 'DeleteStage':
      final key = args['stageKey'] as String;
      final stages = [...x.stages];
      final index = stages.indexWhere((s) => s.key == key);
      if (index < 0) return fail('找不到要编辑的对象');
      if (!stages[index].custom) return fail('自带的施工阶段不能删除，可以标记为完成');
      stages.removeAt(index);
      return ok(x.copyWith(schedule: stages));
    case 'ResetSchedule':
      return ok(x.copyWith(schedule: const []));
  }
  return null;
}

/// A point of the wiring or plumbing stands in the house, as a chimney
/// does: on its walls' line at most, never out in the yard.
bool _inHouse(UndoableDesignState state, UtilityPoint p) =>
    p.x >= 0 &&
    p.y >= 0 &&
    p.x <= state.footprint.width &&
    p.y <= state.footprint.depth;
