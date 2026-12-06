import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/ui/voice_slot.dart';

void main() {
  testWidgets('the orb steps aside while a dialog is open', (t) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(MaterialApp(
        navigatorKey: nav,
        navigatorObservers: [VoiceSlot.dialogs],
        home: const SizedBox()));
    final before = VoiceSlot.hidden.value;
    showDialog<void>(
        context: nav.currentContext!,
        builder: (_) => const AlertDialog(title: Text('Download')));
    await t.pumpAndSettle();
    expect(VoiceSlot.hidden.value, before + 1);
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(VoiceSlot.hidden.value, before);
  });
}
