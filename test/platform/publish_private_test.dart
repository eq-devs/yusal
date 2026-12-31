import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/home/pages/publish_post.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

/// Keeps what was sent out, as it was sent.
class Sent extends MockBackend {
  Sent() : super(latency: Duration.zero);
  final sentSnapshots = <DesignSnapshot>[];
  final sentPosts = <HousePost>[];
  @override
  Future<DesignSnapshot> saveSnapshot(DesignSnapshot snapshot) {
    sentSnapshots.add(snapshot);
    return super.saveSnapshot(snapshot);
  }

  @override
  Future<HousePost> publishPost(HousePost post) {
    sentPosts.add(post);
    return super.publishPost(post);
  }
}

/// A published house is its design: who was paid, what was quoted and what
/// the owner wrote in for themselves stay on the phone.
void main() {
  const secret = 'СЕКРЕТ-8701';
  HouseDocument house([String? region]) {
    var n = 0;
    final doc = createKazakhTemplate('2026-12-28T00:00:00Z', () => 'p${n++}');
    return HouseDocument(
        meta: doc.meta,
        mainEntranceOpeningId: doc.mainEntranceOpeningId,
        defaults: doc.defaults,
        footprint: doc.footprint,
        axes: doc.axes,
        floors: doc.floors,
        roof: doc.roof,
        extras: doc.extras.copyWith(
            notes: const {'site': secret},
            cost: CostSpec(
                region: region,
                items: const [
                  CostItem(id: 'i', name: 'Бригада $secret', price: 900000)
                ],
                paid: const {
                  'walls': 123456
                },
                details: CostDetails(offers: const [
                  Offer(id: 'o', vendor: secret, item: 'cement', unit: 'bag', prices: {0: 77777})
                ], events: const [
                  SiteEvent(
                      id: 'e',
                      kind: SiteEventKind.receive,
                      date: '2026-12-01',
                      item: 'cement',
                      quantity: 100,
                      vendor: secret,
                      note: secret)
                ]))));
  }

  Future<Sent> publish(WidgetTester t, {required bool cost, String? region}) async {
    appLang = AppLang.zh;
    t.view.physicalSize = const Size(400, 2200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final backend = Sent()..signInAs(SeedIds.owner);
    await t.pumpWidget(TestScope(
        repos: backend,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            home: PublishPostPage(entry: ProjectEntry('p', house(region))))));
    await t.pumpAndSettle();
    if (cost) {
      await t.tap(find.byKey(const Key('publish-cost')));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('发布'));
    await t.pumpAndSettle();
    expect(backend.sentPosts, hasLength(1));
    return backend;
  }

  testWidgets('nothing private goes out with a published house', (t) async {
    final sent = await publish(t, cost: true);
    expect(sent.sentPosts.single.estimatedCost, greaterThan(0));
    final s = sent.sentSnapshots.single;
    expect(s.lines, isNotEmpty);
    final all = jsonEncode([
      s.projectName,
      s.summary,
      s.planJson,
      for (final l in s.lines) [l.name, l.unit, l.quantity]
    ]);
    for (final private in [secret, '77777', '123456', 'Бригада']) {
      expect(all, isNot(contains(private)));
    }
  });

  testWidgets('as it opens, the cost and the place stay with the owner',
      (t) async {
    final sent = await publish(t, cost: false);
    expect(sent.sentPosts.single.estimatedCost, isNull);
    expect(sent.sentPosts.single.region, isEmpty);
    // On its page nothing stands where the place would.
    expect(houseFacts(sent.sentPosts.single), isNot(startsWith(' ·')));
    expect(find.text('阿拉木图'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the place is the one of the house, where the feed has it',
      (t) async {
    final almaty = await publish(t, cost: false, region: 'almaty');
    expect(almaty.sentPosts.single.region, 'almaty');
  });

  testWidgets('a city the feed does not have is not swapped for another',
      (t) async {
    final astana = await publish(t, cost: false, region: 'astana');
    expect(astana.sentPosts.single.region, isEmpty);
  });

  testWidgets('it says who will see it, and the place can be left out',
      (t) async {
    appLang = AppLang.zh;
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(TestScope(
        repos: Sent()..signInAs(SeedIds.owner),
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            home: PublishPostPage(entry: ProjectEntry('p', house('almaty'))))));
    await t.pumpAndSettle();
    // Beside the button, whatever part of the page is on screen.
    expect(find.text('所有人都能看到').hitTestable(), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('publish-region')));
    await t.pumpAndSettle();
    expect(find.text('阿拉木图'), findsOneWidget);
    await t.tap(find.byKey(const Key('publish-region')));
    await t.pumpAndSettle();
    await t.tap(find.text('不写地区'));
    await t.pumpAndSettle();
    expect(find.text('阿拉木图'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
