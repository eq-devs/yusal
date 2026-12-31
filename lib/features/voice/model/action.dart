import 'dart:math' as math;

import 'package:flutter/widgets.dart' show BuildContext;

import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/state/session.dart';
import 'package:yusal/features/voice/model/names.dart';

/// One piece of wording in the app's languages. English, Kyrgyz and Uzbek
/// fall back to Russian where they are missing.
class L3 {
  const L3(this.zh, this.kk, this.ru, this.en, {this.ky, this.uz});
  final String zh;
  final String kk;
  final String ru;
  final String? en;
  final String? ky;
  final String? uz;

  String of(AppLang lang) => switch (lang) {
        AppLang.zh => zh,
        AppLang.kk => kk,
        AppLang.ru => ru,
        AppLang.en => en ?? ru,
        AppLang.ky => ky ?? ru,
        AppLang.uz => uz ?? ru,
      };

  bool get complete =>
      zh.trim().isNotEmpty && kk.trim().isNotEmpty && ru.trim().isNotEmpty;
}

/// How much an action can cost the user. The executor enforces it, so
/// nothing a language model returns can get around it.
enum Risk {
  /// Changes nothing.
  read,

  /// Changes data on this device and can be undone.
  undoable,

  /// Reaches other people or the server: voice must confirm first.
  outbound,

  /// Touch only. Never runs from voice.
  manual,
}

/// Where a call came from.
enum Source { touch, voice }

enum ParamType { text, number, integer, flag, choice, entity, fields, object }

/// One named argument of an action.
class Param {
  const Param.text({this.optional = false})
      : type = ParamType.text,
        schema = null,
        values = const [],
        kind = null;
  const Param.number({this.optional = false})
      : type = ParamType.number,
        schema = null,
        values = const [],
        kind = null;
  const Param.integer({this.optional = false})
      : type = ParamType.integer,
        schema = null,
        values = const [],
        kind = null;
  const Param.flag({this.optional = false})
      : type = ParamType.flag,
        schema = null,
        values = const [],
        kind = null;

  /// One of [values].
  const Param.choice(this.values, {this.optional = false})
      : type = ParamType.choice,
        schema = null,
        kind = null;

  /// Something on screen of this [kind], named by its alias or id.
  const Param.entity(String this.kind, {this.optional = false})
      : type = ParamType.entity,
        schema = null,
        values = const [];

  /// Values for a page's inputs, by field name. The form action checks
  /// each against the page's fields.
  const Param.fields()
      : type = ParamType.fields,
        optional = false,
        schema = null,
        values = const [],
        kind = null;

  /// A JSON object shaped by [schema], handed to the action as a map.
  const Param.object(Map<String, Object?> this.schema)
      : type = ParamType.object,
        optional = false,
        values = const [],
        kind = null;

  final ParamType type;
  final bool optional;
  final Map<String, Object?>? schema;
  final List<String> values;
  final String? kind;
}

/// Something the current screen shows that an action can act on. [alias]
/// is the short name given to the language model ("r1", "w3"), which no
/// other thing ever gets ([VoiceNames]).
class Entity {
  const Entity(this.kind, this.id,
      {required this.alias, this.title = '', this.type = '', this.size = 0});
  final String kind;
  final String id;
  final String alias;
  final String title;

  /// What sort of [kind] it is ("bedroom"), and how big, for naming it
  /// without its alias: "bedroom:largest". Empty when the page gives none.
  final String type;
  final num size;
}

/// The repositories the assistant's actions reach.
class VoiceRepositories {
  const VoiceRepositories({required this.session});
  final Session session;
}

/// What an action may read: the backend and what is on screen.
class ActionContext {
  const ActionContext(
      {required this.repos,
      required this.loggedIn,
      this.entities = const [],
      this.told,
      this.seen,
      this.ids,
      this.page});
  final VoiceRepositories repos;
  final bool loggedIn;
  final List<Entity> entities;

  /// The names the language model has been told, and what it last saw on
  /// screen: a call can mean nothing else. Null when a button calls.
  final Set<String>? told;
  final List<Entity>? seen;

  /// The ids it has been told of in this very design. A copy of a design
  /// holds the same ids for other things. Null when a button calls.
  final Set<String>? ids;

  /// The page the user is on, for actions that navigate from it.
  final BuildContext? page;

  bool has(String kind) => entities.any((e) => e.kind == kind);

  /// The entity of [kind] whose alias or id is [ref].
  Entity? find(String kind, String ref) {
    final all = entities.where((e) => e.kind == kind);
    final named = all
        .where((e) => e.alias == ref && (told?.contains(ref) ?? true))
        .firstOrNull;
    if (named != null || (told != null && VoiceNames.looksLike(ref))) {
      return named;
    }
    if (!(ids?.contains(ref) ?? true)) return null;
    return all.where((e) => e.id == ref).firstOrNull;
  }

  /// The entities of [kind] that [ref] names: an alias or id, or a type
  /// ("bedroom"), which may add ":largest" or ":smallest". More than one
  /// means the caller has to ask which.
  List<Entity> match(String kind, String ref) {
    final exact = find(kind, ref);
    if (exact != null) return [exact];
    final now = _ofType(entities, kind, ref);
    final then = _ofType(seen ?? const [], kind, ref);
    if (then.isEmpty || now.length != 1) return now;
    if (then.length == 1 && then.single.id == now.single.id) return now;
    // An earlier call of the same answer, or a hand, changed which one
    // fits: the one meant is the one that was seen, so ask.
    final still = [
      for (final e in entities)
        if (e.id != now.single.id && then.any((t) => t.id == e.id)) e
    ];
    return still.isEmpty ? const [] : [now.single, ...still];
  }

  static List<Entity> _ofType(List<Entity> entities, String kind, String ref) {
    final parts = ref.split(':');
    final same = [
      for (final e in entities)
        if (e.kind == kind && e.type.isNotEmpty && e.type == parts.first) e
    ];
    if (parts.length == 1 || same.isEmpty) return same;
    if (parts.length > 2 || !const ['largest', 'smallest'].contains(parts[1])) {
      return const [];
    }
    final sizes = same.map((e) => e.size);
    final want = parts[1] == 'largest'
        ? sizes.reduce(math.max)
        : sizes.reduce(math.min);
    return [
      for (final e in same)
        if (e.size == want) e
    ];
  }
}

/// Arguments after the executor has checked them against the action's
/// params: every getter is safe for a declared, present param.
class Args {
  const Args(this._values, {this.instead = false});
  final Map<String, Object> _values;

  /// The user chose the [Caution.instead] way over the one asked for.
  final bool instead;

  bool has(String name) => _values.containsKey(name);
  String text(String name) => _values[name]! as String;
  num number(String name) => _values[name]! as num;
  int integer(String name) => _values[name]! as int;
  bool flag(String name) => _values[name]! as bool;
  String choice(String name) => _values[name]! as String;
  Entity entity(String name) => _values[name]! as Entity;
  Map<String, Object?> fields(String name) =>
      _values[name]! as Map<String, Object?>;
  Map<String, Object?> object(String name) =>
      _values[name]! as Map<String, Object?>;
  String id(String name) => entity(name).id;
}

/// Failure codes the executor itself returns. Actions add their own.
abstract final class ActionCodes {
  static const unknownAction = 'unknown_action';
  static const manualOnly = 'manual_only';
  static const notAvailable = 'not_available';
  static const badArgs = 'bad_args';
  static const unknownEntity = 'unknown_entity';

  /// An entity argument names several things; `say.choices` lists them.
  static const ambiguous = 'ambiguous';
  static const declined = 'declined';
  static const failed = 'failed';
}

/// What an action did. [code] is null on success. [changed] lists the ids
/// to highlight; [say] is data for the reply, not finished wording.
class ActionResult {
  const ActionResult.ok({this.changed = const [], this.say = const {}})
      : code = null;
  const ActionResult.fail(String this.code, {this.say = const {}})
      : changed = const [];

  final String? code;
  final List<String> changed;
  final Map<String, Object?> say;

  bool get ok => code == null;
}

/// What a call would take away, said before voice runs it.
class Caution {
  const Caution(this.lost, {this.instead});

  /// What goes, in the user's words: "二楼、3 个房间、5 件家具".
  final String lost;

  /// A way that keeps everything, offered first: "另存为新方案". The
  /// action reads the choice from [Args.instead].
  final String? instead;
}

/// One thing the app can do, registered once and called by buttons, voice
/// and tests alike.
class AppAction {
  const AppAction({
    required this.id,
    required this.title,
    required this.examples,
    this.params = const {},
    this.when,
    required this.risk,
    required this.run,
    this.describe,
    this.caution,
    this.asks,
  });

  /// Dotted lower-case name, also the tool name: "demand.pause".
  final String id;
  final L3 title;

  /// Something a person would say to ask for this.
  final L3 examples;
  final Map<String, Param> params;

  /// Whether the action makes sense right now. Null means always.
  final bool Function(ActionContext ctx)? when;
  final Risk risk;
  final Future<ActionResult> Function(ActionContext ctx, Args args) run;

  /// What a call would change, in the user's words: which thing, and to
  /// what. Shown when voice asks first; null where the title says it all.
  final String? Function(Args args)? describe;

  /// What a call would take away. Voice asks before it whenever this
  /// answers, whatever the user's setting; null takes nothing.
  final Caution? Function(ActionContext ctx, Args args)? caution;

  /// Whether this call is one voice always asks about, whatever the
  /// user's setting: it writes a price or money spent.
  final bool Function(Args args)? asks;
}
