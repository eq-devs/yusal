import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/session/engine_session.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/service/settings/settings.dart';

/// What voice says before it takes something out of a design: the floors,
/// rooms, doors, windows, stairs, furniture and points a command would
/// remove, found by trying it on a copy.

/// What running [kind] with [arguments] (plain JSON, ids not aliases)
/// would take out of [doc]; null when it takes nothing, or would be
/// refused anyway. With [always], what the plan has no word for (a fence,
/// a line of the estimate) is said too.
Caution? lossOf(HouseDocument doc, String kind, Map<String, Object?> arguments,
    {bool always = false}) {
  final tried = EngineSession(doc).preview(kind, arguments);
  if (!tried.ok) return null;
  final words = lostWords(doc, tried.removed.toSet());
  if (words != null) return Caution(words);
  return always
      ? Caution(tr3('这一项', 'осы тармақ', 'этот пункт', 'this item',
          ky: 'бул пункт', uz: 'shu band'))
      : null;
}

/// [removed] ids of [doc], in words; null when none of them is something
/// a person sees on the plan.
String? lostWords(HouseDocument doc, Set<String> removed) {
  final floors = [
    for (final f in doc.floors)
      if (removed.contains(f.id)) f.name
  ];
  final rooms = [
    for (final f in doc.floors)
      for (final r in f.rooms)
        if (removed.contains(r.id)) roomLabel(r)
  ];
  final openings = [
    for (final f in doc.floors)
      for (final o in f.openings)
        if (removed.contains(o.id)) o
  ];
  final entrance = doc.mainEntranceOpeningId;
  final front = openings.any((o) => o.id == entrance);
  final doors = openings.whereType<DoorOpening>().length - (front ? 1 : 0);
  final windows = openings.whereType<WindowOpening>().length;
  final stairs = doc.floors
      .expand((f) => f.stairs)
      .where((s) => removed.contains(s.id))
      .length;
  final furniture = [
    for (final f in doc.extras.furniture)
      if (removed.contains(f.id)) furnitureName(f.kind)
  ];
  final points =
      doc.extras.utilities.where((u) => removed.contains(u.id)).length;

  String some(List<String> names, String Function(int n) count) =>
      names.length <= 2 ? names.join(listSep) : count(names.length);
  final parts = [
    for (final name in floors)
      tr3(name, name, 'этаж «$name»', 'the floor “$name”',
          ky: 'кабат «$name»', uz: '“$name” qavati'),
    if (rooms.isNotEmpty)
      some(
          rooms,
          (n) => tr3('$n 个房间', '$n бөлме', 'комнат: $n', '$n rooms',
              ky: '$n бөлмө', uz: '$n ta xona')),
    if (front)
      tr3('入户门', 'кіреберіс есігі', 'входная дверь', 'the front door',
          ky: 'кире бериш эшиги', uz: 'kirish eshigi'),
    if (doors > 0)
      tr3('$doors 扇门', '$doors есік', 'дверей: $doors',
          doors == 1 ? 'a door' : '$doors doors',
          ky: '$doors эшик', uz: '$doors ta eshik'),
    if (windows > 0)
      tr3('$windows 扇窗', '$windows терезе', 'окон: $windows',
          windows == 1 ? 'a window' : '$windows windows',
          ky: '$windows терезе', uz: '$windows ta deraza'),
    if (stairs > 0)
      tr3('楼梯', 'баспалдақ', 'лестница', 'the stairs',
          ky: 'тепкич', uz: 'zinapoya'),
    if (furniture.isNotEmpty)
      some(
          furniture,
          (n) => tr3('$n 件家具', '$n жиһаз', 'мебели: $n',
              '$n pieces of furniture',
              ky: '$n эмерек', uz: '$n ta mebel')),
    if (points > 0)
      tr3('$points 个水电点', '$points нүкте', 'точек: $points',
          '$points points',
          ky: '$points чекит', uz: '$points ta nuqta'),
  ];
  return parts.isEmpty ? null : parts.join(listSep);
}

/// Whether [doc] holds work of its own: more than the one empty room a new
/// design starts with.
bool hasWork(HouseDocument doc) =>
    doc.floors.length > 1 ||
    doc.floors.fold<int>(0, (n, f) => n + f.rooms.length) > 1 ||
    doc.floors.any((f) => f.openings.isNotEmpty || f.stairs.isNotEmpty) ||
    doc.extras.furniture.isNotEmpty ||
    doc.extras.utilities.isNotEmpty;
