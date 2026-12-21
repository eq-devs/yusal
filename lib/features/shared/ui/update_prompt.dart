import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/update/store_update.dart';

/// Offers each newer store version in the app's own sheet.
///
/// An optional update waits for the home screen: it never covers a design,
/// a page or a sheet in use, and is offered again on a later return to the
/// app. A required one shows wherever the user is and cannot be closed.
class StoreUpdatePrompt {
  StoreUpdatePrompt(this.updates, this.navigator);

  final StoreUpdates updates;
  final GlobalKey<NavigatorState> navigator;

  bool _open = false;
  // Lives as long as the app.
  // ignore: cancel_subscriptions
  StreamSubscription<StoreRelease>? _sub;

  Future<void> start() async {
    _sub ??= updates.releases.listen(_offer);
    await updates.start();
  }

  Future<void> _offer(StoreRelease release) async {
    final nav = navigator.currentState;
    if (_open || nav == null || !nav.mounted) return;
    if (!release.required && nav.canPop()) return;
    _open = true;
    unawaited(updates.shown());
    try {
      await showStoreUpdate(nav.context, release, onUpdate: updates.openStore);
    } finally {
      _open = false;
    }
  }
}

/// The update sheet: a title, the store's notes if any, Later and Update.
/// A required update has no Later and stays until the user goes to the
/// store.
Future<void> showStoreUpdate(BuildContext context, StoreRelease release,
    {required Future<void> Function() onUpdate}) {
  final required = release.required;
  final title = tr3(
      '有新版本', 'Жаңа нұсқа шықты', 'Вышла новая версия', 'A new version is out',
      ky: 'Жаңы версия чыкты', uz: 'Yangi versiya chiqdi');
  final update = tr3('更新', 'Жаңарту', 'Обновить', 'Update',
      ky: 'Жаңыртуу', uz: 'Yangilash');
  return showMotionSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: !required,
      enableDrag: !required,
      // It opens on its own, not under the user's finger.
      haptic: false,
      builder: (context) => PopScope(
          canPop: !required,
          child: PlatformTheme(
              child: SheetBody(
                  title: title,
                  body: required
                      ? tr3(
                          '这个版本已停用，更新后继续使用。',
                          'Бұл нұсқа енді жұмыс істемейді. Жалғастыру үшін жаңартыңыз.',
                          'Эта версия больше не работает. Обновите, чтобы продолжить.',
                          'This version no longer works. Update to keep going.',
                          ky: 'Бул версия мындан ары иштебейт. Улантуу үчүн жаңыртыңыз.',
                          uz: 'Bu versiya endi ishlamaydi. Davom etish uchun yangilang.')
                      : release.notes,
                  children: [
                required
                    ? _UpdateButton(label: update, onPressed: onUpdate)
                    : SheetAnswers(
                        cancel: tr3('以后', 'Кейін', 'Позже', 'Later',
                            ky: 'Кийин', uz: 'Keyinroq'),
                        ok: update,
                        onOk: () {
                          Navigator.pop(context);
                          unawaited(onUpdate());
                        }),
              ]))));
}

/// The one answer of a required update, in ink like [SheetAnswers]' main
/// one. It stays: the store opens over it.
class _UpdateButton extends StatelessWidget {
  const _UpdateButton({required this.label, required this.onPressed});
  final String label;
  final Future<void> Function() onPressed;
  @override
  Widget build(BuildContext context) {
    final fill = YTokens.of(context).ink;
    return FilledButton(
        style: FilledButton.styleFrom(
            minimumSize: const Size(0, yButton),
            backgroundColor: fill,
            foregroundColor: onFill(fill)),
        onPressed: () {
          Haptic.tap();
          unawaited(onPressed());
        },
        child: Text(label, textAlign: TextAlign.center));
  }
}
