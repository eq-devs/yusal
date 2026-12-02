import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/firebase_setup.dart';

/// What the Vision page shows: how many people want each feature (empty
/// when the server could not be reached) and which ones I want.
class VisionVotes {
  const VisionVotes({this.counts = const {}, this.mine = const {}});
  final Map<String, int> counts;
  final Set<String> mine;
}

/// Votes for the features on the Vision page. A vote is only a count: it
/// buys nothing and turns nothing on.
abstract interface class VisionRepository {
  Future<VisionVotes> votes();

  /// Says I want [id] (or take that back).
  Future<void> setWant(String id, bool want);
}

final visionRepositoryProvider =
    Provider<VisionRepository>((ref) => HttpVisionRepository(ApiClient.app));

/// [VisionRepository] over yusal-api, signed in or not (the server counts
/// one vote per account, or per install signed out). The choice is kept on
/// the device too, so it shows offline and is sent again once the server
/// answers.
final class HttpVisionRepository implements VisionRepository {
  HttpVisionRepository(this.api);
  final ApiClient api;

  static const _key = 'vision.wants';

  Future<Set<String>> _local() async {
    try {
      return ((await SharedPreferences.getInstance()).getStringList(_key) ??
              const [])
          .toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _save(Set<String> wants) async {
    try {
      await (await SharedPreferences.getInstance())
          .setStringList(_key, wants.toList()..sort());
    } catch (_) {}
  }

  @override
  Future<VisionVotes> votes() async {
    final local = await _local();
    try {
      final j = await api.request('GET', '/client/vision')
          as Map<String, dynamic>;
      final counts = {
        for (final e in ((j['counts'] as Map?) ?? const {}).entries)
          '${e.key}': (e.value as num?)?.toInt() ?? 0
      };
      final server = {
        for (final id in (j['mine'] as List?) ?? const []) '$id'
      };
      // A vote made offline reaches the server now.
      for (final id in local.difference(server)) {
        await _send(id, true);
        counts[id] = (counts[id] ?? 0) + 1;
      }
      return VisionVotes(counts: counts, mine: local.union(server));
    } catch (_) {
      return VisionVotes(mine: local);
    }
  }

  Future<void> _send(String id, bool want) =>
      api.request('PUT', '/client/vision/$id', body: {'want': want});

  @override
  Future<void> setWant(String id, bool want) async {
    final local = await _local();
    want ? local.add(id) : local.remove(id);
    await _save(local);
    FirebaseSetup.logEvent('vision_vote', {'item': id, 'want': want ? 1 : 0});
    try {
      await _send(id, want);
    } catch (_) {
      // Kept on the device; sent again when the page next loads.
    }
  }
}
