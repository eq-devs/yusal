import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/features/shell/widgets/my_home.dart';
import 'package:yusal/features/voice/actions/nav.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/app.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'http.dart';
import 'mock/backend.dart';

export 'http.dart';
export 'mock/backend.dart';

/// The provider overrides for [repos]: a [Backend] fake or a [TestHttp].
List<Override> overridesFor(Object repos) => switch (repos) {
      final TestHttp h => h.overrides,
      final Backend b => mockOverrides(b),
      _ => throw ArgumentError.value(repos, 'repos'),
    };

/// What the app root gives every page, for tests that pump a page alone:
/// the backend behind every repository provider and the design store.
class TestScope extends StatelessWidget {
  const TestScope(
      {super.key,
      required this.repos,
      this.store,
      this.extra = const [],
      required this.child});

  /// A [Backend] fake or a [TestHttp].
  final Object repos;
  final ProjectStore? store;

  /// Overrides for repositories [repos] does not serve.
  final List<Override> extra;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (store != null) ProjectStore.app = store!;
    return ProviderScope(
        overrides: [...overridesFor(repos), ...extra], child: child);
  }
}

/// The whole app over [repos] (a [Backend] fake or a [TestHttp]) and
/// [store], signing in through the real login page.
Widget testApp(Object repos, {ProjectStore? store, Key? key}) {
  Routes.pages = appPage;
  if (store != null) ProjectStore.app = store;
  return ProviderScope(
      key: key, overrides: overridesFor(repos), child: const HouseApp());
}

/// Reads [provider] once against [repos] and [store], as a page would.
Future<T> readOnce<T>(Backend repos, ProjectStore store,
    ProviderListenable<Future<T>> provider) async {
  ProjectStore.app = store;
  final container = ProviderContainer(overrides: mockOverrides(repos));
  try {
    return await container.read(provider);
  } finally {
    container.dispose();
  }
}

/// Opens Discover. The app opens on My home, so a test of the shared
/// houses goes there first.
Future<void> openDiscover(WidgetTester t) async {
  final shell = find.byType(PlatformShell);
  if (shell.evaluate().isEmpty) return;
  (t.state(shell) as ShellTabs).goTab(ShellTab.explore);
  await t.pumpAndSettle();
}

/// Opens My houses, the page that arranges every design, as My home's
/// sheet of houses does.
Future<void> openMyHouses(WidgetTester t) async {
  final shell = find.byType(PlatformShell);
  (t.state(shell) as ShellTabs).goTab(ShellTab.houses);
  await t.pumpAndSettle();
  t.widget<MyHome>(find.byType(MyHome)).onAllHouses();
  await t.pumpAndSettle();
}
