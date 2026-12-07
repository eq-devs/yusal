import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/vision/model/vision.dart';
import 'package:yusal/features/vision/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/vision/repository/vision_repository.dart';
import 'package:yusal/service/api/api_client.dart';

/// A server holding one install's choices and everyone's counts.
class _Server {
  final need = <String, int>{'hire': 6};
  final no = <String, int>{'hire': 1};
  final mine = <String, String>{};
  bool down = false;

  Future<http.Response> handle(http.Request r) async {
    if (down) throw http.ClientException('offline');
    http.Response ok(Object data) =>
        http.Response(jsonEncode({'success': true, 'data': data}), 200,
            headers: {'content-type': 'application/json'});
    if (r.method == 'GET') {
      return ok({
        'counts': need,
        'no': no,
        'mine': [
          for (final e in mine.entries)
            if (e.value == 'need') e.key
        ],
        'mine_no': [
          for (final e in mine.entries)
            if (e.value == 'no') e.key
        ],
      });
    }
    final id = r.url.pathSegments.last;
    final choice = (jsonDecode(r.body) as Map)['choice'] as String;
    final was = mine.remove(id);
    if (was != null) (was == 'need' ? need : no).update(id, (n) => n - 1);
    if (choice.isNotEmpty) {
      mine[id] = choice;
      (choice == 'need' ? need : no)
          .update(id, (n) => n + 1, ifAbsent: () => 1);
    }
    return ok({'id': id, 'choice': choice});
  }
}

void main() {
  late _Server server;
  late HttpVisionRepository repo;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    repo = HttpVisionRepository(
        ApiClient('https://api.test', client: MockClient(server.handle)));
  });

  test('need, not needed and taking back reach the server', () async {
    await repo.setChoice('chat', VisionChoice.need);
    await repo.setChoice('hire', VisionChoice.no);
    var v = await repo.votes();
    expect(v.mine, {'chat': VisionChoice.need, 'hire': VisionChoice.no});
    expect(v.need['hire'], 6);
    expect(v.no['hire'], 2);

    await repo.setChoice('hire', null);
    v = await repo.votes();
    expect(v.mine, {'chat': VisionChoice.need});
    expect(v.no['hire'], 1);
  });

  test('a choice made offline shows at once and is sent later', () async {
    server.down = true;
    await repo.setChoice('site', VisionChoice.no);
    expect((await repo.votes()).mine, {'site': VisionChoice.no});
    expect(server.mine, isEmpty);

    server.down = false;
    final v = await repo.votes();
    expect(server.mine, {'site': 'no'});
    expect(v.mine, {'site': VisionChoice.no});
    expect(v.no['site'], 1);
  });

  test('a vote from before "not needed" is kept as a need', () async {
    SharedPreferences.setMockInitialValues({
      'vision.wants': ['quotes']
    });
    server.down = true;
    expect((await repo.votes()).mine, {'quotes': VisionChoice.need});
    server.down = false;
    await repo.votes();
    expect(server.mine, {'quotes': 'need'});
  });

  testWidgets(
      'each feature answers need or not, and a second tap takes it back',
      (t) async {
    await t.pumpWidget(ProviderScope(
        overrides: [visionRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: VisionPage())));
    await t.pumpAndSettle();

    expect(find.byKey(const Key('vision-count-hire')), findsOneWidget);
    expect(find.byKey(const Key('vision-count-chat')), findsNothing);

    final need = find.byKey(const Key('vision-need-chat'));
    await Scrollable.ensureVisible(t.element(need), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(need);
    await t.pumpAndSettle();
    expect(t.widget(need), isA<FilledButton>());
    expect(server.mine, {'chat': 'need'});

    await t.tap(find.byKey(const Key('vision-no-chat')));
    await t.pumpAndSettle();
    expect(t.widget(need), isA<OutlinedButton>());
    expect(server.mine, {'chat': 'no'});

    await t.tap(find.byKey(const Key('vision-no-chat')));
    await t.pumpAndSettle();
    expect(server.mine, isEmpty);
  });

  for (final lang in AppLang.values) {
    testWidgets('every feature opens as a screen to try, in $lang', (t) async {
      appLang = lang;
      addTearDown(() => appLang = AppLang.zh);
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
          overrides: [visionRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: child!),
              home: const VisionPage())));
      await t.pumpAndSettle();
      for (final item in visionItems) {
        final open = find.byKey(Key('vision-preview-${item.id}'));
        await Scrollable.ensureVisible(t.element(open), alignment: 0.5);
        await t.pumpAndSettle();
        await t.tap(open);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('preview-note')), findsOneWidget);
        expect(t.takeException(), isNull, reason: item.id);
        await t.pageBack();
        await t.pumpAndSettle();
      }
    });
  }

  testWidgets('a preview answers to taps, and its answer is the vote',
      (t) async {
    await t.pumpWidget(ProviderScope(
        overrides: [visionRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: VisionPage())));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('vision-preview-hire')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('preview-crew-1')));
    await t.pumpAndSettle();
    expect(find.byIcon(YIcons.check), findsOneWidget);
    await t.tap(find.byKey(const Key('preview-need-hire')));
    await t.pumpAndSettle();
    expect(server.mine, {'hire': 'need'});
    await t.pageBack();
    await t.pumpAndSettle();
    expect(t.widget(find.byKey(const Key('vision-need-hire'))),
        isA<FilledButton>());
  });

  testWidgets('the page is the way from a drawing to a house', (t) async {
    await t.pumpWidget(ProviderScope(
        overrides: [visionRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: VisionPage())));
    await t.pumpAndSettle();
    // Every feature belongs to exactly one stage.
    expect([for (final s in visionStages) ...s.items]..sort(),
        [for (final i in visionItems) i.id]..sort());
    // What works today is said first; a stage's row leads to its features.
    expect(find.text('现在可用'), findsOneWidget);
    await t.tap(find.byKey(const Key('vision-stage-2')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('vision-schedule')).hitTestable(),
        findsOneWidget);
  });

  testWidgets('the schedule, the plan and the jobs answer to taps', (t) async {
    await t.pumpWidget(ProviderScope(
        overrides: [visionRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: VisionPage())));
    await t.pumpAndSettle();
    Future<void> open(String id) async {
      final card = find.byKey(Key('vision-preview-$id'));
      await Scrollable.ensureVisible(t.element(card), alignment: 0.5);
      await t.pumpAndSettle();
      await t.tap(card);
      await t.pumpAndSettle();
    }

    await open('schedule');
    expect(find.textContaining('砖'), findsOneWidget);
    await t.tap(find.byKey(const Key('preview-week-2')));
    await t.pumpAndSettle();
    expect(find.textContaining('木工 3 人'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();

    await open('plan');
    expect(find.text('已完成 3 / 8 步'), findsOneWidget);
    await t.tap(find.byKey(const Key('preview-task-3')));
    await t.pumpAndSettle();
    expect(find.text('已完成 4 / 8 步'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();

    await open('jobs');
    await t.tap(find.byKey(const Key('preview-trade-3')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('preview-apply-1')), findsNothing);
    final apply = find.byKey(const Key('preview-apply-3'));
    await t.tap(apply);
    await t.pumpAndSettle();
    expect(t.widget(apply), isA<OutlinedButton>());
    expect(t.takeException(), isNull);
  });
}
