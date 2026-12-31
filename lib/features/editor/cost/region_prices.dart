import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/service/settings/settings.dart';

/// How many prices of [book] the estimate [e] is worked out from: the
/// region's [local] own, and the others its list holds ([listed]), which
/// are the whole country's or not marked as either.
({int local, int listed}) regionPricesUsed(CostEstimate e, PriceBook book) {
  final used = Set<PriceQuote>.identity();
  void price(PriceSource source, PriceQuote? quote) {
    if (source == PriceSource.region && quote != null) used.add(quote);
  }

  for (final l in e.lines) {
    if (l.kit.isEmpty) {
      price(l.source, l.quote);
    } else {
      for (final p in l.kit) {
        price(p.product.source, p.product.quote);
      }
    }
    if (!l.ownLabour && e.lineLabour(l) > 0) {
      final rate = book.labour[l.key] ??
          (l.key == 'finishTileArea' ? book.labour['finishArea'] : null);
      if (rate != null) used.add(rate);
    }
  }
  final local = used.where((q) => q.regional).length;
  return (local: local, listed: used.length - local);
}

/// What choosing [region] did to the prices, in one sentence. [book] is
/// null when its list could not be read.
String regionPricesNote(String region, PriceBook? book, CostEstimate e) {
  final city = priceRegionName(region);
  if (book == null) {
    return tr3(
        '$city：没取到价格，先用示例价',
        '$city: баға жүктелмеді, әзірге үлгі баға',
        '$city: цены не загрузились, пока примерные',
        "$city: prices didn't load, using examples for now",
        ky: '$city: баалар жүктөлгөн жок, азырынча үлгү баа',
        uz: '$city: narxlar yuklanmadi, hozircha namuna narx');
  }
  final (:local, :listed) = regionPricesUsed(e, book);
  if (local == 0 && listed == 0) {
    return tr3(
        '$city：还没有本地价，先用示例价',
        '$city: жергілікті баға әзірге жоқ, үлгі баға алынды',
        '$city: местных цен пока нет, взяты примерные',
        '$city: no local prices yet, using examples',
        ky: '$city: жергиликтүү баа азырынча жок, үлгү баа алынды',
        uz: '$city: mahalliy narx hozircha yoʻq, namuna narx olindi');
  }
  // Own prices are neither: then only what the region gave is said.
  final rest = e.coverage(PriceSource.example) == 0 ||
          e.coverage(PriceSource.own) > 0
      ? ''
      : local > 0 && listed > 0
          ? tr3('，其余是全国价或示例价', ', қалғаны ел бойынша не үлгі баға',
              ', остальные по стране или примерные',
              ', the rest are national or example prices',
              ky: ', калганы өлкө боюнча же үлгү баа',
              uz: ', qolgani mamlakat boʻyicha yoki namuna narx')
          : tr3('，其余是示例价', ', қалғаны үлгі баға', ', остальные примерные',
              ', the rest are examples',
              ky: ', калганы үлгү баа', uz: ', qolgani namuna narx');
  // Lists that do not mark whose a price is are not called local.
  return local > 0
      ? tr3(
          '$city：已用 $local 种本地价$rest',
          '$city: $local жергілікті баға алынды$rest',
          '$city: местных цен взято: $local$rest',
          '$city: $local local ${local == 1 ? 'price' : 'prices'} used$rest',
          ky: '$city: $local жергиликтүү баа алынды$rest',
          uz: '$city: $local ta mahalliy narx olindi$rest')
      : tr3(
          '$city：价目表用上了 $listed 种价格$rest',
          '$city: тізімінен $listed баға алынды$rest',
          '$city: из списка взято цен: $listed$rest',
          '$city: $listed ${listed == 1 ? 'price' : 'prices'} used from its list$rest',
          ky: '$city: тизмесинен $listed баа алынды$rest',
          uz: '$city: roʻyxatidan $listed ta narx olindi$rest');
}
