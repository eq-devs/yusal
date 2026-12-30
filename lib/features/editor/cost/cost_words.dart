import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';

/// How the cost pages write a sum, a quantity, a material and where its
/// price came from.
extension CostWordsPart on HouseEditorState {
  /// An amount to read at a glance: millions as millions.
  String costShort(num v, Currency c) =>
      '${currencySymbol(c)} ${v < 1e6 ? groupDigits(v) : isKk ? '${dec((v / 1e6).toStringAsFixed(1))} млн' : isUz ? '${dec((v / 1e6).toStringAsFixed(1))} mln' : isEn ? '${(v / 1e6).toStringAsFixed(1)}M' : wan(v)}';

  /// A sum in full, never broken over two lines inside its figures.
  String costCash(num v, Currency c) =>
      '${currencySymbol(c)} ${groupDigits(v)}'.replaceAll(' ', '\u00a0');

  String costSourceName(PriceSource s, {bool recipe = false}) => recipe
      ? tr3('按材料价推算', 'материал бағасынан', 'по ценам материалов',
          'worked out from material prices',
          ky: 'материал баасынан', uz: 'material narxidan')
      : switch (s) {
          PriceSource.own => tr3(
              '你的报价', 'сіздің бағаңыз', 'ваша цена', 'your price',
              ky: 'сиздин баа', uz: 'sizning narxingiz'),
          PriceSource.region => tr3(
              '地区价', 'аймақ бағасы', 'цена региона', 'regional price',
              ky: 'аймак баасы', uz: 'hudud narxi'),
          PriceSource.example => tr3(
              '示例价', 'үлгі баға', 'примерная цена', 'example price',
              ky: 'үлгү баа', uz: 'namuna narx'),
        };

  String costMaterialName(String key) => switch (key) {
        'mortar' => tr3('砂浆 (水泥和砂)', 'Ерітінді (цемент пен құм)',
            'Раствор (цемент и песок)', 'Mortar (cement and sand)',
            ky: 'Эритме (цемент жана кум)', uz: 'Qorishma (sement va qum)'),
        'other' => tr3(
            '其他材料', 'Басқа материалдар', 'Прочие материалы', 'Other materials',
            ky: 'Башка материалдар', uz: 'Boshqa materiallar'),
        _ => buyName(key),
      };

  String costQty(double v, String unit) {
    final text =
        v >= 100 ? groupDigits(v) : dec(v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text ${unitName(unit)}';
  }

  String get awaitingQuoteLabel =>
      tr3('待报价', 'баға күтілуде', 'ждёт цены', 'awaiting quote',
          ky: 'баа күтүлүүдө', uz: 'narx kutilmoqda');
}
