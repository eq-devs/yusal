import 'dart:convert';
import '../support/mock/backend.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/actions/guide.dart';
import 'package:yusal/features/voice/state/registry.dart';

const _name = L3('动作', 'Әрекет', 'Действие', 'Action');

AppAction action(String id,
        {L3 title = _name,
        L3 examples = _name,
        Risk risk = Risk.read,
        Map<String, Param> params = const {},
        bool Function(ActionContext)? when}) =>
    AppAction(
        id: id,
        title: title,
        examples: examples,
        risk: risk,
        params: params,
        when: when,
        run: (_, __) async => const ActionResult.ok());

void main() {
  test('a well-formed registry has no problems', () {
    final registry = ActionRegistry([
      action('demand.pause', params: const {'demand': Param.entity('demand')}),
      action('design.add_window', params: const {
        'side': Param.choice(['north'])
      }),
    ]);
    expect(registry.problems(), isEmpty);
    expect(registry['demand.pause']!.id, 'demand.pause');
    expect(registry['nope'], isNull);
  });

  test('the same id cannot be registered twice', () {
    expect(() => ActionRegistry([action('a.b'), action('a.b')]),
        throwsArgumentError);
  });

  test('problems names every malformed action', () {
    final registry = ActionRegistry([
      action('Pause'),
      action('a.title', title: const L3('暂停', '', 'Пауза', 'Pause')),
      action('a.examples', examples: const L3('暂停', 'Тоқтат', ' ', 'Pause')),
      action('a.param', params: const {'Wall Id': Param.text()}),
      action('a.choice', params: const {'side': Param.choice([])}),
    ]);
    expect(registry.problems(), [
      'Pause: id is not dotted lower case',
      'a.title: title lacks a language',
      'a.examples: examples lack a language',
      'a.param: param Wall Id is not lower case',
      'a.choice: param side has no choices',
    ]);
  });

  test('voice is offered what is available and not touch-only', () {
    final registry = ActionRegistry([
      action('a.always'),
      action('a.manual', risk: Risk.manual),
      action('a.logged_in', when: (ctx) => ctx.loggedIn),
      action('a.room', when: (ctx) => ctx.has('room')),
    ]);
    final repos = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        seed: false);
    List<String> offered(ActionContext ctx) =>
        [for (final a in registry.offered(ctx)) a.id];

    expect(offered(ActionContext(repos: voiceRepos(repos), loggedIn: false)),
        ['a.always']);
    expect(
        offered(ActionContext(
            repos: voiceRepos(repos),
            loggedIn: true,
            entities: const [Entity('room', 'id', alias: 'r1')])),
        ['a.always', 'a.logged_in', 'a.room']);
  });

  test('tool definitions carry the argument schema and skip touch-only', () {
    final tools = ActionRegistry([
      action('a.b', risk: Risk.outbound, params: const {
        'room': Param.entity('room'),
        'side': Param.choice(['north', 'south'], optional: true),
        'width': Param.number(optional: true),
      }),
      action('a.manual', risk: Risk.manual),
    ]).tools();
    expect(tools.map((t) => t['name']), ['a.b']);
    expect(tools.single['risk'], 'outbound');
    expect(tools.single['parameters'], {
      'type': 'object',
      'properties': {
        'room': {'type': 'string', 'entity': 'room'},
        'side': {
          'type': 'string',
          'enum': ['north', 'south']
        },
        'width': {'type': 'number'},
      },
      'required': ['room'],
    });
  });

  test('the model is told what every action does and what it is given', () {
    final offered = {
      for (final a in appActions.all)
        if (a.risk != Risk.manual) a.id: a
    };
    expect(guides.keys.toSet(), offered.keys.toSet());
    for (final MapEntry(key: id, value: a) in offered.entries) {
      final g = guides[id]!;
      expect(RegExp(r'[.](\s|$)').allMatches(g.text).length,
          greaterThanOrEqualTo(3),
          reason: '$id: what it does, when, when not, what it returns');
      expect(g.params.keys.toSet(), a.params.keys.toSet(), reason: id);
      expect({...?g.example?.keys}.difference(a.params.keys.toSet()), isEmpty,
          reason: id);
      for (final MapEntry(:key, value: p) in a.params.entries) {
        if (key.endsWith('_mm') || key.endsWith('_sqm')) {
          expect(g.params[key],
              matches(RegExp('millimetre|square metre|size|far|^its ')),
              reason: '$id.$key has a unit');
        }
        if (g.example != null && !p.optional) {
          expect(g.example, contains(key), reason: '$id: example');
        }
      }
    }
  });

  // The AI gateway loads docs/voice_tools.json. After changing an action,
  // rewrite it with: UPDATE_VOICE_TOOLS=1 flutter test test/voice/registry_test.dart
  test("docs/voice_tools.json matches the app's actions", () {
    final file = File('docs/voice_tools.json');
    final now =
        '${const JsonEncoder.withIndent('  ').convert(appActions.tools(guides))}\n';
    if (Platform.environment['UPDATE_VOICE_TOOLS'] == '1') {
      file.writeAsStringSync(now);
    }
    expect(file.readAsStringSync(), now);
  });
}
