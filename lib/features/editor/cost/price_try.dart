import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/stage_drawings.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/plan_compare.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// One thing of the house set beside another way of building it: what the
/// house would come to, in plain words first and in figures for those who
/// want them, before it is tried.
extension PriceTryPart on HouseEditorState {
  /// The footing's sizes that can be tried, mm.
  static const footingStep = 50;
  static const footingSizes = {'width': (200, 1200), 'height': (300, 1500)};

  String get footingName => tr3('基础尺寸', 'Іргетас өлшемі', 'Размер фундамента',
      'Footing size', ky: 'Пайдубал өлчөмү', uz: 'Poydevor oʻlchami');

  /// Said wherever another size of the footing is priced.
  String get footingCaution => tr3('基础够不够大，要看地基土和荷载，由结构师定。这里只算钱。',
      'Іргетас өлшемі топыраққа және жүктемеге байланысты: оны конструктор шешеді. Мұнда тек бағасы есептеледі.',
      'Размер фундамента зависит от грунта и нагрузки: его определяет конструктор. Здесь считается только цена.',
      'Whether a footing is large enough depends on the ground and the load: an engineer decides. Only the price is worked out here.',
      ky: 'Пайдубалдын өлчөмү кыртышка жана жүккө жараша: аны инженер чечет. Бул жерде баасы гана эсептелет.',
      uz: 'Poydevor oʻlchami gruntga va yukka bogʻliq: uni muhandis hal qiladi. Bu yerda faqat narxi hisoblanadi.');

  String tryTitle(String what) {
    final group = _groupOf(what);
    return switch (group) {
      'footing' => footingName,
      'insulation' => insulationName,
      _ => costGroupName(group),
    };
  }

  String _groupOf(String what) => what.substring(7).split('/').first;

  List<Enum> _values(String group) => switch (group) {
        'outerUnit' || 'innerUnit' => MasonryUnit.values,
        'facade' => FacadeFinish.values,
        _ => RoofCovering.values,
      };

  /// What of [group] the page [what] sets beside the house: the one it
  /// names, else the one tried, else the one the house has.
  Enum _valueOf(String what, String group) {
    final named = what.substring(7).split('/').skip(1).firstOrNull;
    final tried = priceDraft.changes
        .where((c) => c.slot == group)
        .firstOrNull
        ?.args[group];
    final now = choiceNow(history.present, group);
    return _values(group)
            .where((v) => v.name == (named ?? tried))
            .firstOrNull ??
        now;
  }

  Widget tryPage(String what) {
    final group = _groupOf(what);
    return switch (group) {
      'footing' => _footingPage(),
      'insulation' => _insulationPage(),
      _ => _choicePage(what, group),
    };
  }

  Widget _choicePage(String what, String group) {
    final t = Tokens.of(context);
    final base = history.present;
    final now = choiceNow(base, group);
    final value = _valueOf(what, group);
    final change = DraftChange.choice(group, value);
    final tried = priceDraft.changes.any((c) =>
        c.slot == group && c.args[group] == value.name);
    return costPageList('try-$group', [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 6),
        _PickRow(
            values: [
              for (final v in _values(group))
                (v.name, costChoiceValueName(group, v.name))
            ],
            current: value.name,
            onPick: (name) => swapCost('beside:$group/$name')),
        const SizedBox(height: 10),
        if (value == now)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                  tr3('房子现在就是这样。选另一种看看差多少。',
                      'Үй қазір осылай. Басқасын таңдап, айырмасын көріңіз.',
                      'Дом сейчас такой. Выберите другое, чтобы увидеть разницу.',
                      'The house is this way now. Pick another to see the difference.',
                      ky: 'Үй азыр ушундай. Башкасын тандап, айырмасын көрүңүз.',
                      uz: 'Uy hozir shunday. Boshqasini tanlab, farqini koʻring.'),
                  key: const Key('try-same'),
                  style: TextStyle(fontSize: 15, color: t.muted)))
        else
          ..._beside(
              change: change,
              nowName: costChoiceValueName(group, now.name),
              thenName: costChoiceValueName(group, value.name),
              pictures: now is MasonryUnit && value is MasonryUnit
                  ? (now.key, value.key)
                  : null,
              warmth: group == 'outerUnit',
              tried: tried),
      ]),
    ]);
  }

  /// The thicknesses of the insulation that can be tried, mm.
  static const insulationSizes = (50, 300);

  Widget _insulationPage() {
    int thick(HouseDocument d) =>
        d.extras.wallLayers
            .where((l) => l.material == LayerMaterial.ins)
            .firstOrNull
            ?.thickness ??
        0;
    const slot = DraftChange.insulationSlot;
    final was = thick(history.present);
    final v = thick(priceDoc);
    final (low, high) = insulationSizes;
    void to(int next) {
      Haptic.tick();
      // Back at what the house has, nothing is tried.
      if (next == was) return dropChange(slot);
      if (DraftChange.insulation(history.present, next) case final change?) {
        tryChange(change);
      }
    }

    return costPageList('try-insulation', [
      ...pageRows([
        _sizeRow('insulation', insulationName, v, was,
            low: math.min(low, was), high: math.max(high, was), to: to),
      ]),
      if (v != was) ...[
        ..._difference(houseWith(priceDraft.without(slot)),
            houseWith(priceDraft),
            warmth: true),
        const SizedBox(height: 8),
        TextButton(
            key: const Key('insulation-back'),
            onPressed: () => dropChange(slot),
            child: Text(_backToSize)),
      ],
    ]);
  }

  String get _backToSize => tr3('恢复原来的尺寸', 'Бұрынғы өлшемге қайтару',
      'Вернуть прежний размер', 'Back to the size it has',
      ky: 'Мурунку өлчөмгө кайтаруу', uz: 'Avvalgi oʻlchamga qaytarish');

  /// One size, a step less and a step more.
  Widget _sizeRow(String key, String name, int v, int was,
      {required int low,
      required int high,
      int step = footingStep,
      required void Function(int next) to}) {
    final t = Tokens.of(context);
    return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(name, style: TextStyle(fontSize: 16, color: t.ink)),
                if (v != was)
                  Text('$was → $v mm',
                      style: TextStyle(fontSize: 13, color: t.muted)),
              ])),
          IconButton(
              key: ValueKey('$key-less'),
              tooltip: '−$step mm',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: v - step < low ? null : () => to(v - step),
              icon: const Icon(YIcons.remove, size: 20)),
          SizedBox(
              width: 84,
              child: Text('$v mm',
                  key: ValueKey(key),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()]))),
          IconButton(
              key: ValueKey('$key-more'),
              tooltip: '+$step mm',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: v + step > high ? null : () => to(v + step),
              icon: const Icon(YIcons.add, size: 20)),
        ]));
  }

  Widget _footingPage() {
    final t = Tokens.of(context);
    final base = history.present.extras.foundation;
    int tried(String field) =>
        (priceDraft.changes
                .where((c) => c.slot == 'footing.$field')
                .firstOrNull
                ?.args['value'] as num?)
            ?.round() ??
        (field == 'width' ? base.width : base.height);
    Widget size(String field, String name) {
      final v = tried(field);
      final (low, high) = footingSizes[field]!;
      final was = field == 'width' ? base.width : base.height;
      void to(int next) {
        Haptic.tick();
        tryChange(DraftChange.footing(field, next));
      }

      return _sizeRow('footing-$field', name, v, was,
          low: low, high: high, to: to);
    }

    final slots = ['footing.width', 'footing.height'];
    var without = priceDraft;
    for (final s in slots) {
      without = without.without(s);
    }
    final any = priceDraft.changes.any((c) => slots.contains(c.slot));
    return costPageList('try-footing', [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Its size is pulled on the drawing itself: sideways wider, up
        // taller, a step at a time.
        Semantics(
            label: '$footingName: ${tried('width')} × ${tried('height')} mm',
            child: _SizeDrag(
                key: const Key('footing-drag'),
                width: tried('width'),
                height: tried('height'),
                step: footingStep,
                wide: footingSizes['width']!,
                tall: footingSizes['height']!,
                onSize: (w, h) {
                  if (w != tried('width')) {
                    tryChange(DraftChange.footing('width', w));
                  }
                  if (h != tried('height')) {
                    tryChange(DraftChange.footing('height', h));
                  }
                },
                child: StageScope(
                    look: StageLook(t.bg, t.ink),
                    child: StripSection(
                        width: tried('width'),
                        height: tried('height'),
                        cushion: base.cushion,
                        cover: base.cover,
                        top: base.topBars,
                        bottom: base.bottomBars,
                        dia: base.barDia,
                        tallest: footingSizes['height']!.$2)))),
        ...pageRows([
          size('width',
              tr3('宽', 'Ені', 'Ширина', 'Width', ky: 'Туурасы', uz: 'Eni')),
          size('height',
              tr3('高', 'Биіктігі', 'Высота', 'Height', ky: 'Бийиктиги', uz: 'Balandligi')),
        ]),
        if (any)
          ..._difference(houseWith(without), houseWith(priceDraft),
              warmth: false),
        const SizedBox(height: 8),
        warnLine(
            footingCaution,
            key: const Key('footing-caution')),
        if (any)
          TextButton(
              key: const Key('footing-back'),
              onPressed: () {
                for (final s in slots) {
                  dropChange(s);
                }
              },
              child: Text(_backToSize)),
      ]),
    ]);
  }

  /// Now and then side by side, and the way to try it.
  List<Widget> _beside(
      {required DraftChange change,
      required String nowName,
      required String thenName,
      required (String, String)? pictures,
      required bool warmth,
      required bool tried}) {
    final t = Tokens.of(context);
    final a = houseWith(priceDraft.without(change.slot));
    final b = houseWith(priceDraft.without(change.slot).put(change));
    Widget side(String label, String name, String? picture, Key key) =>
        Expanded(
            child: Column(
                key: key,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              if (picture != null) ...[
                StagePhoto(picture, size: 84),
                const SizedBox(height: 6),
              ],
              Text(label, style: TextStyle(fontSize: 13, color: t.muted)),
              Text(name,
                  style: TextStyle(
                      fontSize: 17,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: t.ink)),
            ]));
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        side(
            tr3('现在', 'Қазір', 'Сейчас', 'Now', ky: 'Азыр', uz: 'Hozir'),
            nowName,
            pictures?.$1,
            const Key('try-now')),
        const SizedBox(width: 16),
        side(
            tr3('换成', 'Жаңасы', 'Вместо него', 'Instead', ky: 'Жаңысы', uz: 'Yangisi'),
            thenName,
            pictures?.$2,
            const Key('try-then')),
      ]),
      ..._difference(a, b, warmth: warmth, slot: change.slot),
      const SizedBox(height: 18),
      if (tried)
        OutlinedButton(
            key: const Key('try-drop'),
            onPressed: () {
              workPick = null;
              dropChange(change.slot);
              costBackStep();
            },
            child: Text(tr3('不试了', 'Алып тастау', 'Убрать', 'Stop trying it',
                ky: 'Алып салуу', uz: 'Olib tashlash')))
      else
        FilledButton(
            key: const Key('try-add'),
            onPressed: () {
              Haptic.tap();
              workPick = null;
              tryChange(change);
              costBackStep();
            },
            child: Text(tr3('试试这个', 'Қолданып көру', 'Попробовать',
                'Try it on the house',
                ky: 'Колдонуп көрүү', uz: 'Sinab koʻrish'))),
    ];
  }

  /// What going from the house [a] to the house [b] changes: first what a
  /// person asks, then the lines for who wants them.
  List<Widget> _difference(
      ({HouseDocument doc, CostEstimate estimate, DraftSum? sum}) a,
      ({HouseDocument doc, CostEstimate estimate, DraftSum? sum}) b,
      {required bool warmth,
      String? slot}) {
    final t = Tokens.of(context);
    final cur = b.estimate.currency;
    final c = comparePlans(a.estimate, b.estimate);
    Color sign(num v) => v < 0 ? t.ok : t.warnText;
    // The same figure as on every other page.
    final more = shownGap(b.estimate.total, a.estimate.total);
    final trips = (
      a.estimate.trips.fold(0.0, (s, l) => s + l.trips).round(),
      b.estimate.trips.fold(0.0, (s, l) => s + l.trips).round()
    );
    final haul = c.rows.where((r) => r.key == 'delivery').firstOrNull;
    final (u0, u1) = (outerWallU(a.doc), outerWallU(b.doc));
    final cautions = [
      for (final (s, k) in b.sum?.cautions ?? const <(String, ChoiceCaution)>[])
        if (slot == null || s == slot) k
    ];
    final warm = slot == null ? null : b.sum?.keepWarm;
    final same = tr3('不变', 'Өзгермейді', 'Не меняется', 'No change',
        ky: 'Өзгөрбөйт', uz: 'Oʻzgarmaydi');
    return [
      const SizedBox(height: 14),
      ...pageRows([
        factRow(
            tr3('整栋房子', 'Бүкіл үй', 'Весь дом', 'The whole house',
                ky: 'Бүт үй', uz: 'Butun uy'),
            more.abs() < 0.5 ? same : costSigned(more, cur),
            key: const Key('try-delta'),
            strong: true,
            color: more.abs() < 0.5 ? null : sign(more)),
        if (warmth)
          factRow(
              tr3('保暖', 'Жылу сақтауы', 'Тепло', 'Warmth',
                  ky: 'Жылуулук сактоосу', uz: 'Issiqlik saqlashi'),
              (u1 - u0).abs() <= 0.02
                  ? same
                  : u1 > u0
                      ? tr3('更冷', 'Суығырақ', 'Холоднее', 'Colder',
                          ky: 'Суугураак', uz: 'Sovuqroq')
                      : tr3('更暖', 'Жылырақ', 'Теплее', 'Warmer',
                          ky: 'Жылуураак', uz: 'Issiqroq'),
              key: const Key('try-warmth'),
              color: u1 > u0 + 0.02 ? t.warnText : null),
        factRow(
            tr3('运输', 'Тасымал', 'Доставка', 'Deliveries',
                ky: 'Ташуу', uz: 'Tashish'),
            trips.$1 == trips.$2
                ? same
                : '${trips.$1} → ${trips.$2} $tripsName'
                    '${haul == null || haul.delta == 0 ? '' : ', ${costSigned(haul.delta + 0.0, cur)}'}',
            key: const Key('try-trips')),
        // Of the footing the page says it in full below.
        if (slot != null)
          factRow(
            tr3('要请专业人员看的', 'Маман тексеретіні', 'Проверить у специалиста',
                'For a professional to check',
                ky: 'Адис текшере турганы', uz: 'Mutaxassis tekshiradigani'),
            cautions.isEmpty
                ? tr3('我们没发现', 'Біз тапқан жоқпыз', 'Мы не нашли',
                    'None that we found',
                    ky: 'Биз тапкан жокпуз', uz: 'Biz topmadik')
                : '${cautions.length}',
            key: const Key('try-checks'),
            color: cautions.isEmpty ? null : t.warnText),
      ]),
      for (final k in cautions)
        warnLine(costCautionText(k), key: ValueKey('try-caution-${k.risk.name}')),
      if (warm != null) ...[
        pageHeading(tr3('还没算进去', 'Бағаға әлі кірмегені', 'Ещё не в цене',
            'Not in the price yet',
            ky: 'Баага али кире элеги', uz: 'Narxga hali kirmagani')),
        factRow(
            tr3('保温层加到 ${warm.to} mm，和现在一样暖',
                'Қазіргідей жылы болу үшін жылытқыш ${warm.to} mm',
                'Утеплитель ${warm.to} мм, чтобы было так же тепло',
                '${warm.to} mm of insulation, to stay as warm',
                ky: 'Азыркыдай жылуу болуш үчүн жылуулагыч ${warm.to} mm',
                uz: 'Hozirgidek issiq boʻlishi uchun izolyatsiya ${warm.to} mm'),
            costSigned(
                shownGap(a.estimate.total - (a.sum?.together ?? 0) + warm.together,
                    b.estimate.total),
                cur),
            key: const Key('try-warm-cost')),
      ],
      _More(
          name: tr3('专业参数和明细', 'Кәсіби параметрлер мен жолдар',
              'Параметры и строки сметы', 'Figures and lines',
              ky: 'Кесиптик параметрлер жана саптар',
              uz: 'Kasbiy parametrlar va qatorlar'),
          children: [
            if (warmth)
              factRow('U, W/(m²·K)',
                  '${dec(u0.toStringAsFixed(2))} → ${dec(u1.toStringAsFixed(2))}',
                  key: const Key('try-u')),
            factRow(
                tr3('要运的重量', 'Тасылатын салмақ', 'Вес к перевозке',
                    'Weight to carry',
                    ky: 'Ташылуучу салмак', uz: 'Tashiladigan ogʻirlik'),
                '${a.estimate.trips.fold(0.0, (s, l) => s + l.tonnes).round()} → ${b.estimate.trips.fold(0.0, (s, l) => s + l.tonnes).round()} t'),
            factRow(materialsName, costSigned(c.materials + 0.0, cur)),
            factRow(labourName, costSigned(c.labour + 0.0, cur)),
            factRow(
                tr3('预备费', 'Резерв', 'Резерв', 'Reserve', ky: 'Резерв', uz: 'Zaxira'),
                costSigned(c.reserve + 0.0, cur)),
            for (final r in c.rows.take(12))
              moneyRow(
                  name: r.name ?? costLineName(r.key),
                  about: (r.after - r.before).abs() <= quantitySlack
                      ? ''
                      : '${quoteCount(r.before, '')} → ${quoteCount(r.after, unitName(r.unit))}',
                  amount: costSigned(r.delta + 0.0, cur)),
          ]),
    ];
  }
}

/// More, for who asks for it.
class _More extends StatefulWidget {
  const _More({required this.name, required this.children});
  final String name;
  final List<Widget> children;

  @override
  State<_More> createState() => _MoreState();
}

class _MoreState extends State<_More> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InkWell(
          key: const Key('try-more'),
          onTap: () => setState(() => open = !open),
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(children: [
                Expanded(
                    child: Text(widget.name,
                        style: TextStyle(fontSize: 15, color: t.muted))),
                AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: const Duration(milliseconds: 160),
                    child:
                        Icon(YIcons.chevronRight, size: 18, color: t.muted)),
              ]))),
      AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          curve: Curves.easeOutCubic,
          child: open
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                      for (final (i, r) in widget.children.indexed) ...[
                        if (i > 0) Divider(height: 1, color: t.line),
                        r
                      ]
                    ])
              : const SizedBox(width: double.infinity)),
    ]);
  }
}

/// A size pulled on its drawing: sideways for the width, up for the
/// height, each in whole steps and felt as it changes.
class _SizeDrag extends StatefulWidget {
  const _SizeDrag(
      {super.key,
      required this.width,
      required this.height,
      required this.step,
      required this.wide,
      required this.tall,
      required this.onSize,
      required this.child});
  final int width;
  final int height;
  final int step;
  final (int, int) wide;
  final (int, int) tall;
  final void Function(int width, int height) onSize;
  final Widget child;

  /// Millimetres to a point of the finger's way.
  static const scale = 2.5;

  @override
  State<_SizeDrag> createState() => _SizeDragState();
}

class _SizeDragState extends State<_SizeDrag> {
  Offset pulled = Offset.zero;
  (int, int) from = (0, 0);

  /// [from] and the whole steps pulled, as the buttons count them: a side
  /// not pulled keeps its size, between the steps or not.
  int _stepped(int from, double mm, (int, int) range) {
    final steps = (mm / widget.step).round();
    return steps == 0
        ? from
        : (from + steps * widget.step).clamp(range.$1, range.$2);
  }

  void _start(DragStartDetails _) {
    pulled = Offset.zero;
    from = (widget.width, widget.height);
  }

  void _pull(Offset by) {
    pulled += by;
    final w = _stepped(from.$1, pulled.dx * _SizeDrag.scale, widget.wide);
    final h = _stepped(from.$2, -pulled.dy * _SizeDrag.scale, widget.tall);
    if (w == widget.width && h == widget.height) return;
    Haptic.tick();
    widget.onSize(w, h);
  }

  // Sideways and up are told apart, so that the page under the drawing
  // does not scroll away with the finger.
  @override
  Widget build(BuildContext context) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _start,
      onHorizontalDragUpdate: (d) => _pull(Offset(d.delta.dx, 0)),
      onVerticalDragStart: _start,
      onVerticalDragUpdate: (d) => _pull(Offset(0, d.delta.dy)),
      child: widget.child);
}

/// The materials to set beside the one in the house, in one row. The one
/// looked at is always brought whole into view.
class _PickRow extends StatefulWidget {
  const _PickRow(
      {required this.values, required this.current, required this.onPick});
  final List<(String, String)> values;
  final String current;
  final ValueChanged<String> onPick;
  @override
  State<_PickRow> createState() => _PickRowState();
}

class _PickRowState extends State<_PickRow> {
  final _scroll = ScrollController();
  final _chosen = GlobalKey();

  @override
  void initState() {
    super.initState();
    _show(Duration.zero);
  }

  @override
  void didUpdateWidget(_PickRow old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      _show(Motion.reduced(context)
          ? Duration.zero
          : const Duration(milliseconds: 180));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Moves this row alone: the page keeps its place.
  void _show(Duration duration) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = mounted ? _chosen.currentContext?.findRenderObject() : null;
      if (chip == null || !_scroll.hasClients) return;
      _scroll.position.ensureVisible(chip,
          alignment: 0.5, duration: duration, curve: Curves.easeOutCubic);
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      height: 44,
      child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (name, label) in widget.values)
              Padding(
                  key: name == widget.current ? _chosen : null,
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                      key: ValueKey('try-pick-$name'),
                      label: Text(label),
                      selected: name == widget.current,
                      showCheckmark: false,
                      onSelected: (_) {
                        Haptic.tick();
                        widget.onPick(name);
                      })),
          ])));
}
