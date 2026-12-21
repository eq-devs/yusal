import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upgrader/upgrader.dart';
import 'package:version/version.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/update_prompt.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/update/store_update.dart';

final class _FakeUpdates implements StoreUpdates {
  final _releases = StreamController<StoreRelease>.broadcast();
  int shownCount = 0;
  int opened = 0;
  @override
  Stream<StoreRelease> get releases => _releases.stream;
  @override
  Future<void> start() async {}
  @override
  Future<void> shown() async => shownCount++;
  @override
  Future<void> openStore() async => opened++;
  void offer(StoreRelease r) => _releases.add(r);
}

/// The store has [store]; the phone runs [installed].
final class _Store extends UpgraderStore {
  _Store(this.store, {this.minimum});
  final String store;
  final String? minimum;
  @override
  Future<UpgraderVersionInfo> getVersionInfo(
          {required UpgraderState state,
          required Version installedVersion,
          required String? country,
          required String? language}) async =>
      UpgraderVersionInfo(
          appStoreListingURL: 'https://apps.apple.com/app/id1',
          appStoreVersion: Version.parse(store),
          installedVersion: installedVersion,
          minAppVersion: minimum == null ? null : Version.parse(minimum!),
          releaseNotes: '\n  Faster 3D\n\nNew roofs \n a\n b\n c');
}

Upgrader _upgrader(String store, {String installed = '0.4.0', String? min}) {
  final upgrader = Upgrader(
      storeController: UpgraderStoreController(
          onAndroid: () => _Store(store, minimum: min),
          oniOS: () => _Store(store, minimum: min)),
      upgraderOS: MockUpgraderOS(ios: true))
    ..installPackageInfo(
        packageInfo: PackageInfo(
            appName: 'Üisal',
            packageName: 'com.yusal.client',
            version: installed,
            buildNumber: '16'));
  return upgrader;
}

Widget _app(GlobalKey<NavigatorState> nav) => MaterialApp(
    navigatorKey: nav,
    theme: buildPlatformTheme(YTokens.light),
    home: const Scaffold(body: Text('home')));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appLang = AppLang.en;
  });

  group('store versions', () {
    test('a newer store version is offered, with trimmed notes', () async {
      final updates = UpgraderStoreUpdates(_upgrader('0.5.0'));
      final got = <StoreRelease>[];
      final sub = updates.releases.listen(got.add);
      addTearDown(sub.cancel);
      await updates.start();
      await pumpEventQueue();
      // Each state change while it checks says so again; the prompt shows
      // one sheet at a time.
      expect(got, isNotEmpty);
      expect(got.last.version, '0.5.0');
      expect(got.last.required, isFalse);
      expect(got.last.notes, 'Faster 3D\nNew roofs\na\nb');
    });

    test('the same version or an older one is not offered', () async {
      for (final store in ['0.4.0', '0.3.9']) {
        final updates = UpgraderStoreUpdates(_upgrader(store));
        final got = <StoreRelease>[];
        final sub = updates.releases.listen(got.add);
        await updates.start();
        await pumpEventQueue();
        await sub.cancel();
        expect(got, isEmpty, reason: store);
      }
    });

    test('below the minimum version the update is required', () async {
      final updates = UpgraderStoreUpdates(_upgrader('0.6.0', min: '0.5.0'));
      final got = <StoreRelease>[];
      final sub = updates.releases.listen(got.add);
      addTearDown(sub.cancel);
      await updates.start();
      await pumpEventQueue();
      expect(got.last.required, isTrue);
    });
  });

  group('the sheet', () {
    testWidgets('an optional update offers Later and Update', (t) async {
      final nav = GlobalKey<NavigatorState>();
      final updates = _FakeUpdates();
      await t.pumpWidget(_app(nav));
      await StoreUpdatePrompt(updates, nav).start();
      updates.offer(const StoreRelease(version: '0.5.0', notes: 'New roofs'));
      await t.pump();
      // Said twice while the sheet is up: still one sheet.
      updates.offer(const StoreRelease(version: '0.5.0', notes: 'New roofs'));
      await t.pumpAndSettle();
      expect(find.text('A new version is out'), findsOneWidget);
      expect(find.text('New roofs'), findsOneWidget);
      expect(updates.shownCount, 1);

      await t.tap(find.text('Update'));
      await t.pumpAndSettle();
      expect(updates.opened, 1);
      expect(find.text('A new version is out'), findsNothing);
    });

    testWidgets('Later closes it without opening the store', (t) async {
      final nav = GlobalKey<NavigatorState>();
      final updates = _FakeUpdates();
      await t.pumpWidget(_app(nav));
      await StoreUpdatePrompt(updates, nav).start();
      updates.offer(const StoreRelease(version: '0.5.0'));
      await t.pumpAndSettle();
      await t.tap(find.text('Later'));
      await t.pumpAndSettle();
      expect(find.text('A new version is out'), findsNothing);
      expect(updates.opened, 0);
    });

    testWidgets('an optional update waits while a page is open', (t) async {
      final nav = GlobalKey<NavigatorState>();
      final updates = _FakeUpdates();
      await t.pumpWidget(_app(nav));
      await StoreUpdatePrompt(updates, nav).start();
      nav.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('editor'))));
      await t.pumpAndSettle();
      updates.offer(const StoreRelease(version: '0.5.0'));
      await t.pumpAndSettle();
      expect(find.text('A new version is out'), findsNothing);
      expect(updates.shownCount, 0);
    });

    testWidgets('a required update shows anywhere and cannot be closed',
        (t) async {
      final nav = GlobalKey<NavigatorState>();
      final updates = _FakeUpdates();
      await t.pumpWidget(_app(nav));
      await StoreUpdatePrompt(updates, nav).start();
      nav.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('editor'))));
      await t.pumpAndSettle();
      updates.offer(const StoreRelease(version: '0.6.0', required: true));
      await t.pumpAndSettle();
      expect(find.text('A new version is out'), findsOneWidget);
      expect(find.text('Later'), findsNothing);

      // Neither back nor a tap outside closes it.
      await nav.currentState!.maybePop();
      await t.pumpAndSettle();
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
      expect(find.text('A new version is out'), findsOneWidget);

      await t.tap(find.text('Update'));
      await t.pumpAndSettle();
      expect(updates.opened, 1);
      expect(find.text('A new version is out'), findsOneWidget);
    });
  });
}
