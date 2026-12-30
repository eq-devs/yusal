import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';

void main() {
  // yusal-api writes docs/price_keys.json from pricing.go and fails its
  // tests when it is stale; this repo's docs/ holds a copy.
  final doc = jsonDecode(File('docs/price_keys.json').readAsStringSync())
      as Map<String, dynamic>;

  test('the server keeps prices for the regions the app offers', () {
    expect(doc['regions'], priceRegions);
  });

  test('the server keeps prices in the currencies the app estimates in', () {
    expect((doc['currencies'] as List).toSet(),
        {for (final c in Currency.values) c.name});
  });

  test('the server prices each product by the unit the app does', () {
    final units = doc['units'] as Map<String, dynamic>;
    for (final key in doc['keys'] as List) {
      expect(units[key], priceUnitOf(key as String), reason: key);
    }
  });

  test('the walling catalogue is the one the server hands out', () {
    // yusal-api keeps it as internal/module/pricing/catalogue.json; this is
    // a copy.
    expect(
        jsonDecode(File('docs/materials_catalogue.json').readAsStringSync()),
        jsonDecode(jsonEncode(masonryCatalogJson())));
  });

  test('every line the app estimates can be priced on the server', () {
    // Masonry other than aerated blocks is priced under masonry_<unit>.
    final lines = {
      for (final c in Currency.values) ...examplePrices(c).keys,
      for (final u in MasonryUnit.values)
        if (u != MasonryUnit.aerated) 'masonry_${u.name}',
      // The products of the shopping list, priced by their own unit.
      ...materialPriceUnits.keys,
    };
    expect((doc['keys'] as List).toSet(), lines.difference(ownPriceKeys));
    expect(lines, containsAll(ownPriceKeys));
  });
}
