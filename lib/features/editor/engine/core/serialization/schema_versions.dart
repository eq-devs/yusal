/// The last version read here. Files of older versions load with the same
/// decoder: each version only added fields.
const currentSchemaVersion = 7;

/// The version every field of a house file came with. A file is written as
/// the newest version among the fields in it, so an app that does not know
/// one of them refuses the file instead of saving it without.
///
/// A field is declared under the object it is in: list items have the path
/// of their list, `*` is any key, and the items of a map with free keys are
/// at `…/*`. An object that is not here is kept whole, unread.
///
/// A new field: raise [currentSchemaVersion] and declare it under that
/// number. Versions a released app reads are closed: 5 is 0.4.0.
/// `test/schema_versions_test.dart` fails until it is done.
const storedFields = <int, Map<String, String>>{
  5: {
    '': 'schemaVersion meta mainEntranceOpeningId defaults footprint axes '
        'floors roof extras',
    'meta': 'name createdAt updatedAt',
    'defaults': 'outerWallThickness innerWallThickness slabThickness '
        'stairRiserMax stairTread stairWidthMin floorHeight doorWidth '
        'doorHeight windowWidth windowHeight windowSill',
    'footprint': 'width depth northAngleDeg',
    'axes': 'global floor',
    'axes/global': 'id dir pos',
    'axes/floor': 'id floorId dir pos',
    'floors': 'id name height explicitWalls rooms wallOverrides openings '
        'stairs outside',
    'floors/rooms': 'id type name regions',
    'floors/rooms/regions': 'x0 x1 y0 y1',
    'floors/wallOverrides': 'type id anchor value height',
    'floors/wallOverrides/anchor': 'axisId startAxisId endAxisId',
    'floors/openings': 'kind id anchor position width height sill hinge '
        'opensTo',
    'floors/openings/anchor': 'axisId startAxisId endAxisId',
    'floors/openings/position': 'type d',
    'floors/stairs': 'type id region startEdge turn',
    'floors/stairs/region': 'x0 x1 y0 y1',
    'floors/outside': 'x0 x1 y0 y1',
    'roof': 'type parapetHeight ridgeDir pitchDeg overhang knee',
    'extras': 'furniture rooms openingLabels foundation wallLayers '
        'roofLayers floorLayers issues sleeves notes cost heat utilities '
        'site schedule areaBasis exterior basement balconies chimneys',
    'extras/furniture': 'id floorId kind x y width depth height elevation '
        'variant label',
    'extras/rooms': '*',
    'extras/rooms/*': 'note labelArea',
    'extras/openingLabels': '*',
    'extras/foundation': 'width height plinth cushion cushionExtra cover '
        'topBars bottomBars barDia stirrupDia stirrupStep partitions '
        'partitionWidth partitionHeight partitionBars partitionBarDia '
        'partitionStirrupDia bearingMin concrete type slabThickness '
        'slabBarStep pileDia pileDepth pileStep',
    'extras/wallLayers': 'name nameKk thickness material lambda',
    'extras/roofLayers': 'name nameKk thickness material lambda',
    'extras/floorLayers': 'name nameKk thickness material lambda',
    'extras/issues': 'id level title text floorId areas',
    'extras/sleeves': 'id x y diameter kind',
    'extras/notes': '*',
    'extras/cost': 'currency marketSnapshot prices labourPct contingencyPct '
        'items outerUnit innerUnit labourByWork labourPrices selfBuild '
        'region concreteOnSite owned ownedQty target paid',
    'extras/cost/prices': '*',
    'extras/cost/items': 'id name unit quantity price',
    'extras/cost/labourPrices': '*',
    'extras/cost/ownedQty': '*',
    'extras/cost/paid': '*',
    'extras/heat': 'outdoor indoor degreeDays airChange windowU doorU '
        'efficiency fuel',
    'extras/utilities': 'id floorId kind x y label',
    'extras/site': 'width depth houseX houseY fence items',
    'extras/site/items': 'id kind x y width depth label',
    'extras/schedule': 'key name status start days spent note checks',
    'extras/exterior': 'facade facadeColor roof roofColor',
    'extras/basement': 'x0 y0 x1 y1 height insulated',
    'extras/balconies': 'id kind floorId side offset length depth',
    'extras/chimneys': 'id x y kind stove',
  },

  // How things are bought and how far the estimate goes.
  6: {
    'extras/cost': 'installedPrices details',
    'extras/cost/details': 'sheet timber floor blocks loose delivered '
        'skipped services warmFloors contracts limits reserveOnMaterials '
        'formUses offers events scope',
    'extras/cost/details/sheet': 'total cover longest lap step byCover '
        'quality',
    'extras/cost/details/timber': 'stock kerf rafterStep battenStep '
        'rafterWidth rafterDepth joinRafters quality',
    'extras/cost/details/floor': 'tileWidth tileLength joint tileBox '
        'boardWidth boardLength boardBox spare',
    'extras/cost/details/blocks': 'aerated brick cinder',
    'extras/cost/details/blocks/*': 'length height width joint pallet '
        'wholePallets spare quality',
    'extras/cost/details/services': 'electric water drain heating',
    'extras/cost/details/services/*': 'state mark',
    'extras/cost/details/contracts': '*',
    'extras/cost/details/limits': '*',
    'extras/cost/details/offers': 'id vendor item detail unit prices pack '
        'minimum delivery taxIncluded validUntil days',
    'extras/cost/details/offers/prices': '*',
    'extras/cost/details/events': 'id kind date item detail unit quantity '
        'amount stage vendor ref note',
  },

  // What carries the house, walls laid from different things and the seven
  // stages.
  7: {
    'extras': 'structure',
    'extras/cost': 'unitsBy',
    'extras/cost/details': 'walls sevenStages',
    'extras/cost/details/blocks': 'silicate concreteBrick foam sandCement '
        'claydite polystyrene ceramicBlock',
    'extras/cost/details/blocks/*': 'passport',
    'extras/cost/details/blocks/*/passport': 'maker strength frost density '
        'voids lambda glue',
    'extras/cost/details/walls': '*',
    'extras/cost/details/walls/*': 'unit block',
    'extras/cost/details/walls/*/block': 'length height width joint pallet '
        'wholePallets spare quality passport',
    'extras/cost/details/walls/*/block/passport': 'maker strength frost '
        'density voids lambda glue',
    'extras/structure': 'system approved members notNeeded lintels concrete '
        'steel',
    'extras/structure/members': 'id kind width depth bars barDia stirrupDia '
        'stirrupStep cover floors at over inSlab',
    'extras/structure/concrete': 'strength mark slump frost water density',
    'extras/structure/steel': 'grade barLength gramsPerM',
    'extras/structure/steel/gramsPerM': '*',
  },
};

/// Values that came later than the field they are in: a wall laid from
/// something older apps have no word for.
const storedValues = <int, Map<String, String>>{
  7: {
    'extras/cost/outerUnit': _laterUnits,
    'extras/cost/innerUnit': _laterUnits,
  },
};
const _laterUnits = 'silicate concreteBrick foam sandCement claydite '
    'polystyrene ceramicBlock';

Map<String, Map<String, int>> _byPath(Map<int, Map<String, String>> table) {
  final out = <String, Map<String, int>>{};
  for (final MapEntry(key: version, value: paths) in table.entries) {
    for (final MapEntry(key: at, value: names) in paths.entries) {
      for (final name in names.split(' ')) {
        (out[at] ??= {})[name] = version;
      }
    }
  }
  return out;
}

final _fields = _byPath(storedFields);
final _values = _byPath(storedValues);

/// The path fields inside [key] of the object at [at] are declared under.
String storedPath(String at, String key) {
  final own = at.isEmpty ? key : '$at/$key';
  return _fields.containsKey(own) ? own : '$at/*';
}

/// The version that holds everything in [json], found at [at] in a file. A
/// field nobody declared counts as the newest.
int versionHolding(Object? json, [String at = '']) {
  var version = storedFields.keys.first;
  void take(int v) {
    if (v > version) version = v;
  }

  if (json is List) {
    for (final item in json) {
      take(versionHolding(item, at));
    }
  } else if (json is Map<String, Object?>) {
    final known = _fields[at];
    if (known == null) return version;
    for (final MapEntry(:key, :value) in json.entries) {
      take(known[key] ?? known['*'] ?? currentSchemaVersion);
      if (value is String) {
        take(_values[at.isEmpty ? key : '$at/$key']?[value] ?? version);
      } else if (value is Map || value is List) {
        take(versionHolding(value, storedPath(at, key)));
      }
    }
  }
  return version;
}
