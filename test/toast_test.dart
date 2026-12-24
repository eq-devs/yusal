import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/ui/toast.dart';

void main() {
  testWidgets(
      'a toast is a small pill under the bar that leaves by itself, one at a '
      'time', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late BuildContext page;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            appBar: AppBar(title: const Text('Page')),
            body: Builder(builder: (context) {
              page = context;
              return const SizedBox.expand();
            }))));
    showToast(page, '已保存');
    await t.pumpAndSettle();
    final pill = t.getRect(find.byType(Material).last);
    // Small, as wide as its words, clear of the bar and of the bottom half.
    expect(pill.width, lessThan(200));
    expect(pill.height, lessThanOrEqualTo(44));
    expect(pill.top, greaterThanOrEqualTo(56));
    expect(pill.bottom, lessThan(844 / 4));
    expect(find.byType(SnackBar), findsNothing);

    // A new one replaces it.
    var undone = false;
    showToast(page, '已删除', actionLabel: '撤销', action: () => undone = true);
    await t.pumpAndSettle();
    expect(find.byType(ToastPill), findsOneWidget);
    expect(find.text('已保存'), findsNothing);
    final action = find.byKey(const Key('toast-action'));
    expect(t.getSize(action).height, greaterThanOrEqualTo(44));
    await t.tap(action);
    await t.pumpAndSettle();
    expect(undone, isTrue);
    expect(find.byType(ToastPill), findsNothing);

    // It leaves by itself.
    showToast(page, '已保存');
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.byType(ToastPill), findsNothing);
  });

  testWidgets(
      'the chance a toast offers passes once, however it goes, unless taken',
      (t) async {
    late BuildContext page;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (context) {
      page = context;
      return const SizedBox.expand();
    }))));
    var undone = 0;
    var passed = 0;
    void show() => showToast(page, 'Deleted',
        actionLabel: 'Undo', action: () => undone++, onPassed: () => passed++);

    // Its time runs out.
    show();
    await t.pump();
    await t.pump(toastActionTime - const Duration(milliseconds: 1));
    expect(passed, 0);
    await t.pump(const Duration(milliseconds: 1));
    await t.pumpAndSettle();
    expect((undone, passed), (0, 1));

    // Another takes its place: the first has passed, at once.
    show();
    await t.pump();
    showToast(page, 'Saved');
    expect((undone, passed), (0, 2));
    await t.pumpAndSettle(const Duration(seconds: 3));

    // The button is pressed: taken, not passed, also once it has left.
    show();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('toast-action')));
    await t.pumpAndSettle();
    expect((undone, passed), (1, 2));

    // Sent away by a tap on its words.
    show();
    await t.pumpAndSettle();
    await t.tap(find.text('Deleted'));
    await t.pumpAndSettle();
    expect((undone, passed), (1, 3));

    // The app leaves the screen: it does not wait.
    show();
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    expect((undone, passed), (1, 4));
    expect(find.byType(ToastPill), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

    // What it stands on is taken down.
    show();
    await t.pump();
    await t.pumpWidget(const SizedBox());
    expect((undone, passed), (1, 5));
    await t.pump(toastActionTime);
    expect((undone, passed), (1, 5));
  });

  testWidgets('a long message wraps inside the screen at large text',
      (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late BuildContext page;
    await t.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!),
        home: Builder(builder: (context) {
          page = context;
          return const Scaffold();
        })));
    showToast(page,
        'Не удалось создать, проверьте свободное место на устройстве',
        actionLabel: 'Отменить', action: () {});
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final pill = t.getRect(find.byType(ToastPill));
    expect(pill.left, greaterThanOrEqualTo(0));
    expect(pill.right, lessThanOrEqualTo(320));
  });
}
