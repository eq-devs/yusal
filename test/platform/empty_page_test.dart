// An empty page stands in the middle of the width it is given, whatever
// the length of its title: as the body of a page it used to stand against
// the left edge unless the title was long enough to fill the width.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/test_scope.dart';

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
  });
  tearDown(() => appLang = AppLang.zh);

  testWidgets('as the body of a page, with a short title', (t) async {
    await t.pumpWidget(MaterialApp(
        theme: buildTheme(Tokens.light),
        home: Scaffold(
            appBar: AppBar(),
            body: EmptyState(
                icon: Icons.home_outlined,
                title: 'None',
                action: FilledButton(
                    onPressed: () {}, child: const Text('Add'))))));
    await t.pumpAndSettle();
    final middle = t.getSize(find.byType(Scaffold)).width / 2;
    expect(t.getCenter(find.text('None')).dx, middle);
    expect(t.getCenter(find.byType(FilledButton)).dx, middle);
    // Under the bar, as it was: only its place across the page is set.
    expect(t.getTopLeft(find.byType(EmptyState)).dy,
        t.getBottomLeft(find.byType(AppBar)).dy);
  });

  testWidgets('where it is already put in the middle, it stays as it was',
      (t) async {
    await t.pumpWidget(MaterialApp(
        theme: buildTheme(Tokens.light),
        home: const Scaffold(
            body: Center(
                child:
                    EmptyState(icon: Icons.home_outlined, title: 'None')))));
    await t.pumpAndSettle();
    final page = t.getRect(find.byType(Scaffold));
    expect(t.getCenter(find.text('None')).dx, page.center.dx);
    expect(t.getCenter(find.byType(EmptyState)).dy, page.center.dy);
  });

  testWidgets('signed out, the notices ask to sign in from the middle',
      (t) async {
    await t.pumpWidget(TestScope(
        repos: MockBackend(latency: Duration.zero),
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            theme: buildTheme(Tokens.light), home: const NoticesPage())));
    await t.pumpAndSettle();
    final middle = t.getSize(find.byType(Scaffold)).width / 2;
    expect(t.getCenter(find.text('Sign in to see your notifications')).dx,
        middle);
    expect(t.getCenter(find.byType(FilledButton)).dx, middle);
  });
}
