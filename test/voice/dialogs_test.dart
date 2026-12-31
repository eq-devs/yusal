import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/settings/settings.dart';

/// What voice asks before it takes something away, and the line of what it
/// has noted of a house.
void main() {
  setUp(() => appLang = AppLang.zh);

  final action = appActions['design.create_house']!;

  /// Opens the warning for [caution], taps [key] and gives the answer.
  Future<Heed> answer(WidgetTester t, Caution caution, Finder button) async {
    late BuildContext page;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      page = context;
      return const SizedBox();
    })));
    final heed = warnAction(page, action, const Args({}), caution);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-warn')), findsOneWidget);
    expect(find.textContaining(caution.lost), findsOneWidget);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('voice-warn')), findsNothing);
    return heed;
  }

  testWidgets('a warning names what goes; cancel and remove answer it',
      (t) async {
    const caution = Caution('3 个房间');
    expect(await answer(t, caution, find.text(cancelText)), Heed.cancel);
    expect(
        await answer(t, caution, find.byKey(const Key('voice-warn-proceed'))),
        Heed.proceed);
  });

  testWidgets('a way that keeps everything is offered beside replacing',
      (t) async {
    const caution = Caution('二楼', instead: '另存为新方案');
    expect(await answer(t, caution, find.text('另存为新方案')), Heed.instead);
    expect(
        await answer(t, caution, find.byKey(const Key('voice-warn-proceed'))),
        Heed.proceed);
  });

  test('the line of a house: area without sides, bedrooms, entrance', () {
    expect(
        briefLine(const {'area_m2': 120, 'bedrooms': 3, 'entrance': 'south'}),
        '120 平米 · 3 间卧室 · 入口朝南');
    // The sides say more than the area.
    expect(briefLine(const {'width_m': 12, 'depth_m': 10, 'area_m2': 120}),
        '12 × 10 米');
  });
}
