import 'package:flutter/material.dart';
import '../support/mock/backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/main.dart';
import '../support/mock/mock_seed.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/me/page.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/screen.dart';

import '../platform/explore_test.dart' show launch;

void main() {
  final executor = ActionExecutor(appActions, confirm: (_, __) async => true);

  test('every registered action is well formed', () {
    expect(appActions.problems(), isEmpty);
  });

  testWidgets('tabs switch by name and the shell reports the one showing',
      (t) async {
    final (repos, _) = await launch(t, as: SeedIds.owner);
    expect(VoiceScreens.current!.screenId, 'shell.explore');

    Future<ActionResult> run(String id, Map<String, Object?> args,
            {List<Entity> entities = const []}) =>
        executor.run(
            id,
            args,
            ActionContext(
                repos: voiceRepos(repos),
                loggedIn: true,
                entities: entities,
                page: VoiceScreens.current?.context),
            source: Source.voice);

    // Me is not a tab: it opens over the shell.
    expect((await run('nav.tab', {'tab': 'me'})).ok, isTrue);
    await t.pumpAndSettle();
    expect(find.byType(MeSheet), findsOneWidget);
    expect((await run('nav.tab', {'tab': 'explore'})).ok, isTrue);
    await t.pumpAndSettle();
    expect(find.byType(MeSheet), findsNothing);
    expect(VoiceScreens.current!.screenId, 'shell.explore');

    // Opening something on screen by its alias.
    const post = Entity('post', 'post_aigerim', alias: 'p1');
    expect(
        (await run('nav.open', {'kind': 'post', 'ref': 'p9'},
                entities: [post]))
            .code,
        ActionCodes.unknownEntity);
    final opened = await run('nav.open', {'kind': 'post', 'ref': 'p1'},
        entities: [post]);
    expect(opened.changed, ['post_aigerim']);
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    // The page on top has no contract yet, so the shell under it is not
    // offered as the current screen.
    expect(VoiceScreens.current, isNull);

    // A tab by name from a pushed page returns to the shell first.
    expect((await run('nav.tab', {'tab': 'houses'})).ok, isTrue);
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsNothing);
    expect(VoiceScreens.current!.screenId, 'shell.houses');
  });

  testWidgets('a dialog hides the page under it from voice', (t) async {
    await launch(t, as: SeedIds.owner);
    showDialog<void>(
        context: appNavigator.currentContext!,
        builder: (_) => const AlertDialog(title: Text('?')));
    await t.pumpAndSettle();
    expect(VoiceScreens.current, isNull);

    appNavigator.currentState!.pop();
    await t.pumpAndSettle();
    expect(VoiceScreens.current!.screenId, 'shell.explore');
  });
}
