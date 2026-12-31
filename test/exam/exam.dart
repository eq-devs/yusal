import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/model/names.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/backend.dart';
import '../support/mock/mock_backend.dart';
import 'house_facts.dart';
import 'judge.dart';

/// One case of the exam. docs/ai/exam.md says how to write one.
class ExamCase {
  ExamCase(Map<String, dynamic> j, {this.sealed = false})
      : id = j['id'] as String,
        lang = j['lang'] as String,
        tags = {...(j['tags'] as List? ?? const []).cast<String>()},
        house = j['house'] as String? ?? 'kz',
        start = _calls(j['start']),
        say = (j['say'] as List).cast<String>(),
        want = {...(j['want'] as List).cast<String>()},
        accept = [for (final a in j['accept'] as List? ?? const []) _calls(a)],
        loose = {...(j['loose'] as List? ?? const []).cast<String>()},
        needs = (j['needs'] as List? ?? const []).cast<String>(),
        numbers = j['numbers'] as bool? ?? false,
        decline = j['decline'] as bool? ?? false;

  final String id;
  final String lang;
  final String house;

  /// Nothing of the case may be printed.
  final bool sealed;
  final Set<String> tags;
  final Set<String> want;
  final Set<String> loose;
  final List<(String, Map<String, Object?>)> start;
  final List<String> say;
  final List<String> needs;
  final List<List<(String, Map<String, Object?>)>> accept;
  final bool numbers;
  final bool decline;

  static List<(String, Map<String, Object?>)> _calls(Object? list) => [
        for (final c in list as List? ?? const [])
          (
            (c as List)[0] as String,
            c.length > 1 ? (c[1] as Map).cast<String, Object?>() : const {}
          )
      ];

  static List<ExamCase> load(String path) => [
        for (final j in jsonDecode(File(path).readAsStringSync()) as List)
          ExamCase((j as Map).cast<String, dynamic>(),
              sealed: path.endsWith('sealed.json'))
      ];
}

/// One house of the exam, with ids that never change: new0, new1…
HouseDocument examHouse(String kind) {
  var n = 0;
  String id() => 'new${n++}';
  const at = '2026-12-31T00:00:00Z';
  return switch (kind) {
    'kz' => createKazakhTemplate(at, id),
    'blank' => createHouse(
        name: 'x',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: at,
        newId: id),
    _ => createTemplate(kind, at, id),
  };
}

/// What answers the sentences: a gateway, or in the exam's own tests a
/// script.
abstract class ExamBackend implements VoiceBackend {
  /// What the gateway said of tokens since the last call of this.
  List<Map<String, Object?>> takeUsage() => const [];

  /// Questions asked with options.
  bool askedLast = false;
}

/// Talks to a running cmd/gateway as yusal-api does.
class GatewayBackend extends ExamBackend {
  GatewayBackend(this.url, this.key, this.user);
  final String url;
  final String key;
  final String user;
  final _http = HttpClient();
  final _usage = <Map<String, Object?>>[];

  @override
  List<Map<String, Object?>> takeUsage() {
    final u = [..._usage];
    _usage.clear();
    return u;
  }

  Future<VoiceTurn> _post(String path, Map<String, Object?> body) async {
    final req = await _http.postUrl(Uri.parse('$url$path'));
    req.headers
      ..set('authorization', 'Bearer $key')
      ..contentType = ContentType.json;
    req.add(utf8.encode(jsonEncode({'user_id': user, ...body})));
    final res = await req.close().timeout(const Duration(seconds: 150));
    final text = await utf8.decodeStream(res);
    if (res.statusCode != 200) {
      throw HttpException('${res.statusCode} $text');
    }
    final json = jsonDecode(text) as Map<String, dynamic>;
    _usage.addAll([
      for (final u in json['usage'] as List? ?? const [])
        (u as Map).cast<String, Object?>()
    ]);
    askedLast = (json['events'] as List? ?? const [])
        .any((e) => (e as Map)['type'] == 'options');
    return VoiceTurn.fromJson(json);
  }

  @override
  Future<VoiceTurn> say(
          {required String sessionId,
          required String text,
          required bool spoken,
          required Map<String, Object?> context}) =>
      _post('/v1/chat', {
        'session_id': sessionId,
        'text': text,
        'input': spoken ? 'voice' : 'text',
        'context': context
      });

  @override
  Future<VoiceTurn> results(
          {required String turnId,
          required List<Map<String, Object?>> results,
          required Map<String, Object?> context}) =>
      _post('/v1/tool_results',
          {'turn_id': turnId, 'results': results, 'context': context});
}

/// What a case came to.
class ExamRow {
  ExamRow(this.c, this.verdict, this.why, this.reply, this.calls,
      this.languageRight, this.seconds, this.firstChange, this.usage);
  final ExamCase c;
  final Verdict verdict;
  final String why;
  final String reply;
  final List<String> calls;
  final bool languageRight;
  final double seconds;
  final double? firstChange;
  final List<Map<String, Object?>> usage;

  Map<String, Object?> toJson() => {
        // Of a sealed set only the figures are kept.
        if (!c.sealed) ...{
          'id': c.id,
          'say': c.say,
          'why': why,
          'reply': reply,
          'calls': calls,
        },
        'lang': c.lang,
        'tags': [...c.tags],
        'verdict': verdict.name,
        'language_right': languageRight,
        'seconds': seconds,
        if (firstChange != null) 'first_change': firstChange,
        if (usage.isNotEmpty) 'usage': usage,
      };
}

final _repos = MockBackend(latency: Duration.zero, seed: false);

/// Puts [c] to [backend] on the real editor, through the real session, and
/// judges the house that comes out.
Future<ExamRow> runCase(WidgetTester t, ExamCase c, ExamBackend backend) async {
  t.view.physicalSize = const Size(844, 390);
  t.view.devicePixelRatio = 1;
  final lang = appLang;
  // Each case is a conversation of its own: o1 is the first window of its house.
  VoiceScreens.names = VoiceNames();
  appLang = AppLang.values.byName(c.lang);
  var approve = true;
  final executor = ActionExecutor(appActions,
      confirm: (_, __) async => approve,
      warn: (_, __, ___) async => approve ? Heed.proceed : Heed.cancel);
  final session = VoiceSession(
      backend: backend,
      executor: executor,
      repos: voiceRepos(_repos),
      loggedIn: () => true,
      sessionId: 'exam-${c.id}-${DateTime.now().microsecondsSinceEpoch}');
  VoiceSession.current = session;
  try {
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                key: UniqueKey(),
                entry: ProjectEntry('exam', examHouse(c.house)),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    final host = VoiceScreens.current! as DesignHost;
    ActionContext ctx() =>
        VoiceScreens.context(voiceRepos(_repos), loggedIn: true);

    Future<void> run(
        List<(String, Map<String, Object?>)> calls, String what) async {
      final before = {for (final e in VoiceScreens.current!.entities) e.id};
      for (final (action, raw) in calls) {
        final args = _newest(raw, before);
        final r = await executor.run(action, args, ctx(), source: Source.voice);
        if (!r.ok) {
          throw StateError(c.sealed
              ? '${c.id}: $what: ${r.code}'
              : '${c.id}: $what $action $args: ${r.code} ${r.say}');
        }
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    String view() => jsonEncode([
          VoiceScreens.current!.screenId,
          host.currentFloorId,
          RegExp(r'^selected: \S+', multiLine: true)
              .firstMatch(VoiceScreens.current!.scene)?[0],
        ]);

    await run(c.start, 'start');
    final startDoc = host.document;
    final start = houseFacts(startDoc);
    final startView = view();
    approve = !c.decline;

    final ran = <String>[];
    final calls = <String>[];
    final numbers = <num>{};
    final watch = Stopwatch()..start();
    double? firstChange;
    var failed = false;
    void look() {
      if (firstChange == null &&
          !identical(extractDesignState(host.document),
              extractDesignState(startDoc)) &&
          extractDesignState(host.document) != extractDesignState(startDoc)) {
        firstChange = watch.elapsedMilliseconds / 1000;
      }
    }

    session.addListener(look);
    String? error;
    for (final text in c.say) {
      _numbersIn(text, numbers);
      // Real time: the gateway is on the network.
      await t.runAsync(() => session.say(text, spoken: true));
      await t.pump(const Duration(milliseconds: 400));
      for (final s in session.steps) {
        final line = '${s.action?.id}:${s.result.code ?? 'ok'}';
        calls.add(line);
        if (s.result.ok) ran.add(s.action!.id);
        _numbersIn(jsonEncode(s.result.say), numbers);
      }
      failed = session.steps.isNotEmpty && !session.steps.last.result.ok;
      if (session.phase == VoicePhase.failed) {
        error = session.error;
        break;
      }
    }
    session.removeListener(look);
    final seconds = watch.elapsedMilliseconds / 1000;
    final end = houseFacts(host.document);
    final endView = view();
    final reply = session.reply;
    approve = true;

    // The houses that would be right, made by the same engine.
    final accepted = <Facts>[];
    var viewRight = c.accept.isEmpty;
    for (final (i, a) in c.accept.indexed) {
      host.replaceDesign(startDoc);
      await t.pump(const Duration(milliseconds: 400));
      await run(a, 'accept $i');
      accepted.add(houseFacts(host.document));
      viewRight = viewRight || view() == endView && endView != startView;
    }
    final (verdict, why) = judge(Outcome(
        start: start,
        end: end,
        accepted: accepted,
        want: c.want,
        reply: reply,
        asked: backend.askedLast || RegExp(r'[?？]\s*$').hasMatch(reply),
        failed: failed,
        loose: c.loose,
        ran: ran,
        needs: c.needs,
        numbers: numbers,
        checkNumbers: c.numbers,
        viewRight: viewRight,
        error: error));
    return ExamRow(c, verdict, why, reply, calls,
        reply.isEmpty || inLanguage(reply, c.lang), seconds, firstChange,
        backend.takeUsage());
  } finally {
    VoiceSession.current = null;
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
    appLang = lang;
    t.view.reset();
  }
}

/// [args] with "+opening" as the opening added last since [before].
Map<String, Object?> _newest(Map<String, Object?> args, Set<String> before) => {
      for (final MapEntry(:key, :value) in args.entries)
        key: value is String && value.startsWith('+')
            ? VoiceScreens.current!.entities
                .lastWhere((e) =>
                    e.kind == value.substring(1) && !before.contains(e.id))
                .alias
            : value
    };

void _numbersIn(String text, Set<num> into) {
  for (final m in RegExp(r'\d+(?:\.\d+)?').allMatches(text)) {
    into.add(num.parse(m[0]!));
  }
}

/// Answers by doing the first accepted house of the case, or nothing.
class ScriptBackend extends ExamBackend {
  ScriptBackend(this.calls, {this.reply = 'ok', this.asks = false});
  final List<(String, Map<String, Object?>)> calls;
  final String reply;
  final bool asks;
  var _next = 0;
  var _before = <String>{};

  // One call at a time, so a call can name what the one before it added.
  VoiceTurn _turn() {
    if (_next >= calls.length) return VoiceTurn(reply: reply);
    final (action, args) = calls[_next++];
    return VoiceTurn(turnId: 't$_next', calls: [
      ActionCall('c$_next', action, _newest(args, _before))
    ]);
  }

  @override
  Future<VoiceTurn> say(
      {required String sessionId,
      required String text,
      required bool spoken,
      required Map<String, Object?> context}) async {
    askedLast = asks;
    if (_next == 0) {
      _before = {for (final e in VoiceScreens.current!.entities) e.id};
    }
    return _turn();
  }

  @override
  Future<VoiceTurn> results(
          {required String turnId,
          required List<Map<String, Object?>> results,
          required Map<String, Object?> context}) async =>
      _turn();
}
