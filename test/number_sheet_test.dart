// The sheet one figure is typed on: what it cannot read stays on it and
// says so under the field, instead of closing as if it had been taken.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';

void main() {
  Future<List<String?>> open(WidgetTester t,
      {bool number = true, double? Function(String)? reads}) async {
    final answers = <String?>[];
    await t.pumpWidget(MaterialApp(
        theme: buildPlatformTheme(YTokens.light),
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () async => answers.add(await promptText(context,
                        title: 'Price',
                        initial: '',
                        cancel: 'Cancel',
                        ok: 'OK',
                        number: number,
                        reads: reads)),
                    child: const Text('ask'))))));
    await t.tap(find.text('ask'));
    await t.pumpAndSettle();
    return answers;
  }

  testWidgets('a figure it cannot read stays on the sheet, and says so',
      (t) async {
    final answers = await open(t);
    await t.enterText(find.byType(TextField), '3..2');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(answers, isEmpty);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('请输入数字'), findsOneWidget);
    // Put right, it says nothing more: no wait for the next press.
    await t.enterText(find.byType(TextField), '3,6');
    await t.pump();
    expect(find.text('请输入数字'), findsNothing);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(answers, ['3,6']);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the keyboard\'s own "done" is held to the same', (t) async {
    final answers = await open(t);
    await t.enterText(find.byType(TextField), 'abc');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(answers, isEmpty);
    expect(find.text('请输入数字'), findsOneWidget);
  });

  testWidgets('nothing typed leaves: the caller takes it as no value',
      (t) async {
    final answers = await open(t);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(answers, ['']);
  });

  testWidgets('money is read the way money is written', (t) async {
    final answers = await open(t, reads: parseAmount);
    await t.enterText(find.byType(TextField), '30 млн');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(answers, ['30 млн']);
  });

  testWidgets('words are not checked', (t) async {
    final answers = await open(t, number: false);
    await t.enterText(find.byType(TextField), 'Village house');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(answers, ['Village house']);
  });
}
