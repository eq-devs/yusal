import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/repository/share_repository.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';

/// The links one design was sent to builders with, and their answers.
final builderLinksProvider = FutureProvider.autoDispose
    .family<List<BuilderLink>, String>((ref, projectId) async {
  final links = await ref.watch(shareRepositoryProvider).links(projectId);
  unawaited(_countNew(links));
  return links;
});

const _seenKey = 'builder.answers.seen';

/// Counts each answer once on this device. What was seen stays here: the
/// event itself says nothing of whose it is.
Future<void> _countNew(List<BuilderLink> links) async {
  final here = {
    for (final l in links)
      for (final q in l.quotes) q.id
  };
  if (here.isEmpty) return;
  try {
    final p = await SharedPreferences.getInstance();
    final seen = {...?p.getStringList(_seenKey)};
    final fresh = here.difference(seen);
    if (fresh.isEmpty) return;
    await p.setStringList(_seenKey, [...seen, ...fresh]);
    for (final _ in fresh) {
      Funnel.builderPriceReceived();
    }
  } catch (e, s) {
    FirebaseSetup.report(e, s, where: 'builder_links.seen');
  }
}
