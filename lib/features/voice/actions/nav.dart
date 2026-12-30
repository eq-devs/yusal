import 'package:flutter/widgets.dart';

import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/screen.dart';

/// Implemented by the app shell so navigation can switch its tabs.
abstract interface class ShellTabs {
  void goTab(int tab);

  /// Opens Me, which is not a tab.
  void openMe();
}

/// The shell's tabs in order, then Me.
const _tabs = ['houses', 'explore', 'me'];

/// Moving around the app by name.
final navActions = [
  AppAction(
    id: 'nav.tab',
    title: const L3(
        '切换主页面', 'Негізгі бетке өту', 'Перейти на вкладку', 'Go to a tab',
        ky: 'Өтмөккө өтүү', uz: 'Boʻlimga oʻtish'),
    examples: const L3('打开我的家', 'Үйімді аш', 'Открой мой дом', 'Open my home',
        ky: 'Үйүмдү ач', uz: 'Uyimni och'),
    params: const {'tab': Param.choice(_tabs)},
    risk: Risk.read,
    run: (ctx, args) async {
      final shell = VoiceScreens.mounted.whereType<ShellTabs>().firstOrNull;
      if (shell == null) {
        return const ActionResult.fail(ActionCodes.notAvailable);
      }
      Navigator.of((shell as State).context).popUntil((r) => r.isFirst);
      final tab = args.choice('tab');
      if (tab == 'me') {
        shell.openMe();
      } else {
        shell.goTab(_tabs.indexOf(tab));
      }
      return const ActionResult.ok();
    },
  ),
  AppAction(
    id: 'nav.open',
    title: const L3('打开一项内容', 'Нысанды ашу', 'Открыть объект', 'Open an item',
        ky: 'Нерсени ачуу', uz: 'Elementni ochish'),
    examples: const L3(
        '打开这栋房子', 'Осы үйді аш', 'Открой этот дом', 'Open this house',
        ky: 'Бул үйдү ач', uz: 'Bu uyni och'),
    params: {
      'kind': const Param.choice(['post']),
      'ref': const Param.text(),
    },
    risk: Risk.read,
    run: (ctx, args) async {
      final page = ctx.page;
      final kind = args.choice('kind');
      final entity = ctx.find(kind, args.text('ref'));
      if (entity == null) {
        return const ActionResult.fail(ActionCodes.unknownEntity,
            say: {'param': 'ref'});
      }
      if (page == null) {
        return const ActionResult.fail(ActionCodes.notAvailable);
      }
      // Not awaited: the future completes when the opened page closes.
      openRef(page, RefType.values.byName(kind), entity.id);
      return ActionResult.ok(changed: [entity.id]);
    },
  ),
];
