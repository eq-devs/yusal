/// What the assistant asks before it acts: go ahead, or take something away?
library;

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/voice/voice_settings.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/executor.dart';

bool _asking = false;

/// Whether what the user says and the design on screen may go to the
/// assistant's AI model: asked until they agree, then never again. False
/// for "not now", for a tap beside the dialog, and while it is already up.
Future<bool> voiceConsent(BuildContext context) async {
  final settings = VoiceSettings.instance;
  if (settings.consented) return true;
  if (_asking) return false;
  _asking = true;
  try {
    final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                key: const Key('voice-consent'),
                scrollable: true,
                title: Text(tr3(
                    '使用语音助手？',
                    'Дауыстық көмекшіні қосасыз ба?',
                    'Включить голосового помощника?',
                    'Use the voice assistant?',
                    ky: 'Үн жардамчысын колдоносузбу?',
                    uz: 'Ovozli yordamchidan foydalanasizmi?')),
                content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          tr3(
                              '你的请求（文字）和屏幕上的设计会发给美国的 Anthropic 公司（Claude AI）。录音只发到我们的服务器，不保存。文字和设计我们会保存。',
                              'Сұрауыңыздың мәтіні мен экрандағы жоба АҚШ-тағы Anthropic компаниясына (Claude AI) жіберіледі. Дауыс жазбасы тек біздің серверге барады, сақталмайды. Мәтін мен жобаны сақтаймыз.',
                              'Текст вашей просьбы и проект на экране отправляются в США, компании Anthropic (Claude AI). Запись голоса идёт только на наш сервер и не хранится. Текст и проект мы сохраняем.',
                              'The text of your request and the design on screen go to Anthropic (Claude AI) in the USA. The voice recording goes only to our server and is not kept. We keep the text and the design.',
                              ky: 'Сурооңуздун тексти жана экрандагы долбоор АКШдагы Anthropic компаниясына (Claude AI) жөнөтүлөт. Үн жазуусу биздин серверге гана барат, сакталбайт. Текстти жана долбоорду сактайбыз.',
                              uz: 'Soʻrovingiz matni va ekrandagi loyiha AQShdagi Anthropic kompaniyasiga (Claude AI) yuboriladi. Ovoz yozuvi faqat serverimizga boradi va saqlanmaydi. Matn va loyihani saqlaymiz.'),
                          key: const Key('voice-consent-text')),
                      TextButton(
                          key: const Key('voice-consent-policy'),
                          style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(44, 44)),
                          onPressed: () => openLink(privacyPolicyUrl),
                          child: Text(tr3(
                              '隐私政策',
                              'Құпиялылық саясаты',
                              'Политика конфиденциальности',
                              'Privacy policy',
                              ky: 'Купуялык саясаты',
                              uz: 'Maxfiylik siyosati'))),
                    ]),
                actions: [
                  TextButton(
                      key: const Key('voice-consent-no'),
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(tr3(
                          '暂不', 'Қазір емес', 'Не сейчас', 'Not now',
                          ky: 'Азыр эмес', uz: 'Hozir emas'))),
                  FilledButton(
                      key: const Key('voice-consent-yes'),
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(tr3(
                          '同意', 'Келісемін', 'Разрешить', 'Agree',
                          ky: 'Макулмун', uz: 'Roziman'))),
                ]));
    if (yes != true) return false;
    settings.setConsented(true);
    return true;
  } finally {
    _asking = false;
  }
}

/// Asks before an outbound action runs, and before a design change when
/// the user asked to be asked. Never confirms by itself. The first change
/// voice makes asks too, and the answer is the user's choice from then on.
Future<bool> confirmAction(
    BuildContext context, AppAction action, Args args) async {
  final lang = appLang;
  final settings = VoiceSettings.instance;
  final first = action.risk == Risk.undoable && !settings.askChosen;
  final what = _describe(action, args);
  final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
              key: const Key('voice-confirm'),
              title: Text(action.title.of(lang)),
              content: Text(what ??
                  (action.risk == Risk.outbound
                      ? tr3(
                          '确认后才会执行。',
                          'Растасаңыз ғана орындалады.',
                          'Выполнится только после подтверждения.',
                          'Runs only after you confirm.',
                          ky: 'Сиз ырастагандан кийин гана аткарылат.',
                          uz: 'Faqat siz tasdiqlagandan keyin bajariladi.')
                      : tr3(
                          '确认后才会改图。',
                          'Растасаңыз ғана сызба өзгереді.',
                          'Чертёж изменится только после подтверждения.',
                          'The drawing changes only after you confirm.',
                          ky: 'Сиз ырастагандан кийин гана чийме өзгөрөт.',
                          uz: 'Chizma faqat siz tasdiqlagandan keyin oʻzgaradi.'))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(cancelText)),
                // The first time: go ahead either way, and keep asking or
                // stop asking from now on.
                if (first)
                  TextButton(
                      key: const Key('voice-ask-always'),
                      onPressed: () {
                        settings.setAskBeforeChanges(true);
                        Navigator.pop(context, true);
                      },
                      child: Text(tr3('改，以后先问我', 'Өзгерт, келесіде сұра',
                          'Да, но спрашивай', 'Yes, but ask me',
                          ky: 'Ооба, бирок сура', uz: 'Ha, lekin soʻra'))),
                FilledButton(
                    key: const Key('voice-confirm-yes'),
                    onPressed: () {
                      if (first) settings.setAskBeforeChanges(false);
                      Navigator.pop(context, true);
                    },
                    child: Text(first
                        ? tr3('改，以后直接改', 'Өзгерт, сұрамай-ақ',
                            'Да, не спрашивай', 'Yes, just do it',
                            ky: 'Ооба, сурабай эле', uz: 'Ha, soʻramay')
                        : tr3('确认', 'Растау', 'Подтвердить', 'Confirm',
                            ky: 'Ырастоо', uz: 'Tasdiqlash'))),
              ]));
  return yes ?? false;
}

/// What the call would change, or null where the title says it all.
String? _describe(AppAction action, Args args) {
  try {
    final text = action.describe?.call(args);
    return text == null || text.trim().isEmpty ? null : text;
  } on Object catch (e) {
    if (kDebugMode) debugPrint('describe ${action.id}: $e');
    return null;
  }
}

/// Says what a call would take away, whatever the user's setting, and
/// offers the way that keeps it first where there is one.
Future<Heed> warnAction(
    BuildContext context, AppAction action, Args args, Caution caution) async {
  final colors = Theme.of(context).colorScheme;
  final what = _describe(action, args);
  final instead = caution.instead;
  final lost = instead == null
      ? tr3('会删掉：', 'Жойылады: ', 'Удалится: ', 'This removes ',
          ky: 'Өчүрүлөт: ', uz: 'Oʻchiriladi: ')
      : tr3('会换掉：', 'Ауыстырылады: ', 'Заменится: ', 'This replaces ',
          ky: 'Алмаштырылат: ', uz: 'Almashtiriladi: ');
  final heed = await showDialog<Heed>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
              key: const Key('voice-warn'),
              title: Text(action.title.of(appLang)),
              content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (what != null)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(what)),
                    Text('$lost${caution.lost}',
                        key: const Key('voice-warn-lost'),
                        style: TextStyle(color: colors.error)),
                  ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, Heed.cancel),
                    child: Text(cancelText)),
                if (instead != null) ...[
                  TextButton(
                      key: const Key('voice-warn-proceed'),
                      style:
                          TextButton.styleFrom(foregroundColor: colors.error),
                      onPressed: () => Navigator.pop(context, Heed.proceed),
                      child: Text(tr3('换掉', 'Ауыстыру', 'Заменить', 'Replace',
                          ky: 'Алмаштыруу', uz: 'Almashtirish'))),
                  FilledButton(
                      key: const Key('voice-warn-instead'),
                      onPressed: () => Navigator.pop(context, Heed.instead),
                      child: Text(instead)),
                ] else
                  FilledButton(
                      key: const Key('voice-warn-proceed'),
                      style: FilledButton.styleFrom(
                          backgroundColor: colors.error,
                          foregroundColor: colors.onError),
                      onPressed: () => Navigator.pop(context, Heed.proceed),
                      child: Text(tr3('删掉', 'Жою', 'Удалить', 'Remove',
                          ky: 'Өчүрүү', uz: 'Oʻchirish'))),
              ]));
  return heed ?? Heed.cancel;
}
