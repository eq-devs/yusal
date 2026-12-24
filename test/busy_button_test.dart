import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/features/shared/ui/widgets.dart';

/// A main button's wait is marked only once it is long enough to notice.
void main() {
  Widget page(Future<void> Function() action) => MaterialApp(
      home: Scaffold(
          body: Center(child: BusyButton(label: 'Save', onPressed: action))));

  testWidgets('an action that ends at once keeps the label: no spinner flashes',
      (t) async {
    var runs = 0;
    await t.pumpWidget(page(() async => runs++));
    await t.tap(find.text('Save'));
    await t.pump();
    expect(find.byType(ButtonSpinner), findsNothing);
    await t.pumpAndSettle();
    expect(find.byType(ButtonSpinner), findsNothing);
    expect(runs, 1);
  });

  testWidgets('a longer one shows the spinner, and a second tap sends nothing',
      (t) async {
    final done = Completer<void>();
    var runs = 0;
    await t.pumpWidget(page(() {
      runs++;
      return done.future;
    }));
    final size = t.getSize(find.byType(FilledButton));
    await t.tap(find.text('Save'));
    await t.pump();
    // Not yet: the label is still there, and the button is already held.
    expect(find.byType(ButtonSpinner), findsNothing);
    await t.tap(find.text('Save'), warnIfMissed: false);
    await t.pump(Motion.patience - const Duration(milliseconds: 20));
    expect(find.byType(ButtonSpinner), findsNothing);
    await t.pump(const Duration(milliseconds: 20));
    await t.pump();
    expect(find.byType(ButtonSpinner), findsOneWidget);
    // The button keeps its size while it waits.
    expect(t.getSize(find.byType(FilledButton)), size);
    expect(runs, 1);
    done.complete();
    await t.pumpAndSettle();
    expect(find.byType(ButtonSpinner), findsNothing);
    expect(find.text('Save'), findsOneWidget);
    // And it takes a press again.
    await t.tap(find.text('Save'));
    await t.pump();
    expect(runs, 2);
    await t.pumpAndSettle();
  });
}
