import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/saving_plan.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/settings/settings.dart';

/// Building out of monthly savings: which year the roof is on, and what is
/// built each year. What the family puts aside stays on this phone; it is
/// not part of the design, which may be shared.
extension CostSavingPlanPart on HouseEditorState {
  String get savingPlanTitle =>
      tr3('攒钱建房', 'Жинап салу', 'Строить на накопления', 'Build as you save',
          ky: 'Чогултуп куруу', uz: 'Yigʻib qurish');

  String get _paceKey => 'saving_pace_${widget.entry.id}';

  /// What was said, when it was in the money the house is priced in.
  SavingPace? get pace =>
      savingPace?.currency == estimate.currency ? savingPace : null;

  Future<void> loadSavingPace() async {
    savingPaceRead = true;
    final prefs = await SharedPreferences.getInstance();
    SavingPace? kept;
    try {
      kept =
          SavingPace.fromJson(jsonDecode(prefs.getString(_paceKey) ?? 'null'));
    } on FormatException {
      // What cannot be read was never said.
    }
    if (mounted && kept != null && savingPace == null) {
      update(() => savingPace = kept);
    }
  }

  Future<void> _keepPace({int? monthly, int? funds}) async {
    final was = savingPace;
    final next = SavingPace(
        monthly: monthly ?? pace?.monthly ?? 0,
        funds: funds ?? pace?.funds ?? 0,
        currency: estimate.currency);
    update(() => savingPace = next);
    var kept = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      kept = await prefs.setString(_paceKey, jsonEncode(next.toJson()));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'saving_pace.store');
    }
    if (kept || !mounted) return;
    update(() => savingPace = was);
    notify(tr3('没有存下来，请再试一次', 'Сақталмады, қайталап көріңіз',
        'Не сохранено, попробуйте ещё раз', "It wasn't kept; try again",
        ky: 'Сакталган жок, кайра аракет кылыңыз',
        uz: 'Saqlanmadi, qaytadan urinib koʻring'));
  }

  String get _monthlyName => tr3('每月能攒多少', 'Айына қанша жинайсыз',
      'Сколько откладываете в месяц', 'What you put aside a month',
      ky: 'Айына канча чогултасыз', uz: 'Oyiga qancha yigʻasiz');

  Future<void> _askMonthly() async {
    final v = await askAmount(_monthlyName, pace?.monthly ?? 0);
    if (v != null && v >= 0) await _keepPace(monthly: v.round());
  }

  Future<void> _askFunds() async {
    final v = await askAmount(_fundsName, pace?.funds ?? 0);
    if (v != null && v >= 0) await _keepPace(funds: v.round());
  }

  String get _fundsName => tr3('已经攒了多少', 'Қазір қанша жиналды',
      'Сколько уже накоплено', 'Put aside already',
      ky: 'Азыр канча чогулду', uz: 'Hozir qancha yigʻilgan');

  /// The way in, beside what the family means to spend.
  Widget savingPlanRow() => factRow(
      savingPlanTitle,
      switch (_plan()?.roofed) {
        final DateTime d => _roofedIn(d),
        _ => '',
      },
      key: const Key('cost-saving-plan'),
      onTap: () => openCostPage('saving'));

  SavingPlan? _plan() {
    if (!savingPaceRead) loadSavingPace();
    final p = pace;
    if (p == null || p.monthly == 0 && p.funds == 0) return null;
    return savingPlan(journeyFor(0).stops,
        monthly: p.monthly,
        funds: p.funds,
        today: DateTime.parse('${marketDay()}T00:00:00Z'),
        schedule: history.present.extras.schedule);
  }

  String _month(DateTime d) =>
      tr3('${d.year} 年 ${d.month} 月', _dotted(d), _dotted(d), _dotted(d),
          ky: _dotted(d), uz: _dotted(d));
  String _dotted(DateTime d) => '${'${d.month}'.padLeft(2, '0')}.${d.year}';

  String _months(DateTime a, DateTime b) =>
      '${'${a.month}'.padLeft(2, '0')}–${_dotted(b)}';

  String _roofedIn(DateTime d) => tr3('${d.year} 年封顶', 'Шатыр: ${d.year} ж.',
      'Крыша: ${d.year} г.', 'Roof on in ${d.year}',
      ky: 'Чатыр: ${d.year}-ж.', uz: 'Tom: ${d.year}-y.');

  /// From the month it starts to the month it ends; the year is that of the
  /// heading it stands under, unless it ends in another.
  String _span(SavingStep s) {
    // It is finished by [SavingStep.end], so that day is not worked.
    final last = s.end.subtract(const Duration(days: 1));
    if (s.start.year != last.year)
      return '${_month(s.start)} – ${_month(last)}';
    if (s.start.month == last.month) return _month(s.start);
    return tr3('${s.start.month}–${last.month} 月', _months(s.start, last),
        _months(s.start, last), _months(s.start, last),
        ky: _months(s.start, last), uz: _months(s.start, last));
  }

  Widget savingPlanPage() {
    final t = Tokens.of(context);
    final cur = estimate.currency;
    final p = pace;
    final plan = _plan();
    final small = TextStyle(fontSize: 14, height: 1.4, color: t.muted);
    final missing = estimate.missing.length;
    return costPageList('saving', [
      ...pageRows([
        factRow(_monthlyName, p == null ? notSaid : costCash(p.monthly, cur),
            key: const Key('saving-monthly'), onTap: _askMonthly),
        factRow(_fundsName, p == null ? notSaid : costCash(p.funds, cur),
            key: const Key('saving-funds'), onTap: _askFunds),
      ]),
      if (plan != null) ...[
        Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Text(
                switch (plan.roofed) {
                  final DateTime d => _roofedIn(d),
                  _ when plan.complete => tr3(
                      '${_month(plan.done!)}完工',
                      'Бітеді: ${_month(plan.done!)}',
                      'Готово: ${_month(plan.done!)}',
                      'Done ${_month(plan.done!)}',
                      ky: 'Бүтөт: ${_month(plan.done!)}',
                      uz: 'Bitadi: ${_month(plan.done!)}'),
                  _ => tr3(
                      '这样攒还盖不到封顶',
                      'Бұлай жинағанда шатырға жетпейді',
                      'Так до крыши не накопить',
                      'At this pace the roof is out of reach',
                      ky: 'Мынтип чогултканда чатырга жетпейт',
                      uz: 'Bunday yigʻishda tomga yetmaydi'),
                },
                key: const Key('saving-roofed'),
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: plan.roofed == null && !plan.complete
                        ? t.warnText
                        : t.ink))),
        if (plan.roofed != null)
          Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                  plan.complete
                      ? tr3(
                          '${_month(plan.done!)}全部完工',
                          'Толық бітеді: ${_month(plan.done!)}',
                          'Весь дом: ${_month(plan.done!)}',
                          'All done ${_month(plan.done!)}',
                          ky: 'Толук бүтөт: ${_month(plan.done!)}',
                          uz: 'Toʻliq bitadi: ${_month(plan.done!)}')
                      : tr3(
                          '钱还不够全部完工',
                          'Үйді толық бітіруге жетпейді',
                          'На весь дом не хватит',
                          'Not enough to finish the house',
                          ky: 'Үйдү толук бүтүрүүгө жетпейт',
                          uz: 'Uyni toʻliq bitirishga yetmaydi'),
                  key: const Key('saving-done'),
                  style: TextStyle(fontSize: 16, color: t.muted))),
        for (final MapEntry(key: year, value: steps) in plan.years.entries) ...[
          pageHeading('$year',
              value: costCash(steps.fold(0.0, (v, s) => v + s.amount), cur)),
          ...pageRows([
            for (final s in steps)
              moneyRow(
                  key: ValueKey('saving-step-${s.stage}'),
                  name: costStageName(s.stage),
                  about: _span(s),
                  amount: costCash(s.amount, cur)),
          ]),
        ],
        const SizedBox(height: 14),
        if (plan.foundationWinters)
          warnLine(
              tr3(
                  '地基要空着过冬：先回填，再盖好防冻。',
                  'Іргетас қысты бос өткізеді: көміп, аяздан жабыңыз.',
                  'Фундамент зимует без стен: засыпьте пазухи и укройте от мороза.',
                  'The foundation stands a winter bare: backfill it and cover it from frost.',
                  ky: 'Пайдубал кышты бош өткөрөт: көмүп, үшүктөн жабыңыз.',
                  uz: 'Poydevor qishni boʻsh oʻtkazadi: koʻmib, sovuqdan yoping.'),
              key: const Key('saving-foundation')),
        if (plan.openWinter)
          warnLine(
              tr3(
                  '墙和屋顶一季干不完，入冬前封不了顶。',
                  'Қабырға мен шатыр бір маусымға сыймайды, қысқа дейін жабылмайды.',
                  'Стены и крыша не укладываются в один сезон: до зимы не закрыть.',
                  'Walls and roof do not fit in one season, so the winter comes first.',
                  ky: 'Дубал менен чатыр бир мезгилге батпайт, кышка чейин жабылбайт.',
                  uz: 'Devor va tom bir mavsumga sigʻmaydi, qishgacha yopilmaydi.'),
              key: const Key('saving-open-winter')),
        if (missing > 0)
          warnLine(
              tr3(
                  '$missing 样还没有价格，没算进去',
                  'Бағасы жоқ $missing материал есепке кірмеді',
                  'Без цены и не учтено: $missing',
                  '$missing without a price, not counted',
                  ky: 'Баасы жок $missing материал эсепке кирген жок',
                  uz: 'Narxi yoʻq $missing ta material hisobga kirmadi'),
              key: const Key('saving-missing')),
        Text(
            tr3(
                '按今天的价格。室外的活排在 ${buildingSeason.from}–${buildingSeason.to} 月。',
                'Бүгінгі бағамен. Сырттағы жұмыс ${buildingSeason.from}–${buildingSeason.to} айларда.',
                'По сегодняшним ценам. Наружные работы: месяцы ${buildingSeason.from}–${buildingSeason.to}.',
                "At today's prices. Outdoor work runs from month ${buildingSeason.from} to ${buildingSeason.to}.",
                ky: 'Бүгүнкү баа менен. Сырткы иштер ${buildingSeason.from}–${buildingSeason.to}-айларда.',
                uz: 'Bugungi narxda. Tashqi ishlar ${buildingSeason.from}–${buildingSeason.to}-oylarda.'),
            style: small),
      ],
    ]);
  }
}
