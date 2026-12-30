import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// Asking the market for prices and reading its answer: the requests a
/// house makes, the saved result, and which of it still holds. Pure Dart.

/// Lines priced from supplier files once a vendor sends them, in the order
/// the plan's second phase names: blocks, insulation, waterproofing,
/// roofing, cable and pipe.
const marketExtraKeys = [
  'masonryExt',
  'masonryInt',
  'wallIns',
  'xps',
  'roofIns',
  'atticIns',
  'dampproof',
  'roofMembrane',
  'roofCover',
  'cable',
  'pipe',
];

/// What a price list has to say of the product of [l] for its price to be
/// the price of this one, as `docs/price-spec-dictionary.md` writes it:
/// empty while the design does not say enough, null when the product is
/// not asked for on its own.
String? productGrade(MaterialLine l, CostDetails d, RoofCovering roof) {
  String said(String quality, String size) =>
      quality.isEmpty || size.isEmpty ? '' : '$size $quality';
  // A wall's own product has its mark in the size already.
  String block(MasonryUnit u) =>
      l.detail.contains(' ') ? l.detail : said(d.block(u).quality, l.detail);
  switch (l.key) {
    case 'roofSheet' || 'profiledSheet' || 'seamSheet':
      final s = d.sheet ?? SheetSpec.usual(roof);
      final grade = said(s.quality, '${s.total}×${s.cover}');
      return s.byCover && grade.isNotEmpty ? 'cover:$grade' : grade;
    case 'timber':
      return l.detail.isEmpty ? null : said(d.timber.quality, l.detail);
    case _ when masonryUnitOf.containsKey(l.key):
      return block(masonryUnitOf[l.key]!);
    // The recipes count with these very ones.
    case 'cement':
      return 'CEM I 42.5';
    case 'sand':
      return 'natural';
    case 'crushedStone':
      return '5-20';
    case 'gypsumBoard':
      return '12.5';
    case 'osb':
      return '9 OSB-3';
    default:
      return null;
  }
}

/// Marks a request for one product of the shopping list.
const _productPrefix = 'product:';

/// An exact, quantity-bearing request for a regional quote resolver. Steel
/// is kept split by diameter so one house can contain several bar sizes.
List<Map<String, dynamic>> buildMarketRequestLines(
    HouseDocument doc, DerivedHouse derived,
    {required String rebarGrade, required String concreteGrade}) {
  final x = doc.extras;
  final plain = estimateCost(
      withExtras(
          doc, x.copyWith(cost: x.cost.copyWith(marketSnapshot: () => null))),
      derived);
  final book = SiteLedger.of(x.cost.details.events);
  final orders = ownerOrders(plain.purchases, book);
  var volume = 0.0;
  final rebar = <(String, int?, double)>[];
  for (final c in plain.purchases) {
    final l = c.line;
    // The floor on the ground is cast on its own, of another mix.
    if (l.stage != 'found' ||
        (l.key == 'concrete' && !l.lines.containsKey('concrete'))) {
      continue;
    }
    final order = orders['found:${l.id}']!;
    final needed = c.inPriceUnits(order.quantity);
    if (l.key == 'concrete') volume += needed;
    if (l.key != 'rebar') continue;
    final diameter = int.tryParse(l.detail.substring(1));
    final id = diameter == null ? 'rebar_basement' : 'rebar_$diameter';
    rebar.add((id, diameter, needed));
  }
  final out = <Map<String, dynamic>>[
    for (final (id, diameter, quantity) in rebar)
      if (quantity > 0)
        {
          'id': id,
          'material': 'rebar',
          'grade': rebarGrade,
          'diameter_mm': diameter,
          'quantity': quantity,
          'unit': 't',
          'delivery_required': false,
        },
  ];
  if (!x.cost.concreteOnSite &&
      !x.cost.details.contracts.containsKey('found') &&
      !x.cost.installedPrices.contains('concrete') &&
      !x.cost.details.skipped.contains('concrete')) {
    if (volume > 0) {
      out
        ..add({
          'id': 'concrete',
          'material': 'concrete',
          'grade': concreteGrade,
          'diameter_mm': null,
          'quantity': volume,
          'unit': 'm3',
          'delivery_required': true,
        })
        // Pumping is quoted apart from the mix; no public source prices it,
        // so it stays pending until a project quote names it.
        ..add({
          'id': 'concrete_pump',
          'material': 'concrete_pump',
          'grade': 'standard',
          'diameter_mm': null,
          'quantity': volume,
          'unit': 'm3',
          'delivery_required': false,
        });
    }
  }
  // Phase 2 materials: one line each, priced only from supplier files or
  // shared invoices with the same material key, grade word and unit (see
  // docs/price-spec-dictionary.md). Quantities are the estimate's own.
  for (final key in marketExtraKeys) {
    final l = plain.lines.where((l) => l.key == key && !l.custom).firstOrNull;
    if (l == null || l.quantity <= 0 || x.cost.installedPrices.contains(key)) {
      continue;
    }
    // Walls of several kinds have no price of one cubic metre.
    if (key.startsWith('masonry') && x.cost.details.walls.isNotEmpty) continue;
    out.add({
      'id': key,
      'material': key,
      'grade': switch (key) {
        'masonryExt' => x.cost.outerUnit.name,
        'masonryInt' => x.cost.innerUnit.name,
        _ => 'standard',
      },
      'diameter_mm': null,
      'quantity': l.quantity,
      'unit': l.unit,
      'delivery_required': false,
    });
  }
  // The products themselves, each once however many stages need it: a list
  // prices the whole order.
  final products = <String, (String, String, String, double)>{};
  for (final c in plain.purchases) {
    final l = c.line;
    final grade = productGrade(l, x.cost.details, x.exterior.roof);
    final needed = c.inPriceUnits(orders['${l.stage}:${l.id}']!.quantity);
    if (grade == null || needed <= 0) continue;
    products[l.id] = (
      l.key,
      grade,
      c.unit,
      (products[l.id]?.$4 ?? 0) + needed,
    );
  }
  for (final MapEntry(:key, value: (material, grade, unit, quantity))
      in products.entries) {
    out.add({
      'id': '$_productPrefix$key',
      'material': material,
      'grade': grade,
      'diameter_mm': null,
      'quantity': quantity,
      'unit': unit,
      'delivery_required': false,
    });
  }
  return List.unmodifiable(out);
}

/// One part of the saved market pricing: what was asked, what price was
/// taken and why, and its amount rounded to whole tenge.
class MarketLine {
  const MarketLine(
      {required this.id,
      required this.material,
      required this.quantity,
      required this.unit,
      this.grade,
      this.diameter,
      this.status = 'missing',
      this.price,
      this.amount,
      this.source,
      this.date,
      this.geography,
      this.vendor,
      this.reason,
      this.deliveryPending = false,
      this.delivery = 'unknown',
      this.includesLabour = false,
      this.validUntil});
  final String id;
  final String material;
  final String unit;
  final String? grade;
  final int? diameter;
  final double quantity;

  /// 'project', 'supplier', 'official' or 'missing'.
  final String status;
  final int? price;
  final int? amount;
  final String? source;
  final String? date;
  final String? geography;
  final String? vendor;
  final String? reason;
  final String? validUntil;

  /// The material is priced but its delivery is still to be quoted.
  final bool deliveryPending;
  final String delivery;

  /// A supply-and-install price: the work is in it, so no labour is added
  /// on top. Only one way of pricing a line is ever used.
  final bool includesLabour;
  bool get priced => amount != null;

  /// The id on the shopping list of the product this is the price of; null
  /// for a part of the estimate priced as a whole.
  String? get product => id.startsWith(_productPrefix)
      ? id.substring(_productPrefix.length)
      : null;
}

class MarketAnswer {
  const MarketAnswer(this.lines);
  final List<MarketLine> lines;
  int get subtotal => lines.fold(0, (a, l) => a + (l.amount ?? 0));
  int get missing => lines.where((l) => !l.priced || l.deliveryPending).length;
  Iterable<MarketLine> of(String material) =>
      lines.where((l) => l.material == material);
}

Map<String, dynamic>? asMap(Object? value) =>
    value is Map ? value.map((k, v) => MapEntry(k.toString(), v)) : null;

String? textOf(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

double? _number(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

bool _sameNumber(Object? a, Object? b) {
  final x = _number(a);
  final y = _number(b);
  return x != null &&
      y != null &&
      (x - y).abs() <= math.max(1e-8, x.abs() * 1e-8);
}

/// The quote calendar is shared with the Almaty resolver.
String marketDay() => DateTime.now()
    .toUtc()
    .add(const Duration(hours: 5))
    .toIso8601String()
    .substring(0, 10);

/// Prices the current takeoff from the saved result. A saved line counts
/// only while its request is unchanged; when the house changed, the line is
/// pending again and the old result stays stored for comparison. For the
/// ids in [keep] the price holds for another quantity too: what the house
/// would cost built otherwise is not worked out by losing a price.
MarketAnswer? readMarketAnswer(Map<String, dynamic> root, String? region,
    Currency currency, List<Map<String, dynamic>> requests,
    {String? today, Set<String> keep = const {}}) {
  final asOf = textOf(root['as_of']);
  final valid = asOf != null &&
      textOf(root['region']) == region &&
      root['currency'] == currency.name;
  final saved = <String, Map<String, dynamic>>{};
  for (final raw
      in root['requests'] is List ? root['requests'] as List : const []) {
    final row = asMap(raw);
    final id = textOf(row?['id']);
    if (row != null && id != null) saved[id] = row;
  }
  final results = <String, Map<String, dynamic>>{};
  for (final raw in root['lines'] is List ? root['lines'] as List : const []) {
    final row = asMap(raw);
    final id = textOf(row?['id']);
    if (row != null && id != null) results[id] = row;
  }
  final out = <MarketLine>[];
  for (final req in requests) {
    final id = req['id'] as String;
    final old = saved[id];
    final same = valid &&
        old != null &&
        old['material'] == req['material'] &&
        old['grade'] == req['grade'] &&
        old['diameter_mm'] == req['diameter_mm'] &&
        old['unit'] == req['unit'] &&
        old['delivery_required'] == req['delivery_required'] &&
        (keep.contains(id) || _sameNumber(old['quantity'], req['quantity']));
    final row = same ? results[id] : null;
    final quantity = (req['quantity'] as num).toDouble();
    final price =
        row == null ? null : _usableMarketPrice(row, req, asOf!, today);
    final until = textOf(row?['valid_until']);
    final expired = until != null && until.compareTo(today ?? asOf!) < 0;
    out.add(MarketLine(
        id: id,
        material: req['material'] as String,
        grade: textOf(req['grade']),
        diameter: req['diameter_mm'] as int?,
        quantity: quantity,
        unit: req['unit'] as String,
        status: price == null ? 'missing' : row!['status'] as String,
        price: price,
        // Each line is rounded to whole tenge before lines are added up.
        amount: price == null ? null : (price * quantity).round(),
        source: textOf(row?['source']),
        date: textOf(row?['date']),
        geography: textOf(row?['geography']),
        vendor: textOf(row?['vendor']),
        validUntil: until,
        delivery: textOf(row?['delivery']) ??
            (row?['delivery_included'] == true ? 'yes' : 'unknown'),
        deliveryPending: price != null && row!['delivery_pending'] == true,
        includesLabour: price != null && row!['includes_labour'] == true,
        reason: !same
            ? (old == null ? 'not priced yet' : 'quantity or spec changed')
            : expired
                ? 'expired'
                : textOf(row?['reason'])));
  }
  return MarketAnswer(List.unmodifiable(out));
}

/// A line of the estimate can be priced whole or by the products it is made
/// of; both are asked for, and [lines] keeps the one that is used. A line
/// priced whole needs no price of its products, and one that is not gives
/// way to its main product, whose specification is the exact one.
List<MarketLine> withoutDoubles(List<MarketLine> lines,
    List<MaterialCost> purchases, Map<String, List<KitPart>> kits) {
  final whole = {
    for (final p in lines)
      if (p.product == null && p.priced) p.material
  };
  final products = {for (final p in lines) p.product};
  return List.unmodifiable(lines.where((p) {
    if (p.product case final id?) {
      return purchases.where((c) => c.line.id == id).any((c) =>
          c.line.lines.isEmpty || !c.line.lines.keys.every(whole.contains));
    }
    if (p.priced) return true;
    final parts = kits[p.material];
    if (parts == null || parts.isEmpty) return true;
    final main = parts.reduce((a, b) => b.amount > a.amount ? b : a);
    return !products.contains(main.product.line.id);
  }));
}

/// Prices [requests] from a saved market result the way the estimate does.
List<MarketLine> priceMarketRequests(Map<String, dynamic> saved, String? region,
        Currency currency, List<Map<String, dynamic>> requests) =>
    readMarketAnswer(saved, region, currency, requests)!.lines;

int? _usableMarketPrice(Map<String, dynamic> row, Map<String, dynamic> request,
    String asOf, String? today) {
  if (!{'supplier', 'official', 'project'}.contains(row['status'])) return null;
  final price = _number(row['price']);
  final date = textOf(row['date']);
  if (price == null ||
      price <= 0 ||
      price > 0x7fffffff ||
      row['unit'] != request['unit'] ||
      date == null ||
      date.compareTo(asOf) > 0) {
    return null;
  }
  if (request['material'] == 'rebar' && request['diameter_mm'] == null) {
    return null;
  }
  if (request['delivery_required'] == true &&
      row['delivery_included'] != true &&
      row['delivery_pending'] != true) {
    return null;
  }
  final until = textOf(row['valid_until']);
  if (row['status'] == 'project' && until == null) return null;
  if (until != null) {
    final parsed = DateTime.tryParse(until);
    if (parsed == null ||
        parsed.toIso8601String().substring(0, 10) != until ||
        until.compareTo(asOf) < 0 ||
        (today != null && until.compareTo(today) < 0)) {
      return null;
    }
  }
  return price.round();
}

PriceBook? readFrozenBook(
    Map<String, dynamic>? raw, String region, Currency currency) {
  if (raw == null) return null;
  final prices = <String, PriceQuote>{};
  final labour = <String, PriceQuote>{};
  void read(Object? value, Map<String, PriceQuote> into) {
    final map = asMap(value);
    if (map == null) return;
    for (final entry in map.entries) {
      final v = entry.value;
      if (v is num) {
        into[entry.key] = PriceQuote(v.round(), source: 'snapshot');
      } else {
        final m = asMap(v);
        final p = _number(m?['price']);
        if (p != null && p > 0 && p <= 0x7fffffff) {
          into[entry.key] = PriceQuote(p.round(),
              source: textOf(m?['source']) ?? 'snapshot',
              date: textOf(m?['date']) ?? '');
        }
      }
    }
  }

  read(raw['prices'], prices);
  read(raw['labour'], labour);
  return PriceBook(
      region: region,
      currency: currency,
      prices: Map.unmodifiable(prices),
      labour: Map.unmodifiable(labour));
}
