import 'package:flutter/foundation.dart';

import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/model/effects.dart';
import 'package:yusal/features/voice/model/form.dart';
import 'package:yusal/features/voice/state/screen.dart';

enum VoicePhase { idle, thinking, acting, done, failed }

/// One line of the status bar's list of what was done.
class VoiceStep {
  const VoiceStep(this.action, this.result);
  final AppAction? action;
  final ActionResult result;
}

/// Failure codes of a turn as a whole.
abstract final class VoiceCodes {
  static const network = 'network';
  static const tooManySteps = 'too_many_steps';

  /// The user stopped the sentence before it was done.
  static const cancelled = 'cancelled';

  /// The user opened another design or floor, or changed the one an "undo"
  /// was said of, since the server was last told what is there.
  static const screenChanged = 'screen_changed';

  /// Reported for calls after a failed one in the same batch.
  static const skipped = 'skipped';
}

/// What the language model is told about the screen: the page, what it
/// shows under short aliases, its inputs, and the [actions] that can run
/// here right now. Ids stay in the app.
Map<String, Object?> voiceContext({List<String> actions = const []}) {
  final screen = VoiceScreens.current;
  final scene = screen?.scene ?? '';
  return {
    'screen': screen?.screenId,
    'lang': appLang.name,
    // What the names below stand for never changes in a conversation; the
    // gateway is careful with apps that do not say so.
    'names': 'stable',
    'actions': actions,
    if (screen != null && screen.summary.isNotEmpty) 'summary': screen.summary,
    if (scene.isNotEmpty) 'scene': scene,
    if (screen != null && screen.inHand.isNotEmpty)
      'focus': screen.inHand,
    'entities': [
      for (final e in screen?.entities ?? const <Entity>[])
        {
          'kind': e.kind,
          'id': e.alias,
          if (e.title.isNotEmpty) 'title': e.title
        }
    ],
    'fields': [
      for (final f in screen?.fields ?? const <VoiceField>[])
        {
          'name': f.name,
          'type': f.type.name,
          if (f.values.isNotEmpty) 'values': f.values
        }
    ],
  };
}

/// Runs one sentence to its end: sends it, runs the actions the server
/// asks for, reports their results, and repeats until the reply. The
/// status bar listens to it.
class VoiceSession extends ChangeNotifier {
  VoiceSession(
      {required this.backend,
      required this.executor,
      required this.repos,
      required this.loggedIn,
      required this.sessionId});

  final VoiceBackend backend;
  final ActionExecutor executor;
  final VoiceRepositories repos;
  final bool Function() loggedIn;
  final String sessionId;

  /// The app's one session while its bar is up, for pages that hand it
  /// a sentence themselves.
  static VoiceSession? current;

  /// Counts the times a page asked the orb to listen, as its own tap
  /// would: the bar listens to it.
  final summon = ValueNotifier<int>(0);

  /// Starts listening (or typing where there is no microphone), from a
  /// page's own button.
  void listen() => summon.value++;

  /// Batches of actions one sentence may run.
  static const maxSteps = 6;

  VoicePhase phase = VoicePhase.idle;
  String heard = '';
  String reply = '';
  String? error;
  List<VoiceStep> steps = const [];
  List<String> options = const [];
  Map<String, Object?> brief = const {};

  /// Whether [heard] was said rather than typed.
  bool spoken = false;

  /// When the sentence in hand started, for saying how long it has taken.
  DateTime? started;
  bool _stop = false;

  /// Counts sentences and cancels: a step that returns after either is
  /// not this sentence's any more.
  int _turn = 0;

  /// The design whose changes undo as one step until the sentence ends.
  DesignHost? _group;

  /// A sentence said while another was running; it runs next.
  (String, bool)? _next;

  bool get busy => phase == VoicePhase.thinking || phase == VoicePhase.acting;

  /// Stops running further actions of the current sentence.
  void stop() => _stop = true;

  /// Gives up on the sentence in hand, while it thinks or acts: nothing
  /// more of it runs, its answer is dropped, and what it already changed
  /// stays, undone as one step.
  void cancel() {
    if (!busy) return;
    _turn++;
    _stop = true;
    _next = null;
    _endGroup();
    error = VoiceCodes.cancelled;
    _set(VoicePhase.failed);
  }

  /// Sends the last sentence again as it was heard, without saying it again.
  Future<void> retry() async {
    if (busy || heard.isEmpty) return;
    await say(heard, spoken: spoken);
  }

  void _endGroup() {
    _group?.endUndoGroup();
    _group = null;
  }

  /// Runs [text] to its end. Said while another sentence is running, it
  /// interrupts that one: no further actions of it run, its reply is
  /// dropped, and [text] starts as soon as the step in flight returns.
  Future<void> say(String text, {required bool spoken}) async {
    if (busy) {
      _stop = true;
      _next = (text, spoken);
      heard = text;
      return notifyListeners();
    }
    await _say(text, spoken: spoken);
    while (_next != null) {
      final (text, spoken) = _next!;
      _next = null;
      await _say(text, spoken: spoken);
    }
  }

  Future<void> _say(String text, {required bool spoken}) async {
    final turnNo = ++_turn;
    bool gone() => _next != null || turnNo != _turn;
    heard = text;
    this.spoken = spoken;
    started = DateTime.now();
    reply = '';
    error = null;
    steps = const [];
    options = const [];
    brief = const {};
    _stop = false;
    _set(VoicePhase.thinking);

    // Everything one sentence changes in a design undoes as one step; what
    // the user changes by hand while it thinks is a step of its own.
    final Object? screen = VoiceScreens.current;
    final design = screen is DesignHost ? screen : null;
    _endGroup();
    design
      ?..beginUndoGroup()
      ..pauseUndoGroup();
    _group = design;
    try {
      var turn = await backend.say(
          sessionId: sessionId,
          text: text,
          spoken: spoken,
          context: _context());
      for (var step = 0; turn.turnId != null; step++) {
        if (gone()) return;
        if (step == maxSteps) {
          error = VoiceCodes.tooManySteps;
          if (spoken) Funnel.voiceCommand(ok: false);
          return _set(VoicePhase.failed);
        }
        _set(VoicePhase.acting);
        _group?.resumeUndoGroup();
        final results = await _run(turn.calls, turnNo);
        if (turnNo == _turn) _group?.pauseUndoGroup();
        if (gone()) return;
        _set(VoicePhase.thinking);
        turn = await backend.results(
            turnId: turn.turnId!, results: results, context: _context());
      }
      if (gone()) return;
      reply = turn.reply;
      options = turn.options;
      brief = turn.brief;
      if (spoken) Funnel.voiceCommand(ok: true);
      _set(VoicePhase.done);
    } catch (e) {
      if (gone()) return;
      error = e is ApiFailure ? e.code : VoiceCodes.network;
      if (spoken) Funnel.voiceCommand(ok: false);
      _set(VoicePhase.failed);
    } finally {
      if (turnNo == _turn) _endGroup();
    }
  }

  /// The names the server has been told in this conversation, and what
  /// it was last told is on screen.
  final _told = <String>{};
  List<Entity> _seen = const [];

  /// The ids it has been told of in the design [_idsOf].
  final _ids = <String>{};
  DesignHost? _idsOf;

  static DesignHost? get _design {
    final Object? screen = VoiceScreens.current;
    return screen is DesignHost ? screen : null;
  }

  /// The design, its floor and its state that the next call is about.
  (DesignHost, String, HouseDocument)? _at;

  void _look() {
    final design = _design;
    _at = design == null
        ? null
        : (design, design.currentFloorId, design.document);
    if (design != null && design != _idsOf) {
      _idsOf = design;
      _ids.clear();
    }
  }

  /// Whether a hand put something else before [action] since [_look]: what
  /// was said of the one design or floor is not for the other.
  bool _moved(String action) {
    final design = _design;
    if (design == null) return false;
    final (was, floor, document) = _at ?? (null, null, null);
    return design != was ||
        design.currentFloorId != floor ||
        const {'editor.undo', 'editor.redo'}.contains(action) &&
            !identical(design.document, document);
  }

  void _learnIds(Object? said) {
    if (said is String) _ids.add(said);
    if (said is List) said.forEach(_learnIds);
    if (said is Map) said.values.forEach(_learnIds);
  }

  Map<String, Object?> _context() {
    _look();
    _seen = VoiceScreens.current?.entities ?? const [];
    _told.addAll([for (final e in _seen) e.alias]);
    return voiceContext(actions: [
      for (final a in executor.registry
          .offered(VoiceScreens.context(repos, loggedIn: loggedIn())))
        a.id
    ]);
  }

  /// Runs a batch in order. After a failure, or once the user stops it,
  /// the rest are reported as skipped. A sentence given up on ([turnNo] is
  /// not the current one) runs nothing more, whatever comes after it.
  Future<List<Map<String, Object?>>> _run(
      List<ActionCall> calls, int turnNo) async {
    final out = <Map<String, Object?>>[];
    var halted = false;
    for (final call in calls) {
      if (turnNo != _turn) break;
      final Object? on = VoiceScreens.current;
      final before = on is DesignHost ? on.document : null;
      final known = {
        for (final e in VoiceScreens.current?.entities ?? const <Entity>[])
          e.id: e.alias
      };
      final result = halted || _stop
          ? const ActionResult.fail(VoiceCodes.skipped)
          : _moved(call.action)
          ? const ActionResult.fail(VoiceCodes.screenChanged)
          : await executor.run(call.action, call.args,
              VoiceScreens.context(repos,
                  loggedIn: loggedIn(), told: _told, seen: _seen, ids: _ids),
              source: Source.voice,
              over: () => turnNo != _turn || _moved(call.action));
      if (turnNo != _turn) break;
      _look();
      _learnIds(result.say);
      halted = halted || !result.ok;
      steps = [...steps, VoiceStep(executor.registry[call.action], result)];
      notifyListeners();
      // Under the names the model knows them by; what was removed has
      // none any more.
      final entities = VoiceScreens.current?.entities ?? const <Entity>[];
      final changed = [
        for (final id in result.changed)
          for (final e in entities)
            if (e.id == id) e.alias
      ];
      final now = on is DesignHost && identical(on, VoiceScreens.current)
          ? on.document
          : null;
      final effects =
          before == null || now == null || identical(before, now) || !result.ok
              ? const <String>[]
              : designEffects(before, now, (id) {
                  for (final e in entities) {
                    if (e.id == id) return e.alias;
                  }
                  return known[id];
                });
      out.add({
        'id': call.id,
        'ok': result.ok,
        if (!result.ok) 'code': result.code,
        if (result.say.isNotEmpty) 'say': result.say,
        if (changed.isNotEmpty) 'changed': changed,
        if (effects.isNotEmpty) 'effects': effects,
      });
    }
    return out;
  }

  void _set(VoicePhase next) {
    phase = next;
    notifyListeners();
  }
}
