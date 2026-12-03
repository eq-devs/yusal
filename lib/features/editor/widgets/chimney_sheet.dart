part of '../page.dart';

/// Chimneys with the stove or fireplace at their feet: a row on the house
/// card that opens a sheet to add, move and change them.
extension _ChimneySheet on _HouseEditorState {
  String get chimneyTitle =>
      tr3('烟囱和炉子', 'Мұржа мен пеш', 'Дымоход и печь', 'Chimney and stove',
          ky: 'Мор жана меш', uz: 'Moʻri va pech');

  Kv chimneyKv() =>
      Kv('${history.present.extras.chimneys.length}', chimneyTitle,
          onTap: chooseChimneys);

  /// A new chimney goes by the boiler on the ground floor when there is
  /// one without a chimney yet, else in the middle of the house.
  Map<String, dynamic> newChimney() {
    final doc = history.present;
    final boiler = doc.extras.furniture
        .where((f) =>
            f.kind == FurnitureKind.boiler && f.floorId == doc.floors.first.id)
        .firstOrNull;
    if (boiler == null || doc.extras.chimneys.isNotEmpty) return {};
    // Against the boiler's back, kept inside the house.
    final x = (boiler.x + boiler.width / 2)
        .round()
        .clamp(300, doc.footprint.width - 300);
    final y = (boiler.top + 300).clamp(300, doc.footprint.depth - 300);
    return {'x': x, 'y': y};
  }

  Future<void> chooseChimneys() async {
    await showMotionSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, setSheet) {
              final t = Tokens.of(context);
              final doc = history.present;
              void run(String kind, Map<String, dynamic> args) {
                action(kind, args);
                setSheet(() {});
              }

              Future<void> move(
                  Chimney c, String field, String title, int value) async {
                final v = await askMm(title, value);
                if (v != null) {
                  run('UpdateChimney', {'chimneyId': c.id, field: v});
                }
              }

              Widget item(Chimney c) {
                final top = chimneyTop(doc, c.x.toDouble(), c.y.toDouble());
                return Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: softFill(t),
                        borderRadius: BorderRadius.circular(14)),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${chimneyKindName(c.kind)} · ${stoveKindName(c.stove)}',
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          KvGrid([
                            Kv(
                                chimneyKindName(c.kind),
                                tr3(
                                    '烟囱材料 (点此换)',
                                    'Мұржа (ауыстыру)',
                                    'Дымоход (сменить)',
                                    'Chimney (tap to change)',
                                    ky: 'Мор (алмаштыруу)',
                                    uz: 'Moʻri (almashtirish)'),
                                onTap: () => run('UpdateChimney', {
                                      'chimneyId': c.id,
                                      'kind': c.kind == ChimneyKind.brick
                                          ? ChimneyKind.steel
                                          : ChimneyKind.brick,
                                    })),
                            Kv(
                                stoveKindName(c.stove),
                                tr3(
                                    '底下烧什么 (点此换)',
                                    'Астында (ауыстыру)',
                                    'Внизу (сменить)',
                                    'At its foot (tap to change)',
                                    ky: 'Астында (алмаштыруу)',
                                    uz: 'Ostida (almashtirish)'),
                                onTap: () => run('UpdateChimney', {
                                      'chimneyId': c.id,
                                      'stove': StoveKind.values[
                                          (c.stove.index + 1) %
                                              StoveKind.values.length],
                                    })),
                            Kv(
                                dec((top / 1000).toStringAsFixed(1)),
                                tr3(
                                    '顶高 m (按屋脊算)',
                                    'Биіктігі, м (шатыр қыры бойынша)',
                                    'Высота, м (по коньку)',
                                    'Top, m (from the ridge)',
                                    ky: 'Бийиктиги, м (чатыр кыры боюнча)',
                                    uz: 'Balandligi, m (tom qirrasi boʻyicha)')),
                            Kv(
                                '${c.x}',
                                tr3('位置 X mm', 'Орны X, мм', 'Положение X, мм',
                                    'Position X, mm',
                                    ky: 'Орду X, мм', uz: 'Oʻrni X, mm'),
                                onTap: () => move(c, 'x', 'X mm', c.x)),
                            Kv(
                                '${c.y}',
                                tr3('位置 Y mm', 'Орны Y, мм', 'Положение Y, мм',
                                    'Position Y, mm',
                                    ky: 'Орду Y, мм', uz: 'Oʻrni Y, mm'),
                                onTap: () => move(c, 'y', 'Y mm', c.y)),
                          ]),
                          const SizedBox(height: 8),
                          Btn(
                              label: tr3('删除', 'Жою', 'Удалить', 'Remove',
                                  ky: 'Өчүрүү', uz: 'Oʻchirish'),
                              icon: YIcons.delete,
                              onPressed: () =>
                                  run('DeleteChimney', {'chimneyId': c.id})),
                        ]));
              }

              return SafeArea(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(chimneyTitle,
                                style: const TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(
                                tr3(
                                    '烟囱从一层穿过每层楼板和屋面，高度按屋脊自动算：离屋脊 1.5 m 内高出屋脊 0.5 m，3 m 内不低于屋脊。X 从左墙外皮量，Y 从正面外皮量。',
                                    'Мұржа бірінші қабаттан барлық жабын мен шатыр арқылы өтеді, биіктігі шатыр қырына қарай есептеледі: қырдан 1,5 м ішінде қырдан 0,5 м жоғары, 3 м ішінде қырдан төмен емес. X сол қабырғадан, Y алдыңғы қабырғадан өлшенеді.',
                                    'Дымоход идёт с первого этажа через все перекрытия и крышу; высота считается по коньку: в пределах 1,5 м от конька — на 0,5 м выше него, в пределах 3 м — не ниже конька. X от левой стены, Y от фасада.',
                                    'The chimney rises from the ground floor through every floor and the roof; its height follows the ridge: within 1.5 m of it, 0.5 m above it; within 3 m, no lower than it. X is from the left wall, Y from the front.',
                                    ky: 'Мор биринчи кабаттан бардык жабуулар жана чатыр аркылуу өтөт; бийиктиги чатыр кырына карап эсептелет: кырдан 1,5 м ичинде кырдан 0,5 м жогору, 3 м ичинде кырдан төмөн эмес. X сол дубалдан, Y алдыңкы дубалдан.',
                                    uz: 'Moʻri birinchi qavatdan barcha yopmalar va tom orqali chiqadi; balandligi tom qirrasiga qarab hisoblanadi: qirradan 1,5 m ichida undan 0,5 m baland, 3 m ichida undan past emas. X chap devordan, Y old devordan.'),
                                style: TextStyle(fontSize: 13, color: t.muted)),
                            for (final c in doc.extras.chimneys) item(c),
                            const SizedBox(height: 16),
                            Btn(
                                label: tr3('加烟囱', 'Мұржа қосу',
                                    'Добавить дымоход', 'Add a chimney',
                                    ky: 'Мор кошуу', uz: 'Moʻri qoʻshish'),
                                icon: YIcons.add,
                                onPressed: () =>
                                    run('AddChimney', newChimney())),
                          ])));
            }));
  }
}
