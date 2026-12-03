part of '../page.dart';

/// The look of the house from outside: the facade finish and the roof
/// covering, each with a colour. Every material shows what it adds to or
/// takes off the budget, so the choice is made with the price in view.
extension _ExteriorPicker on _HouseEditorState {
  /// Short name of the current look, for the chips that open the sheet.
  String get exteriorLabel {
    final e = history.present.extras.exterior;
    return history.present.roof.pitched
        ? '${facadeFinishName(e.facade)} · ${roofCoveringName(e.roof)}'
        : facadeFinishName(e.facade);
  }

  /// What the budget total becomes with [exterior], less what it is now.
  Map<Object, int> exteriorDeltas() {
    final doc = history.present;
    final now = estimate;
    int with_(ExteriorSpec e) {
      final next = HouseDocument(
          meta: doc.meta,
          mainEntranceOpeningId: doc.mainEntranceOpeningId,
          defaults: doc.defaults,
          footprint: doc.footprint,
          axes: doc.axes,
          floors: doc.floors,
          roof: doc.roof,
          extras: doc.extras.copyWith(exterior: e));
      return (estimateCost(next, derived,
                      currency: now.currency, book: priceBook)
                  .total -
              now.total)
          .round();
    }

    final e = doc.extras.exterior;
    return {
      for (final f in FacadeFinish.values)
        f: f == e.facade ? 0 : with_(e.copyWith(facade: f)),
      if (doc.roof.pitched)
        for (final c in RoofCovering.values)
          c: c == e.roof ? 0 : with_(e.copyWith(roof: c)),
    };
  }

  Future<void> chooseExterior() async {
    await showMotionSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, setSheet) {
              final t = Tokens.of(context);
              final doc = history.present;
              final e = doc.extras.exterior;
              final deltas = exteriorDeltas();
              final symbol = currencySymbol(estimate.currency);
              void set(Map<String, dynamic> args) {
                action('SetExterior', args);
                setSheet(() {});
              }

              String delta(Object option, bool selected) {
                if (selected) {
                  return tr3('当前', 'Қазіргі', 'Сейчас', 'Current',
                      ky: 'Азыркы', uz: 'Hozirgi');
                }
                final d = deltas[option] ?? 0;
                if (d == 0) return '±0 $symbol';
                return '${d > 0 ? '+' : '−'}${groupDigits(d.abs())} $symbol';
              }

              Widget heading(String text) => Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
                  child: Text(text,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)));

              Widget material<T>(T value, T current, String name, int colour,
                  Map<String, dynamic> args) {
                final selected = value == current;
                return Semantics(
                    button: true,
                    selected: selected,
                    child: InkWell(
                        key: ValueKey('exterior-$value'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: selected ? null : () => set(args),
                        child: Container(
                            width: 104,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                                color: softFill(t),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                    color:
                                        selected ? t.ink : Colors.transparent,
                                    width: 1.5)),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                            color: Color(0xff000000 | colour),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(color: t.line))),
                                    const Spacer(),
                                    // Selection is a ring and a tick, not
                                    // colour alone.
                                    if (selected)
                                      Icon(YIcons.check,
                                          size: 16, color: t.ink),
                                  ]),
                                  const SizedBox(height: 8),
                                  Text(name,
                                      maxLines: 2,
                                      style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(delta(value as Object, selected),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: !selected &&
                                                  (deltas[value] ?? 0) < 0
                                              ? t.ok
                                              : t.muted)),
                                ]))));
              }

              Widget swatches(
                  List<int> palette, int? current, int own, String key) {
                Widget swatch(int? value) {
                  final selected = value == current;
                  final c = Color(0xff000000 | (value ?? own));
                  final light = c.computeLuminance() > 0.5;
                  return Semantics(
                      button: true,
                      selected: selected,
                      label: value == null
                          ? tr3('材料原色', 'Материалдың өз түсі', 'Цвет материала',
                              "Material's own colour",
                              ky: 'Материалдын өз түсү',
                              uz: 'Materialning oʻz rangi')
                          : '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}',
                      child: InkResponse(
                          key: ValueKey('$key-${value ?? 'own'}'),
                          radius: 24,
                          onTap: selected ? null : () => set({key: value}),
                          child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: selected ? t.ink : t.line,
                                      width: selected ? 2.5 : 1)),
                              child: selected
                                  ? Icon(YIcons.check,
                                      size: 18,
                                      color: light
                                          ? const Color(0xff1B1F22)
                                          : Colors.white)
                                  : value == null
                                      ? Center(
                                          child: Text('A',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  color: light
                                                      ? const Color(0xff1B1F22)
                                                      : Colors.white)))
                                      : null)));
                }

                return Wrap(spacing: 8, runSpacing: 8, children: [
                  swatch(null),
                  for (final v in palette)
                    if (v != own) swatch(v),
                ]);
              }

              return SafeArea(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                tr3(
                                    '外观和材料',
                                    'Сыртқы көрінісі мен материалы',
                                    'Внешний вид и материалы',
                                    'Exterior and materials',
                                    ky: 'Сырткы көрүнүшү жана материалдары',
                                    uz: 'Tashqi koʻrinish va materiallar'),
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(
                                tr3(
                                    '每种材料下面是预算会多花或省下多少（含人工）。',
                                    'Әр материалдың астында смета қанша өзгеретіні көрсетілген (жұмыспен).',
                                    'Под каждым материалом — насколько изменится смета (с работой).',
                                    'Under each material is how much the budget changes, labour included.',
                                    ky: 'Ар бир материалдын астында смета канчага өзгөрөрү көрсөтүлгөн (жумуш менен).',
                                    uz: 'Har bir material ostida smeta qanchaga oʻzgarishi koʻrsatilgan (ish haqi bilan).'),
                                style: TextStyle(fontSize: 13, color: t.muted)),
                            heading(tr3('外墙', 'Қасбет', 'Фасад', 'Facade',
                                ky: 'Фасад', uz: 'Fasad')),
                            SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(children: [
                                  for (final f in FacadeFinish.values)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: material(
                                            f,
                                            e.facade,
                                            facadeFinishName(f),
                                            facadeColors[f]!, {
                                          'facade': f,
                                          'facadeColor': null
                                        })),
                                ])),
                            const SizedBox(height: 12),
                            swatches(facadePalette, e.facadeColor,
                                facadeColors[e.facade]!, 'facadeColor'),
                            heading(tr3(
                                '屋面', 'Шатыр жабыны', 'Кровля', 'Roof covering',
                                ky: 'Чатыр жабуусу', uz: 'Tom qoplamasi')),
                            if (!doc.roof.pitched)
                              Text(
                                  tr3(
                                      '平屋顶用防水卷材。换成坡屋顶后可以选屋面材料和颜色。',
                                      'Тегіс шатыр орама гидрооқшаумен жабылады. Беткейлі шатырға ауыстырсаңыз, жабын мен түсін таңдай аласыз.',
                                      'Плоская крыша покрывается рулонной гидроизоляцией. Со скатной крышей можно выбрать покрытие и цвет.',
                                      'A flat roof is covered with a membrane. With a pitched roof you can pick the covering and its colour.',
                                      ky:
                                          'Жалпак чатыр түрмөк гидроизоляция менен жабылат. Капталдуу чатырда жабууну жана түсүн тандай аласыз.',
                                      uz:
                                          'Tekis tom oʻrama gidroizolyatsiya bilan yopiladi. Nishabli tomda qoplama va rangini tanlash mumkin.'),
                                  style:
                                      TextStyle(fontSize: 13, color: t.muted))
                            else ...[
                              SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(children: [
                                    for (final c in RoofCovering.values)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(right: 8),
                                          child: material(
                                              c,
                                              e.roof,
                                              roofCoveringName(c),
                                              roofColors[c]!,
                                              {'roof': c, 'roofColor': null})),
                                  ])),
                              const SizedBox(height: 12),
                              swatches(roofPalette, e.roofColor,
                                  roofColors[e.roof]!, 'roofColor'),
                            ],
                          ])));
            }));
    // Show the outside that was just dressed.
    if (!sceneSettings.roof && history.present.roof.pitched) {
      update(() => sceneSettings = sceneSettings.copyWith(roof: true));
    }
  }
}
