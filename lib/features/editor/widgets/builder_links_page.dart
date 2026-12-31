import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/editor/engine/core/analysis/builder_prices.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/repository/share_repository.dart';
import 'package:yusal/features/editor/state/builder_links.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';

String builderPricesTitle() => tr3(
    '施工方报价', 'Құрылысшылардың бағалары', 'Цены строителей', "Builders' prices",
    ky: 'Куруучулардын баалары', uz: 'Quruvchilar narxlari');

/// The house sent to builders as a link, and the prices they sent back.
/// The design tool makes and sends the link ([onSend]) and takes a
/// builder's prices into the estimate ([onUse]); this page shows what
/// came back and switches the link off.
class BuilderLinksPage extends StatefulWidget {
  const BuilderLinksPage(
      {super.key,
      required this.projectId,
      required this.currency,
      required this.fingerprint,
      required this.onSend,
      required this.onUse});
  final String projectId;

  /// What the house is now (`houseFingerprint`): answers on a link with
  /// another are for an older house.
  final String fingerprint;

  /// The money of the estimate.
  final Currency currency;

  /// Sends the link of the house as it is now, making one when [links]
  /// has none for it. [context] is this page's.
  final Future<void> Function(BuildContext context, List<BuilderLink> links)
      onSend;

  /// Puts a builder's prices into the estimate.
  final void Function(BuilderQuote quote) onUse;

  @override
  State<BuilderLinksPage> createState() => _BuilderLinksPageState();
}

class _BuilderLinksPageState extends State<BuilderLinksPage> {
  final refresh = LiveRefresh();

  String get _sendLabel =>
      tr3('发送链接', 'Сілтемені жіберу', 'Отправить ссылку', 'Send the link',
          ky: 'Шилтемени жөнөтүү', uz: 'Havolani yuborish');

  Future<void> _send(List<BuilderLink> links) async {
    await widget.onSend(context, links);
    await refresh();
  }

  Future<void> _switchOff(List<BuilderLink> live) async {
    final yes = await confirmDialog(
        context,
        tr3('关闭链接？', 'Сілтемені өшіру керек пе?', 'Выключить ссылку?',
            'Switch off the link?',
            ky: 'Шилтемени өчүрөсүзбү?', uz: 'Havola oʻchirilsinmi?'),
        body: tr3(
            '施工方将看不到这套房子。',
            'Құрылысшылар үйді енді көрмейді.',
            'Строители больше не увидят дом.',
            'Builders will no longer see the house.',
            ky: 'Куруучулар үйдү мындан ары көрбөйт.',
            uz: 'Quruvchilar uyni endi koʻrmaydi.'),
        ok: tr3('关闭', 'Өшіру', 'Выключить', 'Switch off',
            ky: 'Өчүрүү', uz: 'Oʻchirish'),
        danger: true);
    if (!yes || !mounted) return;
    final repo = context.read(shareRepositoryProvider);
    await attempt(context, () async {
      for (final l in live) {
        await repo.revoke(l.id);
      }
    });
    await refresh();
  }

  String _opened(int opens) => opens == 0
      ? tr3('还没有人打开', 'Әлі ешкім ашқан жоқ', 'Ещё никто не открыл',
          'Not opened yet',
          ky: 'Азырынча эч ким ача элек', uz: 'Hali hech kim ochmadi')
      : tr3('已打开 $opens 次', '$opens рет ашылды', 'Открыта $opens раз',
          'Opened $opens times',
          ky: '$opens жолу ачылды', uz: '$opens marta ochildi');

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    return Live<List<BuilderLink>>(
        refresh: refresh,
        provider: builderLinksProvider(widget.projectId),
        loading: PageScaffold(
            title: builderPricesTitle(), body: const SkeletonList()),
        error: (context, e) => PageScaffold(
            title: builderPricesTitle(),
            body: EmptyState(
                icon: YIcons.offline,
                title: tr3(
                    '没加载出来', 'Жүктелмеді', 'Не загрузилось', "Couldn't load",
                    ky: 'Жүктөлгөн жок', uz: 'Yuklanmadi'),
                action: FilledButton(
                    key: const Key('builder-links-retry'),
                    onPressed: refresh.call,
                    child: Text(retryText)))),
        builder: (context, links) {
          final live = [
            for (final l in links)
              if (!l.revoked) l
          ];
          final quotes = [
            for (final l in links)
              for (final q in l.quotes) (l, q)
          ]..sort((a, b) => b.$2.updatedAt.compareTo(a.$2.updatedAt));
          if (live.isEmpty && quotes.isEmpty) {
            return PageScaffold(
                title: builderPricesTitle(),
                body: EmptyState(
                    icon: YIcons.link,
                    title: tr3(
                        '施工方打开链接，填上价格',
                        'Құрылысшы сілтемені ашып, бағаларын жазады',
                        'Строитель открывает ссылку и вписывает цены',
                        'A builder opens the link and fills in prices',
                        ky: 'Куруучу шилтемени ачып, бааларын жазат',
                        uz: 'Quruvchi havolani ochib, narxlarini yozadi'),
                    action: BusyButton(
                        key: const Key('builder-link-send'),
                        expand: false,
                        icon: YIcons.send,
                        label: _sendLabel,
                        onPressed: () => _send(links))));
          }
          final opens = live.fold(0, (n, l) => n + l.opens);
          return PageScaffold(
              title: builderPricesTitle(),
              bottom: ActionBar(
                  child: BusyButton(
                      key: const Key('builder-link-send'),
                      icon: YIcons.send,
                      label: _sendLabel,
                      onPressed: () => _send(links))),
              body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (live.isNotEmpty)
                      // Side by side where they fit, one over the other
                      // where the text is large.
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          children: [
                            Text(_opened(opens),
                                key: const Key('builder-link-opens'),
                                style: TextStyle(color: t.muted)),
                            TextButton(
                                key: const Key('builder-link-off'),
                                onPressed: () => _switchOff(live),
                                child: Text(tr3('关闭链接', 'Сілтемені өшіру',
                                    'Выключить ссылку', 'Switch off',
                                    ky: 'Шилтемени өчүрүү',
                                    uz: 'Havolani oʻchirish'))),
                          ]),
                    for (final (i, (link, q)) in quotes.indexed) ...[
                      if (i > 0 || live.isNotEmpty) const Divider(height: 1),
                      _Answer(
                          quote: q,
                          lines: link.lines,
                          outdated: link.fingerprint != widget.fingerprint,
                          currency: widget.currency,
                          onUse: () {
                            // Back to the estimate, where the prices now are.
                            widget.onUse(q);
                            closeOwnRoute(context);
                          }),
                    ],
                  ]));
        });
  }
}

/// One builder's answer: who, how much, how much of the list they priced,
/// what they wrote, and the way to take their prices.
class _Answer extends StatelessWidget {
  const _Answer(
      {required this.quote,
      required this.lines,
      required this.outdated,
      required this.currency,
      required this.onUse});
  final BuilderQuote quote;
  final int lines;

  /// Priced for the house as it was before it was changed.
  final bool outdated;
  final Currency currency;
  final VoidCallback onUse;

  String? get _covers => switch (quote.covers) {
        BuilderCovers.labour =>
          tr3('只包工', 'Тек жұмыс', 'Только работа', 'Labour only',
              ky: 'Жумуш гана', uz: 'Faqat ish'),
        BuilderCovers.all => tr3('包工包料', 'Жұмыс пен материал',
            'Работа и материалы', 'Labour and materials',
            ky: 'Жумуш жана материал', uz: 'Ish va materiallar'),
        BuilderCovers.materials => tr3('只供材料', 'Тек материал',
            'Только материалы', 'Materials only',
            ky: 'Материал гана', uz: 'Faqat materiallar'),
        null => null,
      };

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final q = quote;
    final money = q.currency ?? currency;
    final otherMoney = money != currency;
    final priced = q.priced == 0
        ? tr3('只给了总价', 'Тек жалпы баға', 'Только общая сумма', 'One total only',
            ky: 'Жалпы сумма гана', uz: 'Faqat umumiy summa')
        : tr3('报了 ${q.priced} / $lines 项', '${q.priced} / $lines жол бағаланды',
            'Цены на ${q.priced} из $lines', '${q.priced} of $lines priced',
            ky: '${q.priced} / $lines сап бааланды',
            uz: '${q.priced} / $lines qator narxlandi');
    return Padding(
        key: ValueKey('builder-answer-${q.id}'),
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: double.infinity,
              child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  children: [
                    Text(q.name,
                        style: const TextStyle(
                            fontSize: YFont.body, fontWeight: FontWeight.w600)),
                    Text('${currencySymbol(money)}\u00a0${groupDigits(q.total)}',
                        style: const TextStyle(
                            fontSize: YFont.body,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()])),
                  ])),
          const SizedBox(height: 2),
          Text(
              [if (_covers case final c?) c, priced, ago(q.updatedAt, context.now)]
                  .join(' · '),
              style: TextStyle(color: t.muted)),
          if (outdated)
            Text(
                key: ValueKey('builder-answer-old-${q.id}'),
                tr3('报价后房子改过了', 'Бағадан кейін үй өзгерді',
                    'Дом изменился после этой цены',
                    'The house has changed since this price',
                    ky: 'Баадан кийин үй өзгөрдү',
                    uz: 'Narxdan keyin uy oʻzgardi'),
                style: TextStyle(color: t.warn)),
          if (q.phone.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(q.phone),
          ],
          if (q.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(q.note),
          ],
          if (q.prices.isNotEmpty) ...[
            const SizedBox(height: 10),
            OutlinedButton(
                key: ValueKey('builder-answer-use-${q.id}'),
                onPressed: q.covers == null || otherMoney ? null : onUse,
                child: Text(tr3('用这些价格', 'Осы бағаларды қолдану',
                    'Взять эти цены', 'Use these prices',
                    ky: 'Ушул бааларды колдонуу',
                    uz: 'Shu narxlarni qoʻllash'))),
            if (q.covers == null) ...[
              const SizedBox(height: 4),
              Text(
                  tr3(
                      '没说明包不包料，重新发一次链接。',
                      'Бағаға не кіретіні айтылмаған. Сілтемені қайта жіберіңіз.',
                      'Не указано, что входит в цены. Отправьте ссылку заново.',
                      "It doesn't say what the prices include. Send the link again.",
                      ky: 'Баага эмне кирери айтылган эмес. Шилтемени кайра жөнөтүңүз.',
                      uz: 'Narxga nima kirishi aytilmagan. Havolani qayta yuboring.'),
                  style: TextStyle(color: t.muted)),
            ] else if (otherMoney) ...[
              const SizedBox(height: 4),
              Text(
                  tr3(
                      '报价和预算的货币不同。',
                      'Баға мен сметаның валютасы әртүрлі.',
                      'Цены и смета в разных валютах.',
                      'The prices and the estimate are in different currencies.',
                      ky: 'Баа менен сметанын валютасы ар башка.',
                      uz: 'Narxlar va smeta turli valyutada.'),
                  style: TextStyle(color: t.muted)),
            ],
          ],
        ]));
  }
}
