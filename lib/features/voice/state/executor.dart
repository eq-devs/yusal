import 'package:flutter/foundation.dart';

import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/registry.dart';

/// Asks the user to approve an outbound action. True means go ahead.
typedef Confirm = Future<bool> Function(AppAction action, Args args);

/// The user's answer to a [Caution].
enum Heed { cancel, proceed, instead }

/// Says what a call would take away and asks how to go on.
typedef Warn = Future<Heed> Function(
    AppAction action, Args args, Caution caution);

/// Runs actions by id. Every call, from a button or from voice, passes
/// through here, so availability, argument checks and risk rules cannot
/// be skipped.
class ActionExecutor {
  const ActionExecutor(this.registry,
      {required this.confirm, this.askBeforeChanges, this.warn});
  final ActionRegistry registry;
  final Confirm confirm;

  /// When it answers true, voice also asks before an [Risk.undoable]
  /// change: the user's setting for how much the assistant may do alone.
  /// Null means the user has not chosen yet, so the first change asks.
  final bool? Function()? askBeforeChanges;

  /// Asks before a call that would take something away. Without it
  /// [confirm] asks, and a yes goes ahead as asked.
  final Warn? warn;

  /// [over] says that the call is no longer wanted: asked again after the
  /// user's answer, which can take as long as it likes.
  Future<ActionResult> run(
    String id,
    Map<String, Object?> rawArgs,
    ActionContext ctx, {
    required Source source,
    bool Function()? over,
  }) async {
    final action = registry[id];
    if (action == null) {
      return const ActionResult.fail(ActionCodes.unknownAction);
    }
    final voice = source == Source.voice;
    if (voice && action.risk == Risk.manual) {
      return const ActionResult.fail(ActionCodes.manualOnly);
    }
    if (!(action.when?.call(ctx) ?? true)) {
      return const ActionResult.fail(ActionCodes.notAvailable);
    }

    final values = <String, Object>{};
    for (final name in rawArgs.keys) {
      if (!action.params.containsKey(name)) return _bad(name);
    }
    for (final MapEntry(key: name, value: param) in action.params.entries) {
      final raw = rawArgs[name];
      if (raw == null) {
        if (param.optional) continue;
        return _bad(name);
      }
      if (param.type == ParamType.entity) {
        final found =
            raw is String ? ctx.match(param.kind!, raw) : const <Entity>[];
        if (found.isEmpty) {
          return ActionResult.fail(ActionCodes.unknownEntity,
              say: {'param': name});
        }
        if (found.length > 1) {
          return ActionResult.fail(ActionCodes.ambiguous, say: {
            'param': name,
            'choices': [
              for (final e in found) {'id': e.alias, 'title': e.title}
            ],
          });
        }
        values[name] = found.single;
        continue;
      }
      final value = _checked(param, raw);
      if (value == null) return _bad(name);
      values[name] = value;
    }
    var args = Args(values);

    // A button shows its own confirmation where it needs one.
    final caution = voice ? _caution(action, ctx, args) : null;
    if (caution != null) {
      final heed = await (warn ??
          (a, args, _) async =>
              await confirm(a, args) ? Heed.proceed : Heed.cancel)(
          action, args, caution);
      if (heed == Heed.cancel) {
        return const ActionResult.fail(ActionCodes.declined);
      }
      if (heed == Heed.instead) args = Args(values, instead: true);
    } else {
      final ask = action.risk == Risk.outbound ||
          (action.risk == Risk.undoable &&
              askBeforeChanges != null &&
              askBeforeChanges!() != false);
      if (voice && ask && !await confirm(action, args)) {
        return const ActionResult.fail(ActionCodes.declined);
      }
    }
    if (over?.call() ?? false) {
      return const ActionResult.fail(ActionCodes.declined);
    }
    try {
      return await action.run(ctx, args);
    } catch (e) {
      return ActionResult.fail(ActionCodes.failed, say: {'error': '$e'});
    }
  }

  /// What [action] would take away; a reading that fails takes nothing,
  /// and the action itself reports what went wrong.
  static Caution? _caution(AppAction action, ActionContext ctx, Args args) {
    try {
      return action.caution?.call(ctx, args);
    } on Object catch (e) {
      if (kDebugMode) debugPrint('caution of ${action.id}: $e');
      return null;
    }
  }

  static ActionResult _bad(String param) =>
      ActionResult.fail(ActionCodes.badArgs, say: {'param': param});

  /// [raw] as the param's type, or null when it does not fit.
  static Object? _checked(Param param, Object raw) => switch (param.type) {
        ParamType.text => raw is String ? raw : null,
        ParamType.number => raw is num && raw.isFinite ? raw : null,
        // JSON decoders may hand a whole number over as a double.
        ParamType.integer => raw is num && raw.isFinite && raw == raw.truncate()
            ? raw.toInt()
            : null,
        ParamType.flag => raw is bool ? raw : null,
        ParamType.choice =>
          raw is String && param.values.contains(raw) ? raw : null,
        ParamType.fields ||
        ParamType.object =>
          raw is Map && raw.keys.every((k) => k is String)
              ? raw.cast<String, Object?>()
              : null,
        ParamType.entity => null,
      };
}
