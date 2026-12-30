/// The words in the bubble: the answer, what went wrong, where the sentence
/// is, and what has been noted of the house.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/features/shared/motion/reveal.dart'
    show Glitch, KineticText, ScrambleText, Typewriter;

/// The bubble's line: the assistant's answer is written out ([typed]);
/// what it heard lands word by word ([heard]); the line that says it is
/// working resolves out of noise ([working]); a
/// failure arrives with one short glitch ([failed]); a status line just
/// shows.
Widget answerText(
        {required bool typed,
        required String text,
        bool heard = false,
        bool working = false,
        bool failed = false,
        int? maxLines,
        TextOverflow? overflow,
        TextStyle? style}) =>
    typed
        ? Typewriter(text, maxLines: maxLines, overflow: overflow, style: style)
        : heard
            ? KineticText(text,
                maxLines: maxLines, overflow: overflow, style: style)
            : working
                ? ScrambleText(text,
                    maxLines: maxLines, overflow: overflow, style: style)
                : failed
                    ? Glitch(
                        trigger: text,
                        child: Text(text,
                            maxLines: maxLines,
                            overflow: overflow,
                            style: style))
                    : Text(text,
                        maxLines: maxLines, overflow: overflow, style: style);

/// What to tell the user when a sentence ended with [code].
String voiceFailure(String? code) => switch (code) {
      // The client's own code (an answer that never came, or a timeout)
      // and the session's, for anything else that broke on the way.
      VoiceCodes.network || ApiCodes.network => tr3(
          '现在连不上服务器，请再试一次',
          'Серверге қосылу мүмкін болмады, қайталап көріңіз',
          'Нет связи с сервером, попробуйте ещё раз',
          "Can't reach the server; try again",
          ky: 'Серверге туташуу мүмкүн эмес; кайра аракет кылыңыз',
          uz: 'Serverga ulanib boʻlmadi; qayta urining'),
      ApiCodes.notSignedIn => tr3('请先登录', 'Алдымен жүйеге кіріңіз',
          'Сначала войдите в аккаунт', 'Sign in first',
          ky: 'Адегенде кириңиз', uz: 'Avval kiring'),
      ApiCodes.rateLimited => tr3(
          '用得太频繁了，请稍后再试',
          'Тым жиі, сәл кейінірек көріңіз',
          'Слишком часто, попробуйте чуть позже',
          'Too many tries; try again a bit later',
          ky: 'Аракеттер өтө көп; бир аздан кийин кайталаңыз',
          uz: 'Urinishlar juda koʻp; birozdan keyin qayta urining'),
      ApiCodes.voiceBusy => tr3(
          '语音服务正忙，请稍后再试',
          'Дауыс қызметі бос емес, сәл кейінірек көріңіз',
          'Голосовой сервис занят, попробуйте чуть позже',
          'The voice service is busy; try again a bit later',
          ky: 'Үн кызматы бош эмес; бир аздан кийин кайталаңыз',
          uz: 'Ovoz xizmati band; birozdan keyin qayta urining'),
      VoiceCodes.cancelled => tr3('停下了', 'Тоқтатылды', 'Остановлено', 'Stopped',
          ky: 'Токтотулду', uz: 'Toʻxtatildi'),
      VoiceCodes.tooManySteps => tr3(
          '这句话要做的步骤太多，请分开说',
          'Қадам тым көп, бөліп айтыңыз',
          'Слишком много шагов, скажите по частям',
          'Too many steps; say it in parts',
          ky: 'Кадамдар өтө көп; бөлүп айтыңыз',
          uz: 'Qadamlar juda koʻp; qismlarga boʻlib ayting'),
      _ => tr3('没有成功，请再试一次', 'Сәтсіз болды, қайталап көріңіз',
          'Не получилось, попробуйте ещё раз', "That didn't work; try again",
          ky: 'Болбой калды; кайра аракет кылыңыз',
          uz: 'Boʻlmadi; qayta urining'),
    };

/// Where the sentence in hand is, and how long it has taken once that is
/// long enough to wonder: a whole house takes the assistant a minute or two.
class VoiceProgress extends StatefulWidget {
  const VoiceProgress({super.key, required this.session, this.style});
  final VoiceSession session;
  final TextStyle? style;

  @override
  State<VoiceProgress> createState() => _VoiceProgressState();
}

class _VoiceProgressState extends State<VoiceProgress> {
  late final Timer tick;

  /// Seconds since the sentence in hand began, counted here so the count
  /// follows the app's own clock.
  int seconds = 0;
  DateTime? counting;

  @override
  void initState() {
    super.initState();
    counting = widget.session.started;
    tick = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() {
        if (!identical(counting, widget.session.started)) {
          counting = widget.session.started;
          seconds = 0;
        }
        seconds++;
      });
    });
  }

  @override
  void dispose() {
    tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final where = s.phase == VoicePhase.acting
        ? tr3('正在改图', 'Сызба өзгеріп жатыр', 'Меняю чертёж',
            'Changing the drawing',
            ky: 'Чийме өзгөрүп жатат', uz: 'Chizma oʻzgarmoqda')
        : s.steps.isEmpty
            ? tr3('在想怎么做', 'Ойланып жатыр', 'Думаю', 'Thinking',
                ky: 'Ойлонуп жатат', uz: 'Oʻylayapman')
            : tr3('在看结果', 'Нәтижені қарап жатыр', 'Проверяю результат',
                'Checking the result',
                ky: 'Жыйынтыкты карап жатат', uz: 'Natijani tekshiryapman');
    return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
            seconds < 10
                ? where
                : '$where · ${tr3('$seconds 秒', '$seconds с', '$seconds с', '$seconds s', ky: '$seconds сек', uz: '$seconds s')}',
            key: const Key('voice-progress'),
            style: widget.style));
  }
}

/// What the assistant has noted of the house it is asking about, in one
/// line: "12 × 13 м · 2 қабат · 3 жатын бөлме". Empty when nothing is.
String briefLine(Map<String, Object?> brief) {
  String n(Object? v) =>
      v is num && v == v.roundToDouble() ? '${v.round()}' : '$v';
  final width = brief['width_m'];
  final depth = brief['depth_m'];
  final entrance = switch (brief['entrance']) {
    'north' =>
      tr3('北', 'солтүстік', 'север', 'north', ky: 'түндүк', uz: 'shimol'),
    'east' => tr3('东', 'шығыс', 'восток', 'east', ky: 'чыгыш', uz: 'sharq'),
    'south' => tr3('南', 'оңтүстік', 'юг', 'south', ky: 'түштүк', uz: 'janub'),
    'west' => tr3('西', 'батыс', 'запад', 'west', ky: 'батыш', uz: 'gʻarb'),
    _ => null,
  };
  return [
    if (width != null && depth != null)
      '${n(width)} × ${n(depth)} ${tr3('米', 'м', 'м', 'm', ky: 'м', uz: 'm')}'
    else if (brief['area_m2'] case final area?)
      '${n(area)} ${tr3('平米', 'м²', 'м²', 'm²', ky: 'м²', uz: 'm²')}',
    if (brief['floors'] case final floors?)
      tr3('${n(floors)} 层', '${n(floors)} қабат', 'этажей: ${n(floors)}',
          'floors: ${n(floors)}',
          ky: 'кабаттар: ${n(floors)}', uz: 'qavatlar: ${n(floors)}'),
    if (brief['bedrooms'] case final bedrooms?)
      tr3('${n(bedrooms)} 间卧室', '${n(bedrooms)} жатын бөлме',
          'спален: ${n(bedrooms)}', 'bedrooms: ${n(bedrooms)}',
          ky: 'уктоочу бөлмөлөр: ${n(bedrooms)}',
          uz: 'yotoqxonalar: ${n(bedrooms)}'),
    if (entrance != null)
      tr3('入口朝$entrance', 'кіреберіс: $entrance', 'вход: $entrance',
          'entrance: $entrance',
          ky: 'кире бериш: $entrance', uz: 'kirish: $entrance'),
  ].join(' · ');
}
