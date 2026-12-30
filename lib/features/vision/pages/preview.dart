import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/vision/model/vision.dart';
import 'package:yusal/features/vision/repository/vision_repository.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/haptics/haptic.dart';

/// One planned feature as a screen to try: laid out as it would look,
/// with made-up data, and answering to a tap where the real one would.
/// Nothing here is sent anywhere; the two answers at the bottom are the
/// only thing that counts.
class VisionPreviewPage extends StatefulWidget {
  const VisionPreviewPage(
      {super.key,
      required this.item,
      required this.choice,
      required this.onChanged});
  final VisionItem item;
  final VisionChoice? choice;
  final ValueChanged<VisionChoice?> onChanged;
  @override
  State<VisionPreviewPage> createState() => _VisionPreviewPageState();
}

class _VisionPreviewPageState extends State<VisionPreviewPage> {
  late VisionChoice? _choice = widget.choice;

  void _answer(VisionChoice value) {
    final next = _choice == value ? null : value;
    setState(() => _choice = next);
    widget.onChanged(next);
  }

  Widget _button(VisionChoice value, IconData icon, String label) {
    final selected = _choice == value;
    final key = Key('preview-${value.name}-${widget.item.id}');
    final text =
        FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1));
    return Expanded(
        child: Semantics(
            selected: selected,
            child: selected
                ? FilledButton.icon(
                    key: key,
                    onPressed: () => _answer(value),
                    icon: const Icon(YIcons.check, size: 18),
                    label: text)
                : OutlinedButton.icon(
                    key: key,
                    onPressed: () => _answer(value),
                    icon: Icon(icon, size: 18),
                    label: text)));
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    return PageScaffold(
        title: widget.item.title(),
        bottom: Row(children: [
          _button(
              VisionChoice.need,
              YIcons.heart,
              tr3('我需要', 'Маған керек', 'Мне нужно', 'I need this',
                  ky: 'Мага керек', uz: 'Menga kerak')),
          const SizedBox(width: YSpace.sm),
          _button(
              VisionChoice.no,
              YIcons.close,
              tr3('不需要', 'Керек емес', 'Не нужно', 'Not for me',
                  ky: 'Керек эмес', uz: 'Kerak emas')),
        ]),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Said first and plainly: a preview, with made-up data.
          Container(
              key: const Key('preview-note'),
              padding: const EdgeInsets.symmetric(
                  horizontal: YSpace.md, vertical: YSpace.sm),
              decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(YRadius.control)),
              child: Row(children: [
                Icon(YIcons.idea, size: 18, color: t.muted),
                const SizedBox(width: YSpace.sm),
                Expanded(
                    child: Text(
                        tr3(
                            '这是预览，数据是示例。',
                            'Бұл алдын ала көрініс, деректер үлгі ретінде берілген.',
                            'Это предпросмотр с примером данных.',
                            'This is a preview with sample data.',
                            ky: 'Бул алдын ала көрүнүш, маалыматтар үлгү катары берилген.',
                            uz: 'Bu oldindan koʻrish, maʼlumotlar namuna.'),
                        style: YText.caption.copyWith(color: t.muted))),
              ])),
          const SizedBox(height: YSpace.lg),
          switch (widget.item.id) {
            'hire' => const _HirePreview(),
            'quotes' => const _QuotesPreview(),
            'chat' => const _ChatPreview(),
            'site' => const _SitePreview(),
            'schedule' => const _SchedulePreview(),
            'plan' => const _PlanPreview(),
            'jobs' => const _JobsPreview(),
            _ => const _ProsPreview(),
          },
          const SizedBox(height: YSpace.lg),
          Text(widget.item.line(), style: YText.label.copyWith(color: t.muted)),
        ]));
  }
}

String _years(int n) =>
    tr3('$n 年经验', '$n жыл тәжірибе', 'Опыт: $n лет', '$n years of work',
        ky: '$n жыл тажрыйба', uz: '$n yil tajriba');

// A million is 100 万.
String _money(int millions) => tr3('₸ ${millions * 100} 万', '₸ $millions млн',
    '₸ $millions млн', '₸ $millions M',
    ky: '₸ $millions млн', uz: '₸ $millions mln');

/// A demand made from a design, and the crews that answered it: tap one
/// to choose it.
class _HirePreview extends StatefulWidget {
  const _HirePreview();
  @override
  State<_HirePreview> createState() => _HirePreviewState();
}

class _HirePreviewState extends State<_HirePreview> {
  int? _picked;
  static const _crews = [
    ('Ерлан', 8, '4.8', 24),
    ('Нұрлан', 12, '4.6', 26),
    ('Бауыржан', 5, '4.9', 23),
  ];
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      YCard(
          child: Row(children: [
        const YusalIcon(YIcon.plan, size: 28),
        const SizedBox(width: YSpace.md),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              tr3('我的设计 · 120 m²', 'Жобам · 120 m²', 'Мой проект · 120 m²',
                  'My design · 120 m²',
                  ky: 'Долбоорум · 120 m²', uz: 'Loyiham · 120 m²'),
              style: YText.bodyStrong),
          Text(
              tr3('3 个施工队报名', '3 бригада өтінім берді',
                  'Откликнулись 3 бригады', '3 crews responded',
                  ky: '3 бригада жооп берди', uz: '3 ta brigada javob berdi'),
              style: YText.label.copyWith(color: t.muted)),
        ])),
      ])),
      for (final (i, (name, years, rating, price)) in _crews.indexed)
        Padding(
            padding: const EdgeInsets.only(top: YSpace.sm),
            child: YCard(
                key: Key('preview-crew-$i'),
                color: _picked == i ? t.accentSoft : null,
                onTap: () {
                  Haptic.tick();
                  setState(() => _picked = _picked == i ? null : i);
                },
                child: Row(children: [
                  Avatar(name, size: 36, team: true),
                  const SizedBox(width: YSpace.md),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: YText.bodyStrong),
                        Text('★ $rating · ${_years(years)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: YText.caption.copyWith(color: t.muted)),
                      ])),
                  Text(_money(price),
                      style: YText.bodyStrong
                          .copyWith(fontFeatures: YText.tabular)),
                  const SizedBox(width: YSpace.sm),
                  Icon(_picked == i ? YIcons.check : YIcons.chevronRight,
                      size: 20, color: _picked == i ? t.accent : t.faint),
                ]))),
    ]);
  }
}

/// Two quotes line by line over the same quantities; the lower of each
/// line is marked. Tap a column to see only what it is dearer in.
class _QuotesPreview extends StatefulWidget {
  const _QuotesPreview();
  @override
  State<_QuotesPreview> createState() => _QuotesPreviewState();
}

class _QuotesPreviewState extends State<_QuotesPreview> {
  bool _onlyDifferent = false;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final rows = [
      (
        tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
            ky: 'Пайдубал', uz: 'Poydevor'),
        420,
        420
      ),
      (
        tr3('墙体', 'Қабырға', 'Стены', 'Walls', ky: 'Дубалдар', uz: 'Devorlar'),
        780,
        690
      ),
      (tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'), 510, 560),
      (
        tr3('门窗', 'Есік-терезе', 'Окна и двери', 'Windows and doors',
            ky: 'Терезе-эшик', uz: 'Eshik-deraza'),
        330,
        300
      ),
    ];
    final shown = [
      for (final r in rows)
        if (!_onlyDifferent || r.$2 != r.$3) r
    ];
    Widget cell(int v, bool low) => Expanded(
        child: Text('$v',
            textAlign: TextAlign.end,
            style: YText.body.copyWith(
                fontFeatures: YText.tabular,
                fontWeight: low ? FontWeight.w700 : null,
                color: low ? t.ok : t.ink)));
    Widget head(String s) => Expanded(
        child: Text(s,
            textAlign: TextAlign.end,
            style: YText.labelStrong.copyWith(color: t.muted)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      YCard(
          child: Column(children: [
        Row(children: [
          const Expanded(flex: 2, child: SizedBox.shrink()),
          head(tr3('报价 A', 'Ұсыныс A', 'Предложение A', 'Quote A',
              ky: 'Сунуш A', uz: 'Taklif A')),
          head(tr3('报价 B', 'Ұсыныс B', 'Предложение B', 'Quote B',
              ky: 'Сунуш B', uz: 'Taklif B')),
        ]),
        for (final (name, a, b) in shown) ...[
          Divider(height: YSpace.xl, color: t.line),
          Row(children: [
            Expanded(flex: 2, child: Text(name, style: YText.body)),
            cell(a, a < b),
            cell(b, b < a),
          ]),
        ],
        Divider(height: YSpace.xl, color: t.line),
        Row(children: [
          Expanded(
              flex: 2,
              child: Text(
                  tr3('合计', 'Барлығы', 'Итого', 'Total',
                      ky: 'Жалпы', uz: 'Jami'),
                  style: YText.bodyStrong)),
          cell(rows.fold(0, (s, r) => s + r.$2), false),
          cell(rows.fold(0, (s, r) => s + r.$3), true),
        ]),
      ])),
      const SizedBox(height: YSpace.sm),
      SwitchListTile(
          key: const Key('preview-only-different'),
          contentPadding: EdgeInsets.zero,
          title: Text(
              tr3('只看有差别的', 'Тек айырмашылықтар', 'Только различия',
                  'Only what differs',
                  ky: 'Айырмалар гана', uz: 'Faqat farqlar'),
              style: YText.body),
          value: _onlyDifferent,
          onChanged: (v) => setState(() => _onlyDifferent = v)),
    ]);
  }
}

/// A conversation with a builder: what is typed here is added to it, and
/// stays on this screen.
class _ChatPreview extends StatefulWidget {
  const _ChatPreview();
  @override
  State<_ChatPreview> createState() => _ChatPreviewState();
}

class _ChatPreviewState extends State<_ChatPreview> {
  final _text = TextEditingController();
  final _mine = <String>[];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() => _mine.add(text));
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    Widget bubble(String text, bool mine) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
            margin: const EdgeInsets.only(bottom: YSpace.sm),
            padding: const EdgeInsets.symmetric(
                horizontal: YSpace.md, vertical: YSpace.sm),
            constraints: const BoxConstraints(maxWidth: 280),
            decoration: BoxDecoration(
                color: mine ? t.accent : t.surface,
                borderRadius: BorderRadius.circular(YRadius.bubble)),
            child: Text(text,
                style:
                    YText.body.copyWith(color: mine ? t.accentInk : t.ink))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      bubble(
          tr3(
              '你好，这套房子能建吗？',
              'Сәлем, бұл үйді салуға бола ма?',
              'Здравствуйте, этот дом можно построить?',
              'Hello, can this house be built?',
              ky: 'Саламатсызбы, бул үйдү курууга болобу?',
              uz: 'Salom, bu uyni qursa boʻladimi?'),
          true),
      bubble(
          tr3(
              '可以，下周看现场。',
              'Иә, келесі аптада көреміз.',
              'Да, посмотрим участок на неделе.',
              'Yes, we can see the site next week.',
              ky: 'Ооба, кийинки жумада участокту көрөбүз.',
              uz: 'Ha, kelasi hafta joyni koʻramiz.'),
          false),
      for (final m in _mine) bubble(m, true),
      Row(children: [
        Expanded(
            child: TextField(
                key: const Key('preview-chat-field'),
                controller: _text,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                    hintText: tr3('写消息', 'Хабар жазу', 'Сообщение', 'Message',
                        ky: 'Билдирүү', uz: 'Xabar')))),
        const SizedBox(width: YSpace.sm),
        IconButton.filled(
            key: const Key('preview-chat-send'),
            tooltip: sendText,
            onPressed: _send,
            icon: const Icon(YIcons.send)),
      ]),
    ]);
  }
}

/// The stages of a build, each checked before the next: tap one to see
/// what was recorded for it.
class _SitePreview extends StatefulWidget {
  const _SitePreview();
  @override
  State<_SitePreview> createState() => _SitePreviewState();
}

class _SitePreviewState extends State<_SitePreview> {
  int _open = 1;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final done = tr3('已验收', 'Қабылданды', 'Принято', 'Checked',
        ky: 'Кабыл алынды', uz: 'Qabul qilindi');
    final now = tr3('进行中', 'Жүріп жатыр', 'В работе', 'In progress',
        ky: 'Жүрүп жатат', uz: 'Jarayonda');
    final later = tr3('未开始', 'Басталмады', 'Не начато', 'Not started',
        ky: 'Баштала элек', uz: 'Boshlanmagan');
    final steps = [
      (
        YIcon.foundation,
        tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
            ky: 'Пайдубал', uz: 'Poydevor'),
        done,
        t.ok,
        3
      ),
      (
        YIcon.wall,
        tr3('墙体', 'Қабырға', 'Стены', 'Walls', ky: 'Дубалдар', uz: 'Devorlar'),
        now,
        t.warn,
        2
      ),
      (
        YIcon.progress,
        tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'),
        later,
        t.muted,
        0
      ),
    ];
    return YCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          for (final (i, (icon, name, state, color, photos))
              in steps.indexed) ...[
            if (i > 0) Divider(height: 1, color: t.line),
            InkWell(
                key: Key('preview-step-$i'),
                onTap: () => setState(() => _open = _open == i ? -1 : i),
                child: Padding(
                    padding: const EdgeInsets.all(YSpace.lg),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            YusalIcon(icon, size: 24),
                            const SizedBox(width: YSpace.md),
                            Expanded(
                                child: Text(name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: YText.bodyStrong)),
                            const SizedBox(width: YSpace.sm),
                            ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 130),
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: StatusPill(state, color: color))),
                          ]),
                          if (_open == i) ...[
                            const SizedBox(height: YSpace.md),
                            Row(children: [
                              for (var p = 0; p < photos; p++)
                                Container(
                                    width: 64,
                                    height: 48,
                                    margin:
                                        const EdgeInsets.only(right: YSpace.sm),
                                    decoration: BoxDecoration(
                                        color: t.surface,
                                        borderRadius:
                                            BorderRadius.circular(YRadius.row)),
                                    child: Icon(YIcons.image,
                                        size: 20, color: t.faint)),
                              if (photos == 0)
                                Expanded(
                                    child: Text(
                                        tr3(
                                            '上一步验收后开始',
                                            'Алдыңғы кезең қабылданған соң басталады',
                                            'Начнётся после приёмки предыдущего этапа',
                                            'Starts once the stage before it is checked',
                                            ky:
                                                'Мурунку этап кабыл алынгандан кийин башталат',
                                            uz:
                                                'Oldingi bosqich qabul qilingach boshlanadi'),
                                        style: YText.caption
                                            .copyWith(color: t.muted))),
                            ]),
                          ],
                        ]))),
          ],
        ]));
  }
}

/// A builder's card: who they are, that they were checked, and the
/// houses they worked on.
class _ProsPreview extends StatelessWidget {
  const _ProsPreview();
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return YCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Avatar('Ерлан', size: 56),
        const SizedBox(width: YSpace.md),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Ерлан',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: YText.heading),
          Text(
              '${tr3('瓦工', 'Қалаушы', 'Каменщик', 'Mason', ky: 'Дубалчы', uz: 'Gʻishtchi')} · ${_years(8)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: YText.label.copyWith(color: t.muted)),
          const SizedBox(height: YSpace.xs),
          StatusPill(
              tr3('已核验', 'Расталған', 'Проверен', 'Verified',
                  ky: 'Текшерилген', uz: 'Tekshirilgan'),
              color: t.ok),
        ])),
      ]),
      const SizedBox(height: YSpace.lg),
      Text(
          tr3('做过的房子', 'Салған үйлері', 'Построенные дома', 'Houses worked on',
              ky: 'Курган үйлөрү', uz: 'Qurgan uylari'),
          style: YText.labelStrong),
      const SizedBox(height: YSpace.sm),
      Row(children: [
        for (var i = 0; i < 3; i++)
          Expanded(
              child: Container(
                  height: 72,
                  margin: EdgeInsets.only(left: i == 0 ? 0 : YSpace.sm),
                  decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(YRadius.control)),
                  child: const Center(
                      child: YusalIcon(YIcon.plan, size: 28, mono: true)))),
      ]),
      const SizedBox(height: YSpace.lg),
      Text(
          '★ 4.8 · ${tr3('12 条评价', '12 пікір', '12 отзывов', '12 reviews', ky: '12 пикир', uz: '12 ta sharh')}',
          style: YText.body.copyWith(fontFeatures: YText.tabular)),
    ]));
  }
}

String _weeks(int from, int to) => from == to
    ? tr3('第 $from 周', '$from-апта', 'Неделя $from', 'Week $from',
        ky: '$from-жума', uz: '$from-hafta')
    : tr3('第 $from–$to 周', '$from–$to апта', 'Недели $from–$to',
        'Weeks $from–$to',
        ky: '$from–$to-жума', uz: '$from–$to-hafta');

/// The build as bars over sixteen weeks: tap a stage to see who comes
/// and what must be on site before it starts.
class _SchedulePreview extends StatefulWidget {
  const _SchedulePreview();
  @override
  State<_SchedulePreview> createState() => _SchedulePreviewState();
}

class _SchedulePreviewState extends State<_SchedulePreview> {
  int _open = 1;
  static const _total = 16;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final rows = [
      (
        YIcon.foundation,
        tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
            ky: 'Пайдубал', uz: 'Poydevor'),
        1,
        3,
        tr3('瓦工队 5 人', 'Қалаушылар бригадасы, 5 адам',
            'Бригада каменщиков, 5 человек', 'Masons, a crew of 5',
            ky: 'Дубалчылар бригадасы, 5 киши',
            uz: 'Gʻishtchilar brigadasi, 5 kishi'),
        tr3(
            '开工前到场：水泥 6 吨、钢筋',
            'Басталғанша жеткізу: 6 т цемент, арматура',
            'До начала привезти: цемент 6 т, арматуру',
            'On site before the start: 6 t of cement, rebar',
            ky: 'Башталганга чейин жеткирүү: 6 т цемент, арматура',
            uz: 'Boshlanguncha yetkazish: 6 t sement, armatura')
      ),
      (
        YIcon.wall,
        tr3('墙体', 'Қабырға', 'Стены', 'Walls', ky: 'Дубалдар', uz: 'Devorlar'),
        4,
        8,
        tr3('瓦工队 5 人', 'Қалаушылар бригадасы, 5 адам',
            'Бригада каменщиков, 5 человек', 'Masons, a crew of 5',
            ky: 'Дубалчылар бригадасы, 5 киши',
            uz: 'Gʻishtchilar brigadasi, 5 kishi'),
        tr3(
            '开工前到场：砖 1.8 万块',
            'Басталғанша жеткізу: 18 мың кірпіш',
            'До начала привезти: 18 тыс. кирпичей',
            'On site before the start: 18,000 bricks',
            ky: 'Башталганга чейин жеткирүү: 18 миң кирпич',
            uz: 'Boshlanguncha yetkazish: 18 ming gʻisht')
      ),
      (
        YIcon.roof,
        tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'),
        9,
        10,
        tr3('木工 3 人', 'Ағаш шеберлері, 3 адам', 'Плотники, 3 человека',
            'Carpenters, 3 people',
            ky: 'Жыгач усталар, 3 киши', uz: 'Duradgorlar, 3 kishi'),
        tr3(
            '开工前到场：木料、屋面板',
            'Басталғанша жеткізу: ағаш, жабын',
            'До начала привезти: брус и кровлю',
            'On site before the start: timber and roofing',
            ky: 'Башталганга чейин жеткирүү: жыгач, жабуу',
            uz: 'Boshlanguncha yetkazish: yogʻoch va tom qoplamasi')
      ),
      (
        YIcon.window,
        tr3('门窗', 'Есік-терезе', 'Окна и двери', 'Windows and doors',
            ky: 'Эшик-терезе', uz: 'Eshik-deraza'),
        11,
        11,
        tr3('安装工 2 人', 'Орнатушылар, 2 адам', 'Монтажники, 2 человека',
            'Fitters, 2 people',
            ky: 'Орнотуучулар, 2 киши', uz: 'Oʻrnatuvchilar, 2 kishi'),
        tr3('提前 3 周下单', '3 апта бұрын тапсырыс беру', 'Заказать за 3 недели',
            'Order three weeks ahead',
            ky: '3 жума мурун буйрутма берүү',
            uz: '3 hafta oldin buyurtma berish')
      ),
      (
        YIcon.palette,
        tr3('内装', 'Ішкі әрлеу', 'Отделка', 'Finishing',
            ky: 'Ички жасалга', uz: 'Ichki pardoz'),
        12,
        16,
        tr3('电工、水工、抹灰工', 'Электрик, сантехник, сылақшы',
            'Электрик, сантехник, штукатур', 'Electrician, plumber, plasterer',
            ky: 'Электрик, сантехник, шыбакчы',
            uz: 'Elektrik, santexnik, suvoqchi'),
        tr3(
            '先水电，后墙面',
            'Алдымен су мен электр, сосын қабырға',
            'Сначала вода и электрика, потом стены',
            'Pipes and wiring first, then the walls',
            ky: 'Адегенде суу менен электр, анан дубал',
            uz: 'Avval suv va elektr, keyin devorlar')
      ),
    ];
    return YCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(
                  YSpace.lg, YSpace.lg, YSpace.lg, YSpace.sm),
              child: Row(children: [
                const YusalIcon(YIcon.calendar, size: 24),
                const SizedBox(width: YSpace.md),
                Expanded(
                    child: Text(
                        tr3(
                            '共 16 周 · 9 月入住',
                            'Барлығы 16 апта · қыркүйекте қоныстану',
                            'Всего 16 недель · переезд в сентябре',
                            '16 weeks in all · moving in in September',
                            ky: 'Баары 16 жума · сентябрда көчүп кирүү',
                            uz: 'Jami 16 hafta · sentyabrda koʻchib kirish'),
                        style: YText.bodyStrong)),
              ])),
          for (final (i, (icon, name, from, to, who, need))
              in rows.indexed) ...[
            Divider(height: 1, color: t.line),
            InkWell(
                key: Key('preview-week-$i'),
                onTap: () => setState(() => _open = _open == i ? -1 : i),
                child: Padding(
                    padding: const EdgeInsets.all(YSpace.lg),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            YusalIcon(icon, size: 22),
                            const SizedBox(width: YSpace.md),
                            Expanded(
                                child: Text(name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: YText.bodyStrong)),
                            const SizedBox(width: YSpace.sm),
                            Text(_weeks(from, to),
                                style: YText.caption.copyWith(
                                    color: t.muted,
                                    fontFeatures: YText.tabular)),
                          ]),
                          const SizedBox(height: YSpace.sm),
                          // Where the stage lies in the sixteen weeks.
                          LayoutBuilder(
                              builder: (context, c) => SizedBox(
                                  height: 8,
                                  child: Stack(children: [
                                    Positioned.fill(
                                        child: DecoratedBox(
                                            decoration: BoxDecoration(
                                                color: t.surface,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        YRadius.pill)))),
                                    Positioned(
                                        left: c.maxWidth * (from - 1) / _total,
                                        width: c.maxWidth *
                                            (to - from + 1) /
                                            _total,
                                        top: 0,
                                        bottom: 0,
                                        child: DecoratedBox(
                                            decoration: BoxDecoration(
                                                color: _open == i
                                                    ? t.accent
                                                    : t.faint,
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        YRadius.pill)))),
                                  ]))),
                          if (_open == i) ...[
                            const SizedBox(height: YSpace.md),
                            _Line(YIcons.people, who),
                            const SizedBox(height: YSpace.xs),
                            _Line(YIcons.inbox, need),
                          ],
                        ]))),
          ],
        ]));
  }
}

/// A small icon and a line that may wrap.
class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 16, color: t.muted),
      const SizedBox(width: YSpace.sm),
      Expanded(
          child: Text(text, style: YText.caption.copyWith(color: t.muted))),
    ]);
  }
}

/// Everything between a drawing and moving in as one list to tick: the
/// count and the bar follow each tap, and the next step is named.
class _PlanPreview extends StatefulWidget {
  const _PlanPreview();
  @override
  State<_PlanPreview> createState() => _PlanPreviewState();
}

class _PlanPreviewState extends State<_PlanPreview> {
  final _done = {0, 1, 2};
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final steps = [
      tr3('定好设计', 'Жобаны бекіту', 'Утвердить проект', 'Settle the design',
          ky: 'Долбоорду бекитүү', uz: 'Loyihani tasdiqlash'),
      tr3('算好造价', 'Құнын есептеу', 'Посчитать смету', 'Work out the cost',
          ky: 'Сметаны эсептөө', uz: 'Smetani hisoblash'),
      tr3('选好施工队', 'Бригаданы таңдау', 'Выбрать бригаду', 'Choose the crew',
          ky: 'Бригаданы тандоо', uz: 'Brigadani tanlash'),
      tr3('签约', 'Келісімге қол қою', 'Подписать договор', 'Sign the agreement',
          ky: 'Келишимге кол коюу', uz: 'Kelishuvni imzolash'),
      tr3('备料', 'Материал дайындау', 'Закупить материалы', 'Buy the materials',
          ky: 'Материал даярдоо', uz: 'Material tayyorlash'),
      tr3('地基验收', 'Іргетасты қабылдау', 'Принять фундамент',
          'Check the foundation',
          ky: 'Пайдубалды кабыл алуу', uz: 'Poydevorni qabul qilish'),
      tr3('封顶', 'Шатырды жабу', 'Закрыть крышу', 'Close the roof',
          ky: 'Чатырды жабуу', uz: 'Tomni yopish'),
      tr3('入住', 'Қоныстану', 'Переезд', 'Move in',
          ky: 'Көчүп кирүү', uz: 'Koʻchib kirish'),
    ];
    final n = _done.length;
    final next = [
      for (var i = 0; i < steps.length; i++)
        if (!_done.contains(i)) i
    ].firstOrNull;
    return YCard(
        padding: EdgeInsets.zero,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
              padding: const EdgeInsets.all(YSpace.lg),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                        key: const Key('preview-plan-count'),
                        tr3(
                            '已完成 $n / ${steps.length} 步',
                            '${steps.length} қадамның $n-і бітті',
                            'Сделано $n из ${steps.length} шагов',
                            '$n of ${steps.length} steps done',
                            ky: '${steps.length} кадамдын $n бүттү',
                            uz: '${steps.length} qadamdan $n tasi bajarildi'),
                        style: YText.bodyStrong
                            .copyWith(fontFeatures: YText.tabular)),
                    const SizedBox(height: YSpace.sm),
                    ClipRRect(
                        borderRadius: BorderRadius.circular(YRadius.pill),
                        child: LinearProgressIndicator(
                            value: n / steps.length,
                            minHeight: 8,
                            backgroundColor: t.surface,
                            color: t.accent)),
                    const SizedBox(height: YSpace.sm),
                    Text(
                        '${tr3('预算', 'Бюджет', 'Бюджет', 'Budget', ky: 'Бюджет', uz: 'Byudjet')} ${_money(26)} · ${tr3('已花', 'жұмсалды', 'потрачено', 'spent', ky: 'сарпталды', uz: 'sarflandi')} ${_money(8)}',
                        style: YText.caption.copyWith(
                            color: t.muted, fontFeatures: YText.tabular)),
                  ])),
          for (final (i, name) in steps.indexed) ...[
            Divider(height: 1, color: t.line),
            InkWell(
                key: Key('preview-task-$i'),
                onTap: () {
                  Haptic.tick();
                  setState(
                      () => _done.contains(i) ? _done.remove(i) : _done.add(i));
                },
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: yTouch + 4),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: YSpace.lg, vertical: YSpace.sm),
                        child: Row(children: [
                          Icon(
                              _done.contains(i)
                                  ? YIcons.checkCircle
                                  : YIcons.radioOff,
                              size: 22,
                              color: _done.contains(i) ? t.ok : t.faint),
                          const SizedBox(width: YSpace.md),
                          Expanded(
                              child: Text(name,
                                  style: _done.contains(i)
                                      ? YText.body.copyWith(color: t.muted)
                                      : YText.body)),
                          if (i == next) ...[
                            const SizedBox(width: YSpace.sm),
                            ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 110),
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: StatusPill(
                                        tr3('下一步', 'Келесі', 'Дальше', 'Next',
                                            ky: 'Кийинки', uz: 'Keyingi'),
                                        color: t.accent))),
                          ],
                        ])))),
          ],
        ]));
  }
}

/// The builder's side: houses to be built nearby, narrowed by trade, each
/// with what it is and when it starts; "apply" answers at once.
class _JobsPreview extends StatefulWidget {
  const _JobsPreview();
  @override
  State<_JobsPreview> createState() => _JobsPreviewState();
}

class _JobsPreviewState extends State<_JobsPreview> {
  int _trade = 0;
  final _applied = <int>{};
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final trades = [
      tr3('全部', 'Бәрі', 'Все', 'All', ky: 'Баары', uz: 'Hammasi'),
      tr3('瓦工', 'Қалаушы', 'Каменщик', 'Mason', ky: 'Дубалчы', uz: 'Gʻishtchi'),
      tr3('木工', 'Ағаш шебері', 'Плотник', 'Carpenter',
          ky: 'Жыгач уста', uz: 'Duradgor'),
      tr3('电工', 'Электрик', 'Электрик', 'Electrician',
          ky: 'Электрик', uz: 'Elektrik'),
    ];
    final jobs = [
      (
        1,
        tr3(
            '一层砖房 · 120 m²',
            'Бір қабатты кірпіш үй · 120 m²',
            'Одноэтажный кирпичный дом · 120 m²',
            'One-storey brick house · 120 m²',
            ky: 'Бир кабаттуу кирпич үй · 120 m²',
            uz: 'Bir qavatli gʻishtli uy · 120 m²'),
        tr3('塔尔加尔 · 6 月开工', 'Талғар · маусымда басталады',
            'Талгар · старт в июне', 'Talgar · starts in June',
            ky: 'Талгар · июнда башталат', uz: 'Talgar · iyunda boshlanadi')
      ),
      (
        2,
        tr3(
            '两层带阁楼 · 屋架',
            'Екі қабат, шатыр асты · шатыр қаңқасы',
            'Два этажа с мансардой · стропила',
            'Two storeys with an attic · roof frame',
            ky: 'Эки кабат, мансарда · чатыр каркасы',
            uz: 'Ikki qavat, mansarda · tom karkasi'),
        tr3('卡斯克连 · 7 月开工', 'Қаскелең · шілдеде басталады',
            'Каскелен · старт в июле', 'Kaskelen · starts in July',
            ky: 'Каскелең · июлда башталат', uz: 'Qaskelen · iyulda boshlanadi')
      ),
      (
        3,
        tr3(
            '整屋布线 · 96 m²',
            'Бүкіл үйге сым тарту · 96 m²',
            'Проводка по всему дому · 96 m²',
            'Wiring for the whole house · 96 m²',
            ky: 'Бүт үйгө зым тартуу · 96 m²',
            uz: 'Butun uyga sim tortish · 96 m²'),
        tr3('阿拉木图 · 下周', 'Алматы · келесі аптада',
            'Алматы · на следующей неделе', 'Almaty · next week',
            ky: 'Алматы · кийинки жумада', uz: 'Olmaota · keyingi hafta')
      ),
    ];
    final shown = [
      for (final j in jobs)
        if (_trade == 0 || j.$1 == _trade) j
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, name) in trades.indexed)
              Padding(
                  padding: const EdgeInsets.only(right: YSpace.sm),
                  child: ChoiceChip(
                      key: Key('preview-trade-$i'),
                      label: Text(name),
                      selected: _trade == i,
                      onSelected: (_) => setState(() => _trade = i))),
          ])),
      const SizedBox(height: YSpace.md),
      YCard(
          padding: EdgeInsets.zero,
          child: Column(children: [
            for (final (i, (trade, what, where)) in shown.indexed) ...[
              if (i > 0) Divider(height: 1, color: t.line),
              Padding(
                  padding: const EdgeInsets.all(YSpace.lg),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(what, style: YText.bodyStrong),
                        const SizedBox(height: YSpace.xs),
                        _Line(YIcons.location, where),
                        const SizedBox(height: YSpace.xs),
                        _Line(YIcons.tools, trades[trade]),
                        const SizedBox(height: YSpace.md),
                        _applied.contains(trade)
                            ? OutlinedButton.icon(
                                key: Key('preview-apply-$trade'),
                                onPressed: () =>
                                    setState(() => _applied.remove(trade)),
                                icon: const Icon(YIcons.check, size: 18),
                                label: Text(tr3('已报名', 'Өтінім берілді',
                                    'Отклик отправлен', 'Applied',
                                    ky: 'Өтүнмө берилди', uz: 'Ariza berildi')))
                            : FilledButton(
                                key: Key('preview-apply-$trade'),
                                onPressed: () {
                                  Haptic.tick();
                                  setState(() => _applied.add(trade));
                                },
                                child: Text(tr3(
                                    '看图纸并报名',
                                    'Сызбаны көріп, өтінім беру',
                                    'Посмотреть чертёж и откликнуться',
                                    'See the drawing and apply',
                                    ky: 'Чиймени көрүп, өтүнмө берүү',
                                    uz: 'Chizmani koʻrib, ariza berish'))),
                      ])),
            ],
          ])),
    ]);
  }
}
