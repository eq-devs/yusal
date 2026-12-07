import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/vision/model/vision.dart';
import 'package:yusal/features/vision/repository/vision_repository.dart';
import 'package:yusal/service/settings/settings.dart';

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
        body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
                                '这是预览，数据是示例，还不能真的使用。可以点一点试试。',
                                'Бұл алдын ала көрініс, деректер үлгі ретінде берілген, әзірге жұмыс істемейді. Басып көріңіз.',
                                'Это предпросмотр с примером данных, пока он не работает. Попробуйте понажимать.',
                                "This is a preview with sample data; it doesn't work yet. Tap around to try it.",
                                ky: 'Бул алдын ала көрүнүш, маалыматтар үлгү катары берилген, азырынча иштебейт. Басып көрүңүз.',
                                uz: 'Bu oldindan koʻrish, maʼlumotlar namuna, hozircha ishlamaydi. Bosib koʻring.'),
                            style: YText.caption.copyWith(color: t.muted))),
                  ])),
              const SizedBox(height: YSpace.lg),
              switch (widget.item.id) {
                'hire' => const _HirePreview(),
                'quotes' => const _QuotesPreview(),
                'chat' => const _ChatPreview(),
                'site' => const _SitePreview(),
                _ => const _ProsPreview(),
              },
              const SizedBox(height: YSpace.lg),
              Text(widget.item.line(),
                  style: YText.label.copyWith(color: t.muted)),
            ]));
  }
}

String _years(int n) => tr3('$n 年经验', '$n жыл тәжірибе', 'Опыт: $n лет',
    '$n years of work', ky: '$n жыл тажрыйба', uz: '$n yil tajriba');

String _money(int millions) => '₸ $millions ${tr3('万', 'млн', 'млн', 'M', ky: 'млн', uz: 'mln')}';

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
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  HapticFeedback.selectionClick();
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
      (tr3('地基', 'Іргетас', 'Фундамент', 'Foundation', ky: 'Пайдубал', uz: 'Poydevor'), 420, 420),
      (tr3('墙体', 'Қабырға', 'Стены', 'Walls', ky: 'Дубалдар', uz: 'Devorlar'), 780, 690),
      (tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'), 510, 560),
      (tr3('门窗', 'Есік-терезе', 'Окна и двери', 'Windows and doors', ky: 'Терезе-эшик', uz: 'Eshik-deraza'), 330, 300),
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
          tr3('你好，这套房子能建吗？', 'Сәлем, бұл үйді салуға бола ма?',
              'Здравствуйте, этот дом можно построить?',
              'Hello, can this house be built?',
              ky: 'Саламатсызбы, бул үйдү курууга болобу?',
              uz: 'Salom, bu uyni qursa boʻladimi?'),
          true),
      bubble(
          tr3('可以，下周看现场。', 'Иә, келесі аптада көреміз.',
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
                    hintText: tr3('写消息', 'Хабар жазу', 'Сообщение',
                        'Message',
                        ky: 'Билдирүү', uz: 'Xabar')))),
        const SizedBox(width: YSpace.sm),
        IconButton.filled(
            key: const Key('preview-chat-send'),
            tooltip: tr3('发送', 'Жіберу', 'Отправить', 'Send',
                ky: 'Жөнөтүү', uz: 'Yuborish'),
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
      (YIcon.foundation, tr3('地基', 'Іргетас', 'Фундамент', 'Foundation', ky: 'Пайдубал', uz: 'Poydevor'), done, t.ok, 3),
      (YIcon.wall, tr3('墙体', 'Қабырға', 'Стены', 'Walls', ky: 'Дубалдар', uz: 'Devorlar'), now, t.warn, 2),
      (YIcon.progress, tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'), later, t.muted, 0),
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
                                    margin: const EdgeInsets.only(
                                        right: YSpace.sm),
                                    decoration: BoxDecoration(
                                        color: t.surface,
                                        borderRadius: BorderRadius.circular(
                                            YRadius.row)),
                                    child: Icon(YIcons.image,
                                        size: 20, color: t.faint)),
                              if (photos == 0)
                                Expanded(child: Text(
                                    tr3('上一步验收后开始', 'Алдыңғы кезең қабылданған соң басталады',
                                        'Начнётся после приёмки предыдущего этапа',
                                        'Starts once the stage before it is checked',
                                        ky: 'Мурунку этап кабыл алынгандан кийин башталат',
                                        uz: 'Oldingi bosqich qabul qilingach boshlanadi'),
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
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
          tr3('做过的房子', 'Салған үйлері', 'Построенные дома',
              'Houses worked on',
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
      Text('★ 4.8 · ${tr3('12 条评价', '12 пікір', '12 отзывов', '12 reviews', ky: '12 пикир', uz: '12 ta sharh')}',
          style: YText.body.copyWith(fontFeatures: YText.tabular)),
    ]));
  }
}
