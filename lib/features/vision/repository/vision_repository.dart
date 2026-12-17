import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';

/// What someone said about one feature on the Vision page.
enum VisionChoice { need, no }

/// What the Vision page shows: how many people need or don't need each
/// feature (empty when the server could not be reached) and my choices.
class VisionVotes {
  const VisionVotes(
      {this.need = const {}, this.no = const {}, this.mine = const {}});
  final Map<String, int> need;
  final Map<String, int> no;
  final Map<String, VisionChoice> mine;
}

/// Votes for the features on the Vision page. A vote is only a count: it
/// buys nothing and turns nothing on.
abstract interface class VisionRepository {
  Future<VisionVotes> votes();

  /// Says I need [id], don't need it, or (null) take my answer back.
  Future<void> setChoice(String id, VisionChoice? choice);
}

final visionRepositoryProvider =
    Provider<VisionRepository>((ref) => HttpVisionRepository(ApiClient.app));

/// [VisionRepository] over yusal-api, signed in or not (the server counts
/// one vote per account, or per install signed out). Choices are kept on
/// the device too, so they show offline; one the server has not taken yet
/// is sent again once it answers.
final class HttpVisionRepository implements VisionRepository {
  HttpVisionRepository(this.api);
  final ApiClient api;

  static const _choicesKey = 'vision.choices';
  static const _unsentKey = 'vision.unsent';

  /// Before "I don't need this" only wants were kept.
  static const _oldWantsKey = 'vision.wants';

  Future<({Map<String, VisionChoice?> choices, Set<String> unsent})>
      _local() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_choicesKey);
      if (raw == null) {
        final wants = p.getStringList(_oldWantsKey) ?? const [];
        return (
          choices: {for (final id in wants) id: VisionChoice.need},
          unsent: wants.toSet()
        );
      }
      return (
        choices: {
          for (final e in (jsonDecode(raw) as Map).entries)
            '${e.key}': VisionChoice.values.asNameMap()['${e.value}']
        },
        unsent: (p.getStringList(_unsentKey) ?? const []).toSet()
      );
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'vision.local');
      return (choices: <String, VisionChoice?>{}, unsent: <String>{});
    }
  }

  Future<void> _save(
      Map<String, VisionChoice?> choices, Set<String> unsent) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_choicesKey,
          jsonEncode({for (final e in choices.entries) e.key: e.value?.name}));
      await p.setStringList(_unsentKey, unsent.toList()..sort());
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'vision.save');
    }
  }

  static Map<String, int> _counts(Object? m) => {
        for (final e in ((m as Map?) ?? const {}).entries)
          '${e.key}': (e.value as num?)?.toInt() ?? 0
      };

  @override
  Future<VisionVotes> votes() async {
    final local = await _local();
    final mine = <String, VisionChoice>{};
    try {
      final j =
          await api.request('GET', '/client/vision') as Map<String, dynamic>;
      final need = _counts(j['counts']);
      final no = _counts(j['no']);
      for (final id in (j['mine'] as List?) ?? const []) {
        mine['$id'] = VisionChoice.need;
      }
      for (final id in (j['mine_no'] as List?) ?? const []) {
        mine['$id'] = VisionChoice.no;
      }
      // A choice made offline reaches the server now.
      for (final id in local.unsent) {
        final want = local.choices[id];
        if (mine[id] == want) continue;
        await _send(id, want);
        final was = mine[id];
        if (was != null) {
          final from = was == VisionChoice.need ? need : no;
          from[id] = (from[id] ?? 1) - 1;
        }
        if (want != null) {
          final to = want == VisionChoice.need ? need : no;
          to[id] = (to[id] ?? 0) + 1;
          mine[id] = want;
        } else {
          mine.remove(id);
        }
      }
      await _save(mine, {});
      return VisionVotes(need: need, no: no, mine: mine);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'vision.votes');
      return VisionVotes(mine: {
        for (final e in local.choices.entries)
          if (e.value != null) e.key: e.value!
      });
    }
  }

  Future<void> _send(String id, VisionChoice? choice) =>
      api.request('PUT', '/client/vision/$id',
          body: {'choice': choice?.name ?? ''});

  @override
  Future<void> setChoice(String id, VisionChoice? choice) async {
    final local = await _local();
    local.choices[id] = choice;
    local.unsent.add(id);
    await _save(local.choices, local.unsent);
    FirebaseSetup.logEvent(
        'vision_vote', {'item': id, 'choice': choice?.name ?? 'none'});
    try {
      await _send(id, choice);
      local.unsent.remove(id);
      await _save(local.choices, local.unsent);
    } on ApiFailure {
      // Kept on the device; sent again when the page next loads.
    }
  }
}
