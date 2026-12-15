import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/features/voice/actions/nav.dart';

/// Opens one of the shell's pages (see `ShellTab`) the way the assistant
/// does. A phone has no tab bar: its own ways in (the floating corner,
/// the house's menu) are tested in home_board_test.dart.
Future<void> openShellTab(WidgetTester t, int tab) async {
  (t.state(find.byType(PlatformShell)) as ShellTabs).goTab(tab);
  await t.pumpAndSettle();
}
