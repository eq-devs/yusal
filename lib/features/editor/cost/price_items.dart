import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

/// Everything a stage takes, bought or paid for. Nothing is left out: with
/// the hands and the reserve it comes to what the stage costs.
extension PriceItemsPart on HouseEditorState {
  /// The heading a product stands under, by what it is; in the walls and
  /// under the ground by what it is for.
  static const _byKey = {
    'waterPipe': 'pipes',
    'drainPipe': 'pipes',
    'heatPipe': 'pipes',
    'tile': 'floor',
    'tileGlue': 'floor',
    'laminate': 'floor',
    'skirting': 'floor',
    'plaster': 'wall',
    'primer': 'wall',
    'putty': 'wall',
    'paint': 'wall',
    'doorInt': 'door',
    'doorEntry': 'door',
    'doorOuter': 'door',
    'window': 'window',
    'cable': 'cable',
    'screed': 'screed',
    'elecPoint': 'device',
    'radiator': 'device',
    'boiler': 'device',
    'sanitary': 'device',
  };
  static const _byLine = {
    'cushion': 'strip',
    'concrete': 'strip',
    'rebar': 'strip',
    'formwork': 'strip',
    'xps': 'strip',
    'dampproof': 'strip',
    'groundFloor': 'ground',
    'masonryExt': 'laying',
    'masonryInt': 'laying',
    'lintel': 'belt',
    'ringBeam': 'belt',
    'column': 'belt',
    'beam': 'belt',
    'tieColumn': 'belt',
    'roofSlab': 'slab',
    'floorSlab': 'slab',
    'stair': 'slab',
    'roofIns': 'ins',
    'atticIns': 'ins',
    'doorEntry': 'door',
    'doorOuter': 'door',
    'doorsInt': 'door',
    'wallIns': 'facade',
    'facade': 'facade',
    'floorScreed': 'screed',
  };

  /// A sum as it is written in the rows of a stage.
  String itemMoney(double v) => costCash(v.round(), estimate.currency);

  /// How many, and of what, apart.
  (String, String) countOf(double v, String unit) {
    final text = quoteCount(v, unit);
    final cut = text.lastIndexOf('\u00a0');
    return cut < 0
        ? (text, '')
        : (text.substring(0, cut), text.substring(cut + 1));
  }

  List<StageItem> stageItems(String s) {
    final e = estimate;
    final rough = roughGoods;
    final got = goodsGot;
    final goods = quoteGoods(e, s);
    final names = <String, int>{};
    for (final g in goods) {
      names[g.key] = (names[g.key] ?? 0) + 1;
    }
    final out = <StageItem>[
      for (final g in goods) _good(s, g, rough.contains(g.id), got)
    ];
    for (final l in e.lines) {
      if (l.custom ? s != 'finish' : stageOfLine(l.stage) != s) continue;
      final bought = kitSum(l);
      final rest = l.total - bought;
      if (l.kit.isNotEmpty && rest < 1) continue;
      final whole = l.kit.isEmpty;
      // One of a thing that is paid as a lump is no number to show.
      final lump = l.estimated && l.unit == 'pcs' && l.quantity == 1;
      final (count, unit) =
          whole && !lump ? countOf(l.quantity, l.unit) : ('', '');
      out.add(StageItem(
          id: 'line-${l.key}',
          product: l.key,
          name: l.custom ? l.name ?? '' : lineName(l.key),
          note: whole ? '' : servicesName,
          count: count.isEmpty ? '' : '${l.estimated ? '≈' : ''}$count',
          unit: l.key == 'delivery' ? tripsName : unit,
          amount: rest,
          money: itemMoney(rest),
          group: _byKey[l.key] ?? _byLine[l.key] ?? 'other',
          uses: {l.key},
          onTap: l.custom
              ? () => openCostPage('works:$s')
              : () => editPrice(l, e.currency)));
    }
    return out;
  }

  static String _inRoof(String key, String line) => switch (key) {
        'timber' => 'timber',
        'screw' || 'roofNails' || 'timberBracket' || 'woodProtect' => 'ins',
        _ => _byLine[line] ??
            (line.startsWith('roof') || line == 'parapetWp' || line == 'gutter'
                ? 'cover'
                : 'other'),
      };

  double kitSum(CostLine l) => l.kit.fold(0.0, (s, k) => s + k.amount);

  StageItem _good(
      String s, QuoteGood g, bool rough, Map<MaterialCost, double> got) {
    final uses = <String, double>{};
    for (final c in g.rows) {
      for (final MapEntry(:key, :value) in c.line.lines.entries) {
        uses[key] = (uses[key] ?? 0) + value;
      }
    }
    final top = uses.isEmpty
        ? ''
        : uses.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    final blocks = blocksOf(g);
    final pieces = blocks != null && g.unit == 'm3';
    final (count, unit) =
        pieces ? countOf(blocks, 'pcs') : countOf(g.count, g.unit);
    final l = g.first.line;
    final whole = g.rows.fold(0.0, (v, c) => v + c.line.quantity);
    // Counted in packs, how much is in them all; in pieces, their volume.
    final held = pieces
        ? quoteCount(g.count, g.unit)
        : l.packs != null &&
                !const {'bar', 'piece', 'bag'}.contains(l.pack) &&
                l.unit != 'pcs'
            ? quoteCount(whole.ceilToDouble(), l.unit)
            : '';
    final name = buyName(g.key);
    final inKey = s != 'found' && s != 'walls' && s != 'roof';
    return StageItem(
        id: g.id,
        product: g.key,
        detail: g.detail,
        name: blocks == null
            ? name
            : uses.keys.every((k) => k == 'masonryExt')
                ? tr3('外墙$name', '$name, сыртқы', '$name, наружные',
                    '$name, outside',
                    ky: '$name, сырткы', uz: '$name, tashqi')
                : uses.keys.every((k) => k == 'masonryInt')
                    ? tr3('内墙$name', '$name, ішкі', '$name, внутренние',
                        '$name, inside',
                        ky: '$name, ички', uz: '$name, ichki')
                    : name,
        note: [
          if (g.detail.isNotEmpty) g.detail.replaceAll('×', ' × '),
          if (held.isNotEmpty) held,
        ].join(', '),
        count: '${rough || pieces ? '≈' : ''}$count',
        unit: unit,
        amount: g.total,
        money: g.priced ? itemMoney(g.total) : awaitingQuoteLabel,
        priced: g.priced,
        done: boughtAll(g.group, got),
        group: s == 'roof'
            ? _inRoof(g.key, top)
            : (inKey ? _byKey[g.key] : null) ??
                (top.startsWith('facade') ? 'facade' : null) ??
                _byLine[top] ??
                'other',
        uses: uses.keys.toSet(),
        onTap: () => openGood(s, g.id));
  }
}
