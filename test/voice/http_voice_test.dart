import 'dart:convert';
import '../support/test_scope.dart';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/voice/voice_settings.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VoiceSettings.instance.consented = true;
  });

  http.Response json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status,
          headers: {'content-type': 'application/json'});

  test('a sentence and its results go to /client/voice and its /results',
      () async {
    final seen = <(String, Map<String, dynamic>)>[];
    final api = TestHttp('https://api.test', client: MockClient((r) async {
      seen.add((r.url.path, jsonDecode(r.body) as Map<String, dynamic>));
      return json({
        'success': true,
        'data': r.url.path == '/client/voice'
            ? {
                'reply': '',
                'events': [
                  {
                    'type': 'run_actions',
                    'turn_id': 't1',
                    'calls': [
                      {'id': 'c1', 'action': 'design.add_floor', 'args': {}}
                    ]
                  }
                ]
              }
            : {'reply': 'Қабат қосылды.', 'events': []}
      });
    }));

    final first = await api.voice.say(
        sessionId: 's1',
        text: 'бір қабат қос',
        spoken: true,
        context: {'screen': 'editor.plan'});
    expect(
        (first.turnId, first.calls.single.action), ('t1', 'design.add_floor'));
    final last = await api.voice.results(turnId: 't1', results: [
      {'id': 'c1', 'ok': true}
    ], context: {
      'screen': 'editor.plan'
    });
    expect((last.turnId, last.reply), (null, 'Қабат қосылды.'));

    expect(seen.map((s) => s.$1), ['/client/voice', '/client/voice/results']);
    expect(seen.first.$2, {
      'session_id': 's1',
      'text': 'бір қабат қос',
      'input': 'voice',
      'context': {'screen': 'editor.plan'}
    });
    expect(seen.last.$2['turn_id'], 't1');
    expect(seen.last.$2['results'], [
      {'id': 'c1', 'ok': true}
    ]);
  });

  test('no voice request of any kind leaves before the user agrees', () async {
    VoiceSettings.instance.consented = false;
    final sent = <String>[];
    final api = TestHttp('https://api.test', client: MockClient((r) async {
      sent.add(r.url.path);
      return json({
        'success': true,
        'data': {'reply': '', 'text': '', 'events': []}
      });
    }));
    final calls = <String, Future<Object?> Function()>{
      'say': () => api.voice
          .say(sessionId: 's', text: 'x', spoken: true, context: {}),
      'results': () =>
          api.voice.results(turnId: 't', results: [], context: {}),
      'transcribe': () => api.voice.transcribe(Uint8List(4)),
      'synthesize': () => api.voice.synthesize('Сәлем'),
    };
    for (final MapEntry(key: name, value: call) in calls.entries) {
      await expectLater(call(), throwsStateError, reason: name);
    }
    expect(sent, isEmpty);
    // The same calls go once they agreed.
    VoiceSettings.instance.consented = true;
    for (final call in calls.values) {
      await call();
    }
    expect(sent, hasLength(4));
  });

  test('a refusal from the server keeps its code', () async {
    final api = TestHttp('https://api.test',
        client: MockClient((_) async => json(
            {'success': false, 'code': 'RATE_LIMITED', 'msg': 'slow down'},
            429)));
    await expectLater(
        api.voice.say(sessionId: 's', text: 'x', spoken: false, context: {}),
        throwsA(
            isA<ApiFailure>().having((e) => e.code, 'code', 'RATE_LIMITED')));
  });

  test('a recording goes up as raw bytes and its text comes back', () async {
    final api = TestHttp('https://api.test', client: MockClient((r) async {
      if (r.url.path == '/client/voice/transcribe') {
        expect(r.headers['Content-Type'], 'application/octet-stream');
        expect(r.bodyBytes, [82, 73, 70, 70]);
        return json({
          'success': true,
          'data': {'text': 'бір қабат қос'}
        });
      }
      fail('unexpected ${r.url.path}');
    }));
    expect(await api.voice.transcribe(Uint8List.fromList([82, 73, 70, 70])),
        'бір қабат қос');
  });

  test('a busy speech service is a failure with its code', () async {
    final api = TestHttp('https://api.test',
        client: MockClient((_) async => json(
            {'success': false, 'code': 'VOICE_BUSY', 'msg': 'busy'}, 503)));
    final busy =
        throwsA(isA<ApiFailure>().having((e) => e.code, 'code', 'VOICE_BUSY'));
    await expectLater(api.voice.transcribe(Uint8List(4)), busy);
  });
}
