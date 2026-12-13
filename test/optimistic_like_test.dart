import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/home/widgets/house_card.dart';

/// Quick taps on a heart while its first send is on the way are buffered,
/// not dropped, and the server only ever hears one state at a time.
void main() {
  Future<({List<bool> sent, List<Completer<bool?>> answers})> mount(
      WidgetTester tester) async {
    final sent = <bool>[];
    final answers = <Completer<bool?>>[];
    await tester.pumpWidget(MaterialApp(
        home: OptimisticLike(
            liked: false,
            send: (on) {
              sent.add(on);
              final c = Completer<bool?>();
              answers.add(c);
              return c.future;
            },
            builder: (context, liked, toggle) => TextButton(
                onPressed: toggle, child: Text(liked ? 'on' : 'off')))));
    return (sent: sent, answers: answers);
  }

  testWidgets('taps during a send end on the last choice', (tester) async {
    final m = await mount(tester);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    expect(find.text('on'), findsOneWidget);
    // Off, then on again, while the first send is still out.
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    expect(find.text('off'), findsOneWidget);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    expect(m.sent, [true]);
    m.answers.single.complete(true);
    await tester.pump();
    // Already where the user ended: nothing more to send.
    expect(m.sent, [true]);
    expect(find.text('on'), findsOneWidget);
  });

  testWidgets('a change of mind is sent after the first answer',
      (tester) async {
    final m = await mount(tester);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    expect(m.sent, [true]);
    m.answers[0].complete(true);
    await tester.pump();
    expect(m.sent, [true, false]);
    expect(find.text('off'), findsOneWidget);
    m.answers[1].complete(false);
    await tester.pump();
    expect(find.text('off'), findsOneWidget);
  });

  testWidgets('a failed send goes back to the server state', (tester) async {
    final m = await mount(tester);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    m.answers.single.complete(null);
    await tester.pump();
    expect(find.text('off'), findsOneWidget);
  });
}
