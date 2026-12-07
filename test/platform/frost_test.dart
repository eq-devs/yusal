import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/ui/widgets.dart';

/// The app is flat: no surface blurs what is behind it (see [frostedGlass]).
void main() {
  Future<double> pump(WidgetTester t, TargetPlatform platform) async {
    late double alpha;
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            theme: ThemeData(platform: platform),
            home: Builder(builder: (context) {
              alpha = glassAlpha(context, 0.88);
              return const Frost(sigma: 14, child: SizedBox(height: 40));
            }))));
    return alpha;
  }

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('$platform draws a solid surface without a blur', (t) async {
      expect(await pump(t, platform), 1);
      expect(find.byType(BackdropFilter), findsNothing);
    });
  }

  testWidgets('debugFrostedGlass overrides the platform', (t) async {
    debugFrostedGlass = true;
    addTearDown(() => debugFrostedGlass = null);
    await pump(t, TargetPlatform.android);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });
}
