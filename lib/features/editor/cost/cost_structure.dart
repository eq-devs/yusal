import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/column_places.dart';
import 'package:yusal/features/editor/cost/cost_form.dart';
import 'package:yusal/features/editor/cost/masonry_picker.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_gaps.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render2d/structure_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// What carries the house: the system, and the sizes of the project. What is
/// not given is said to be missing; the app works no size out itself.
extension CostStructurePart on HouseEditorState {
  StructureSpec get _spec => history.present.extras.structure;

  String get structureTitle => tr3('结构', 'Құрылымы', 'Конструкция', 'Structure',
      ky: 'Конструкциясы', uz: 'Konstruksiya');

  void _put(Map<String, Object?> patch) =>
      action('SetStructure', {'structure': patch});

  void _group(MemberGroup? was, MemberGroup? next) => _put({
        'members': [
          for (final m in _spec.members)
            if (m.id != was?.id)
              m.toJson()
            else if (next != null)
              next.toJson(),
          if (was == null && next != null) next.toJson(),
        ]
      });

  void _has(String line, bool has) => _put({
        'notNeeded': [
          for (final l in _spec.notNeeded)
            if (l != line) l,
          if (!has) line,
        ]
      });

  /// Why each part of what holds the house up is not counted.
  String gapNames(Map<String, StructureGap> gaps) =>
      [for (final k in gaps.keys) costLineName(k)].join(tr3(
          '、', ', ', ', ', ', ',
          ky: ', ', uz: ', '));

  /// Said wherever the sum is short of what holds the house up.
  Widget structureNotice(Map<String, StructureGap> gaps, {required Key key}) =>
      QuoteNotice(
          key: key,
          icon: YIcons.warning,
          warn: true,
          text: '$noDataName: ${gapNames(gaps)}',
          onTap: () => openCostPage('structure'));

  /// The row that opens the page, with the system it is at.
  Widget structureRow() => factRow(structureTitle, structureSystemName(_spec.system),
      key: const Key('cost-structure'),
      onTap: () => openCostPage('structure'));

  Widget structurePage() {
    final t = Tokens.of(context);
    final spec = _spec;
    // Columns and beams say what they lack in their own rows.
    final gaps = {
      for (final g in estimate.gaps.entries)
        if (g.value == StructureGap.leftOut) g.key: g.value
    };
    final kinds = {
      ...membersOf(spec.system),
      for (final m in spec.members) m.kind,
    };
    final got = memberTakeoff(history.present, derived);
    return costPageList('structure', [
      for (final s in StructureSystem.values)
        QuoteRow(
            key: ValueKey('structure-${s.name}'),
            name: structureSystemName(s),
            note: structureSystemNote(s),
            on: s == spec.system,
            onTap: () {
              if (s != spec.system) _put({'system': s.name});
            }),
      if (gaps.isNotEmpty) ...[
        pageHeading(noDataName),
        ...pageRows([
          for (final g in gaps.entries)
            factRow(costLineName(g.key), structureGapText(g.value),
                key: ValueKey('structure-gap-${g.key}'),
                color: t.warnText,
                onTap: () => _putBack(g.key)),
        ]),
      ],
      for (final k in MemberKind.values)
        if (kinds.contains(k)) ..._members(k, got),
      if (spec.system != StructureSystem.frame) ...[
        const SizedBox(height: 14),
        switchRow(costLineName('ringBeam'),
            !spec.notNeeded.contains('ringBeam'), (v) => _has('ringBeam', v),
            key: const Key('structure-belt')),
      ],
      switchRow(costLineName('lintel'), !spec.notNeeded.contains('lintel'),
          (v) => _has('lintel', v),
          key: const Key('structure-lintel')),
      if (!spec.notNeeded.contains('lintel'))
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: Seg<LintelKind>(
                value: spec.lintels,
                items: [
                  (
                    LintelKind.cast,
                    tr3('现场浇', 'Орнында құю', 'Отлить на месте',
                        'Cast in place',
                        ky: 'Жеринде куюу', uz: 'Joyida quyish')
                  ),
                  (
                    LintelKind.precast,
                    tr3('买预制的', 'Дайынын алу', 'Купить готовые',
                        'Buy ready made',
                        ky: 'Даярын алуу', uz: 'Tayyorini olish')
                  ),
                ],
                onChanged: (v) {
                  if (v != spec.lintels) _put({'lintels': v.name});
                })),
      pageHeading(tr3('混凝土和钢筋', 'Бетон мен арматура', 'Бетон и арматура',
          'Concrete and bars',
          ky: 'Бетон жана арматура', uz: 'Beton va armatura')),
      ...pageRows([
        factRow(
            tr3('墙柱梁的混凝土', 'Баған мен белдеу бетоны',
                'Бетон колонн и поясов', 'Concrete of columns and belts',
                ky: 'Колонна менен белдөө бетону',
                uz: 'Ustun va belbogʻ betoni'),
            spec.concrete.text.isEmpty ? notSaid : spec.concrete.text,
            key: const Key('structure-concrete'),
            onTap: _editConcrete),
        factRow(
            tr3('钢筋一根多长', 'Арматура ұзындығы', 'Длина прутка',
                'Length of a bar',
                ky: 'Арматура узундугу', uz: 'Armatura uzunligi'),
            '${groupDigits(spec.steel.barLength)} $unitMm',
            key: const Key('structure-bar'),
            onTap: () => askSpec(
                tr3('钢筋一根多长', 'Арматура ұзындығы', 'Длина прутка',
                    'Length of a bar',
                    ky: 'Арматура узундугу', uz: 'Armatura uzunligi'),
                spec.steel.barLength,
                unitMm,
                (v) => _put({
                      'steel': {...spec.steel.toJson(), 'barLength': v}
                    }))),
      ]),
      if (spec.system != null) ...[
        const SizedBox(height: 14),
        switchRow(
            tr3('结构师看过了', 'Конструктор тексерді', 'Конструктор проверил',
                'An engineer has checked it',
                ky: 'Конструктор текшерди', uz: 'Konstruktor tekshirdi'),
            spec.approved,
            (v) => _put({'approved': v}),
            key: const Key('structure-approved')),
      ],
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
              tr3('这里只算用料，不能代替结构设计。', 'Мұнда тек материал есептеледі, бұл құрылымдық жобаны алмастырмайды.',
                  'Здесь считаются только материалы. Это не заменяет проект конструктора.',
                  'This only counts materials. It does not replace structural design.',
                  ky: 'Бул жерде материал гана эсептелет. Ал конструкциялык долбоорду алмаштырбайт.',
                  uz: 'Bu yerda faqat material hisoblanadi. U konstruktiv loyiha oʻrnini bosmaydi.'),
              key: const Key('structure-safety'),
              style: TextStyle(fontSize: 13, height: 1.35, color: t.muted))),
    ]);
  }

  void _putBack(String line) => patchCost({
        'skipped': [
          for (final k in history.present.extras.cost.details.skipped)
            if (k != line) k
        ]
      });

  List<Widget> _members(MemberKind k, MemberTakeoff got) {
    final line = memberLines[k]!;
    final has = !_spec.notNeeded.contains(line);
    return [
      const SizedBox(height: 14),
      switchRow(memberName(k), has, (v) => _has(line, v),
          key: ValueKey('structure-has-${k.name}')),
      if (has)
        ...pageRows([
          for (final g in _spec.of(k)) ...[
            factRow(
                '${g.width} × ${g.depth}',
                g.bars == 0
                    ? structureGapText(StructureGap.steel)
                    : '${g.bars} Ø${g.barDia}',
                key: ValueKey('member-${g.id}'),
                color: g.bars == 0 ? Tokens.of(context).warnText : null,
                onTap: () => _editMember(k, g)),
            if (k != MemberKind.beam)
              () {
                final here =
                    got.members.where((m) => m.group.id == g.id).length;
                return factRow(
                    tr3('位置', 'Орны', 'Места', 'Places',
                        ky: 'Орду', uz: 'Joylari'),
                    here == 0
                        ? structureGapText(StructureGap.place)
                        : '$here ${unitName('pcs')}',
                    key: ValueKey('member-at-${g.id}'),
                    color: here == 0 ? Tokens.of(context).warnText : null,
                    onTap: () => _askPlaces(g));
              }(),
          ],
          // The house stands beside the sums on a phone only.
          if (memberLines[k] case final l? when phone && got.of(k).isNotEmpty)
            QuoteRow(
                key: ValueKey('member-show-${k.name}'),
                name: tr3('在 3D 里看', '3D-де көру', 'Показать в 3D', 'Show in 3D',
                    ky: '3Dде көрүү', uz: '3D da koʻrish'),
                value: costQty(
                    got.of(k).fold(0.0, (s, m) => s + m.volume) / 1e9, 'm3'),
                arrow: true,
                onTap: () => openCostPage('line:walls/$l')),
          QuoteRow(
              key: ValueKey('member-add-${k.name}'),
              value: estimate.gaps[line] == StructureGap.size
                  ? structureGapText(StructureGap.size)
                  : '',
              warn: true,
              name: _spec.of(k).isEmpty
                  ? tr3('填图纸上的尺寸', 'Сызбадағы өлшемді енгізу',
                      'Ввести размеры из чертежа', "Enter the drawing's sizes",
                      ky: 'Чиймедеги өлчөмдү киргизүү',
                      uz: 'Chizmadagi oʻlchamni kiritish')
                  : tr3('加一种尺寸', 'Тағы бір өлшем', 'Ещё один размер',
                      'Another size',
                      ky: 'Дагы бир өлчөм', uz: 'Yana bir oʻlcham'),
              more: true,
              onTap: () => _editMember(k, null)),
        ]),
    ];
  }

  Future<void> _editMember(MemberKind k, MemberGroup? was) async {
    final beam = k == MemberKind.beam;
    CostField n(String key, String label, int? now, {bool more = false}) =>
        CostField(key, label,
            initial: now == null || now == 0 ? '' : '$now',
            suffix: key == 'bars' ? unitName('pcs') : unitMm,
            number: true,
            more: more);
    MemberGroup? made(Map<String, String> v) {
      int? of(String key) => parseAmount(v[key] ?? '')?.round();
      final (w, d) = (of('width'), of('depth'));
      if (w == null || d == null) return null;
      final g = (was ??
              MemberGroup(
                  id: [
                    k.name,
                    for (var i = 2; i < 40; i++) '${k.name}$i'
                  ].firstWhere((id) => !_spec.members.any((m) => m.id == id)),
                  kind: k,
                  width: w,
                  depth: d))
          .copyWith(
              width: w,
              depth: d,
              bars: of('bars') ?? 0,
              barDia: of('barDia') ?? 12,
              stirrupDia: of('stirrupDia') ?? 6,
              stirrupStep: of('stirrupStep') ?? 200,
              cover: of('cover') ?? 30,
              over: beam
                  ? BeamOver.values.firstWhere((o) => o.name == v['over'])
                  : null);
      return g.problem == null ? g : null;
    }

    final v = await askCostForm(context,
        title: memberName(k),
        ok: okText,
        remove: was == null
            ? null
            : tr3('删除', 'Жою', 'Удалить', 'Delete', ky: 'Өчүрүү', uz: 'Oʻchirish'),
        problem: (v) => made(v) == null
            ? tr3('按图纸填宽和高，单位毫米', 'Ені мен биіктігін мм-мен енгізіңіз',
                'Введите ширину и высоту в мм', 'Enter the width and height in mm',
                ky: 'Туурасын жана бийиктигин мм менен киргизиңиз',
                uz: 'Eni va balandligini mm da kiriting')
            : null,
        fields: [
          n('width', tr3('宽', 'Ені', 'Ширина', 'Width', ky: 'Туурасы', uz: 'Eni'),
              was?.width),
          n(
              'depth',
              beam
                  ? tr3('高', 'Биіктігі', 'Высота', 'Height',
                      ky: 'Бийиктиги', uz: 'Balandligi')
                  : tr3('另一边', 'Екінші қыры', 'Вторая сторона', 'Other side',
                      ky: 'Экинчи кыры', uz: 'Ikkinchi tomoni'),
              was?.depth),
          if (beam)
            CostField(
                'over',
                tr3('在哪些墙上', 'Қай қабырғада', 'Над какими стенами',
                    'Over which walls',
                    ky: 'Кайсы дубалда', uz: 'Qaysi devorlarda'),
                initial: (was?.over ?? BeamOver.bearing).name,
                choices: [
                  (
                    BeamOver.bearing.name,
                    tr3('外墙和承重内墙', 'Сыртқы және көтергіш ішкі',
                        'Наружные и несущие внутренние',
                        'Outside and bearing inner',
                        ky: 'Сырткы жана көтөрүүчү ички',
                        uz: 'Tashqi va yuk koʻtaruvchi ichki')
                  ),
                  (
                    BeamOver.outside.name,
                    tr3('只有外墙', 'Тек сыртқы', 'Только наружные',
                        'Outside only',
                        ky: 'Сырткы гана', uz: 'Faqat tashqi')
                  ),
                ]),
          n(
              'bars',
              tr3('主筋几根', 'Негізгі арматура саны', 'Продольных стержней',
                  'Main bars',
                  ky: 'Негизги арматура саны', uz: 'Asosiy sterjenlar soni'),
              was?.bars),
          n('barDia',
              tr3('主筋直径', 'Негізгі арматура Ø', 'Диаметр продольных',
                  'Main bar diameter',
                  ky: 'Негизги арматура Ø', uz: 'Asosiy sterjen Ø'),
              was?.barDia ?? 12),
          n('stirrupDia',
              tr3('箍筋直径', 'Қамыт Ø', 'Диаметр хомутов', 'Stirrup diameter',
                  ky: 'Камыт Ø', uz: 'Xomut Ø'),
              was?.stirrupDia ?? 6),
          n('stirrupStep',
              tr3('箍筋间距', 'Қамыт қадамы', 'Шаг хомутов', 'Stirrup spacing',
                  ky: 'Камыт кадамы', uz: 'Xomut qadami'),
              was?.stirrupStep ?? 200),
          n('cover',
              tr3('保护层', 'Қорғаныш қабаты', 'Защитный слой', 'Concrete cover',
                  ky: 'Коргоочу катмар', uz: 'Himoya qatlami'),
              was?.cover ?? 30,
              more: true),
        ]);
    if (v == null || !mounted) return;
    if (v.containsKey('remove')) return _group(was, null);
    final next = made(v);
    if (next == null) return;
    _group(was, next);
    // A column nobody has placed is asked for at once.
    if (!beam && next.at.isEmpty) await _askPlaces(next);
  }

  Future<void> _askPlaces(MemberGroup g) async {
    final base = derived.floors.first.base;
    final taken = {
      for (final m in _spec.of(g.kind))
        if (m.id != g.id) ...m.at
    };
    final at = await askColumnPlaces(context,
        title: '${memberName(g.kind)} ${g.width} × ${g.depth}',
        walls: base.wallRects,
        places: [
          for (final p in columnPlaces(history.present, derived, 0))
            if (!taken.contains(p.place)) p
        ],
        now: g.at.toSet(),
        ok: okText);
    if (at == null || !mounted) return;
    _group(g, g.copyWith(at: at.toList()));
  }

  Future<void> _editConcrete() async {
    final now = _spec.concrete;
    final title = tr3('混凝土', 'Бетон', 'Бетон', 'Concrete',
        ky: 'Бетон', uz: 'Beton');
    final v = await askCostForm(context, title: title, ok: okText,
        problem: (v) {
          final wrong = [
            for (final e in v.entries)
              if (e.value.trim().isNotEmpty &&
                  !ConcreteSpec.fits(e.key, e.value.trim().toUpperCase()))
                e.value.trim()
          ];
          return wrong.isEmpty
              ? null
              : tr3('看不懂：${wrong.join(', ')}', 'Түсініксіз: ${wrong.join(', ')}',
                  'Не понятно: ${wrong.join(', ')}',
                  'Not understood: ${wrong.join(', ')}',
                  ky: 'Түшүнүксүз: ${wrong.join(', ')}',
                  uz: 'Tushunarsiz: ${wrong.join(', ')}');
        },
        fields: [
          CostField(
              'strength',
              tr3('强度等级，如 B25', 'Беріктік класы, мысалы B25',
                  'Класс прочности, например B25', 'Strength class, such as B25',
                  ky: 'Бекемдик классы, мисалы B25',
                  uz: 'Mustahkamlik sinfi, masalan B25'),
              initial: now.strength),
          CostField(
              'mark',
              tr3('标号，如 M350', 'Маркасы, мысалы M350', 'Марка, например M350',
                  'Mark, such as M350',
                  ky: 'Маркасы, мисалы M350', uz: 'Markasi, masalan M350'),
              initial: now.mark),
          CostField(
              'slump',
              tr3('坍落度，如 P4', 'Қозғалғыштығы, мысалы P4',
                  'Подвижность, например P4', 'Slump, such as P4',
                  ky: 'Кыймылдуулугу, мисалы P4',
                  uz: 'Harakatchanligi, masalan P4'),
              initial: now.slump,
              more: true),
          CostField(
              'frost',
              tr3('抗冻，如 F150', 'Аязға төзімділігі, мысалы F150',
                  'Морозостойкость, например F150',
                  'Frost resistance, such as F150',
                  ky: 'Суукка чыдамдуулугу, мисалы F150',
                  uz: 'Sovuqqa chidamliligi, masalan F150'),
              initial: now.frost,
              more: true),
          CostField(
              'water',
              tr3('抗渗，如 W6', 'Су өткізбеуі, мысалы W6',
                  'Водонепроницаемость, например W6',
                  'Watertightness, such as W6',
                  ky: 'Суу өткөрбөшү, мисалы W6',
                  uz: 'Suv oʻtkazmasligi, masalan W6'),
              initial: now.water,
              more: true),
        ]);
    if (v == null) return;
    _put({
      'concrete': {
        for (final e in v.entries)
          if (e.value.trim().isNotEmpty) e.key: e.value.trim().toUpperCase(),
        if (now.density > 0) 'density': now.density,
      }
    });
  }

  // -------------------------------------------------- what walls are laid from

  /// Whether what is laid from [u] can be priced at all.
  bool masonryPriced(MasonryUnit u) => unitPriced(
      u, estimate.currency, history.present.extras.cost, priceBook);

  /// Asks what all the outside walls, or the [inner] ones, are laid from.
  Future<void> pickHouseMasonry({required bool inner}) async {
    final spec = history.present.extras.cost;
    final now = inner ? spec.innerUnit : spec.outerUnit;
    final got = await pickMasonry(context,
        title: costPartName(inner ? 'innerWalls' : 'outerWalls'),
        now: now,
        size: spec.details.block(now),
        priced: masonryPriced);
    if (got == null || !mounted) return;
    final was = spec.details.block(got.unit);
    final size = _sized(was, got.size);
    if (got.unit == now && size == null) return;
    beginUndoGroup();
    if (size != null) {
      patchCost({
        'blocks': {got.unit.name: size.toJson()}
      });
    }
    if (got.unit != now) {
      action('SetCost', {inner ? 'innerUnit' : 'outerUnit': got.unit});
    }
    endUndoGroup();
  }

  /// [was] in another size, all else a person wrote about it kept; null when
  /// the size is the one it has.
  BlockSpec? _sized(BlockSpec was, BlockSpec s) => was.length == s.length &&
          was.height == s.height &&
          was.width == s.width
      ? null
      : BlockSpec.fromJson({
          ...was.toJson(),
          'length': s.length,
          'width': s.width,
          'height': s.height,
        }, '', JsonReader((_, __, ___) {}), was);

  String houseMasonryTitle({required bool inner}) => inner
      ? tr3('内墙用什么砌', 'Ішкі қабырға неден қаланады',
          'Из чего внутренние стены', 'Inner walls are built of',
          ky: 'Ички дубал эмнеден тургузулат',
          uz: 'Ichki devor nimadan teriladi')
      : tr3('外墙用什么砌', 'Сыртқы қабырға неден қаланады',
          'Из чего наружные стены', 'Outer walls are built of',
          ky: 'Сырткы дубал эмнеден тургузулат',
          uz: 'Tashqi devor nimadan teriladi');

  String houseMasonryNow({required bool inner}) {
    final spec = history.present.extras.cost;
    final u = inner ? spec.innerUnit : spec.outerUnit;
    return '${masonryUnitName(u)}, ${sizeText(spec.details.block(u))}';
  }

  Widget houseMasonryRow({required bool inner}) => factRow(
      houseMasonryTitle(inner: inner), houseMasonryNow(inner: inner),
      key: Key('house-masonry-${inner ? 'inner' : 'outer'}'),
      onTap: () => pickHouseMasonry(inner: inner));

  /// What this one wall is laid from, apart from the rest.
  List<Widget> wallMasonryRows(HouseWall w) {
    final spec = history.present.extras.cost;
    final mine = spec.wallProduct(wallId(w.ref), outside: !w.inner);
    return pageRows([
      factRow(
          tr3('这面墙用什么砌', 'Бұл қабырға неден', 'Из чего эта стена',
              'This wall is laid from',
              ky: 'Бул дубал эмнеден', uz: 'Bu devor nimadan'),
          '${masonryUnitName(mine.unit)}, ${sizeText(mine.block)}',
          key: const Key('wall-masonry'),
          onTap: () => _pickWall(w)),
      if (mine.own)
        factRow(
            tr3('和其他墙一样', 'Басқа қабырғалардай ету', 'Как у остальных стен',
                'Same as the other walls',
                ky: 'Башка дубалдардай', uz: 'Boshqa devorlardek'),
            '',
            key: const Key('wall-masonry-reset'),
            onTap: () => patchCost({
                  'walls': {for (final r in w.refs) wallId(r): null}
                })),
    ]);
  }

  Future<void> _pickWall(HouseWall w) async {
    final spec = history.present.extras.cost;
    final mine = spec.wallProduct(wallId(w.ref), outside: !w.inner);
    final got = await pickMasonry(context,
        title: wallName(w),
        now: mine.unit,
        size: mine.block,
        priced: masonryPriced);
    if (got == null || !mounted) return;
    final all = spec.details.block(got.unit);
    final size = _sized(all, got.size);
    final usual = got.unit == (w.inner ? spec.innerUnit : spec.outerUnit) &&
        size == null;
    patchCost({
      'walls': {
        for (final r in w.refs)
          wallId(r): usual
              ? null
              : WallProduct(got.unit, size).toJson()
      }
    });
  }
}
