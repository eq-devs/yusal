import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/util/cost_workbook.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/settings/settings.dart';

/// The cost as an Excel workbook, for whom it is made.
extension CostExportPart on HouseEditorState {
  String paperName(CostPaper p) => switch (p) {
        CostPaper.owner => tr3('给自己：价格和付款都在', 'Өзіме: баға мен төлем бар',
            'Себе: с ценами и оплатой', 'For me: prices and payments',
            ky: 'Өзүмө: баа жана төлөм бар',
            uz: 'Oʻzimga: narx va toʻlov bilan'),
        CostPaper.inquiry => tr3(
            '给卖家：只有数量，等他填价',
            'Сатушыға: тек мөлшері, бағасын жазады',
            'Продавцу: только количество, цену впишет он',
            'For a shop: quantities, prices left blank',
            ky: 'Сатуучуга: саны гана, баасын жазат',
            uz: 'Sotuvchiga: faqat miqdor, narxini yozadi'),
        CostPaper.crew => tr3(
            '给施工队：材料、下料和工期，没有价格',
            'Құрылысшыға: материал, кесу, мерзім, бағасыз',
            'Бригаде: материалы, раскрой и сроки, без цен',
            'For the crew: materials, cutting and dates, no prices',
            ky: 'Куруучуга: материал, кесүү, мөөнөт, баасыз',
            uz: 'Brigadaga: material, kesish, muddat, narxsiz'),
      };

  Future<void> exportWorkbook() async {
    final paper = await showMotionSheet<CostPaper>(
        context: context,
        builder: (context) => SafeArea(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  sheetTitle(tr3('造价 Excel', 'Смета Excel', 'Смета в Excel',
                      'Cost as Excel',
                      ky: 'Смета Excel', uz: 'Smeta Excel')),
                  for (final p in CostPaper.values)
                    ListTile(
                        key: ValueKey('excel-${p.name}'),
                        contentPadding: tilePad,
                        title: Text(paperName(p)),
                        trailing: Icon(YIcons.chevronRight,
                            size: 18, color: Tokens.of(context).muted),
                        onTap: () => Navigator.pop(context, p)),
                  const SizedBox(height: 8),
                ])));
    if (paper == null || !mounted) return;
    try {
      final bytes = buildCostWorkbook(
          WorkbookInput(
              doc: history.present,
              derived: derived,
              split: costParts(),
              date: formatDay(DateTime.now()),
              sourceName: costSourceName,
              eventName: siteKindName),
          paper);
      final what = switch (paper) {
        CostPaper.owner =>
          tr3('造价', 'смета', 'смета', 'cost', ky: 'смета', uz: 'smeta'),
        CostPaper.inquiry => tr3(
            '询价单', 'баға сұрау', 'запрос цен', 'price request',
            ky: 'баа суроо', uz: 'narx soʻrovi'),
        CostPaper.crew => tr3('施工单', 'жұмыс тізімі', 'для бригады', 'crew list',
            ky: 'жумуш тизмеси', uz: 'ish roʻyxati'),
      };
      await sendFile(
          bytes,
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          '${exportBaseName(history.present.meta.name)} $what.xlsx');
    } on Exception catch (e, s) {
      FirebaseSetup.report(e, s, where: 'cost.export');
      if (mounted) {
        notify(tr3('暂时无法导出', 'Қазір шығару мүмкін емес',
            'Сейчас не удаётся экспортировать', "Can't export right now",
            ky: 'Азыр чыгаруу мүмкүн эмес',
            uz: 'Hozir eksport qilib boʻlmaydi'));
      }
    }
  }
}
