import 'dart:convert';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// Changes to how the estimate is worked out and to the book of the site.

/// [cost] with [patch] laid over its details: each key replaces what was
/// there, null takes it away, and a map is laid over key by key. The book
/// is written by [recordEvents] alone. Null when it is not valid.
CostSpec? patchDetails(CostSpec cost, Map<String, dynamic> patch) {
  if (patch.containsKey('events')) return null;
  final was = cost.details.toJson();
  final next = <String, Object?>{...was};
  for (final e in patch.entries) {
    final value = e.value;
    final old = was[e.key];
    if (value is Map && !const {'sheet', 'timber', 'floor'}.contains(e.key)) {
      next[e.key] = {
        if (old is Map) ...old.cast<String, Object?>(),
        ...value.cast<String, Object?>()
      }..removeWhere((_, v) => v == null);
    } else {
      next[e.key] = value;
    }
    if (next[e.key] == null) next.remove(e.key);
  }
  final errors = <String>[];
  final details = CostDetails.fromJson(
      next, JsonPath.root, JsonReader((_, at, __) => errors.add(at)));
  if (errors.isNotEmpty || details.problems('').isNotEmpty) return null;
  return withDesignDetails(cost, details);
}

CostSpec withDesignDetails(CostSpec cost, CostDetails details) {
  var out = cost.copyWith(details: details);
  // A price was for the block it was given for.
  for (final u in MasonryUnit.values) {
    final a = cost.details.block(u);
    final b = details.block(u);
    if (a.length == b.length &&
        a.width == b.width &&
        a.height == b.height &&
        !_other(a.quality, b.quality)) {
      continue;
    }
    out = withoutPrices(out, {
      if (cost.outerUnit == u) 'masonryExt',
      if (cost.innerUnit == u) 'masonryInt',
      u.key,
    });
  }
  // The price of a cubic metre laid was for walls of one kind.
  if (jsonEncode(cost.details.toJson()['walls']) !=
      jsonEncode(details.toJson()['walls'])) {
    out = withoutPrices(out, {'masonryExt', 'masonryInt'});
  }
  // A square metre of sheet is no longer the same square metre.
  if (cost.details.sheet?.total != details.sheet?.total ||
      cost.details.sheet?.cover != details.sheet?.cover ||
      (cost.details.sheet?.byCover ?? false) !=
          (details.sheet?.byCover ?? false) ||
      _other(cost.details.sheet?.quality ?? '', details.sheet?.quality ?? '')) {
    out = withoutPrices(out, {'roofSheet', 'profiledSheet', 'seamSheet'});
  }
  final old = cost.details.timber;
  final next = details.timber;
  if (old.stock != next.stock ||
      old.rafterWidth != next.rafterWidth ||
      old.rafterDepth != next.rafterDepth ||
      _other(old.quality, next.quality)) {
    out = withoutPrices(out, {'timber'});
  }
  return out;
}

/// Whether a price for quality [a] is not one for [b]. Saying the quality
/// for the first time keeps the price: it was for what they buy.
bool _other(String a, String b) => a.isNotEmpty && a != b;

/// [cost] without the user's own prices of [keys]: they were given for
/// something else.
CostSpec withoutPrices(CostSpec cost, Set<String> keys) =>
    !cost.prices.keys.any((k) => keys.contains(k.split('/').first))
        ? cost
        : cost.copyWith(prices: {
            for (final e in cost.prices.entries)
              if (!keys.contains(e.key.split('/').first)) e.key: e.value
          }, installedPrices: [
            for (final k in cost.installedPrices)
              if (!keys.contains(k)) k
          ]);

/// [cost] with the outside or inner walls laid from [unit]. A price of the
/// wall was for the block it had.
CostSpec withUnit(CostSpec cost, {MasonryUnit? outer, MasonryUnit? inner}) =>
    withoutPrices(cost.copyWith(outerUnit: outer, innerUnit: inner), {
      if (outer != null && outer != cost.outerUnit) 'masonryExt',
      if (inner != null && inner != cost.innerUnit) 'masonryInt',
    });

/// [cost] with [added] written into the book, all or none. One already in
/// it is the same entry sent again and changes nothing.
(CostSpec?, EntryProblem?) recordEvents(CostSpec cost, List<SiteEvent> added) {
  final events = [...cost.details.events];
  for (final e in added) {
    final problem = entryProblem(events, e);
    if (problem == EntryProblem.repeated) {
      if (events.firstWhere((x) => x.id == e.id) == e) continue;
    }
    if (problem != null) return (null, problem);
    events.add(e);
  }
  return (cost.copyWith(details: cost.details.copyWith(events: events)), null);
}

/// [was] with [patch] laid over it, key by key; null takes a key away. Null
/// when what comes out is not valid.
StructureSpec? patchStructure(StructureSpec was, Map<String, dynamic> patch) {
  final next = <String, Object?>{...was.toJson(), ...patch}
    ..removeWhere((_, v) => v == null);
  final errors = <String>[];
  final out = StructureSpec.fromJson(
      next, JsonPath.root, JsonReader((_, at, __) => errors.add(at)));
  if (errors.isNotEmpty || out.problems('').isNotEmpty) return null;
  // Another system, or other sizes, is not what the engineer looked at.
  final touched = patch.keys.any((k) => k == 'system' || k == 'members');
  return touched && !patch.containsKey('approved')
      ? out.copyWith(approved: false)
      : out;
}
