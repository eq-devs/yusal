// Every benchmark in one run, on the device it is for: the engine and both
// painters, then the editor's frames. scripts/perf.sh runs it and keeps the
// numbers in docs/perf/.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/perf/baseline_test.dart' show measureRender;
import '../test/perf/engine_bench.dart';
import 'editor_perf_test.dart' as editor;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('engine and painters', (t) async {
    final (runs, warmUp) = (20, 5);
    binding.reportData = {
      'mode': kReleaseMode
          ? 'release'
          : kProfileMode
              ? 'profile'
              : 'debug',
      'engine': {
        for (final (name, plan) in [
          ('typical', typicalPlan()),
          ('large', largePlan())
        ])
          name: {
            ...measurePlan(plan, runs: runs, warmUp: warmUp),
            ...measureRender(plan, runs: runs, warmUp: warmUp),
          }
      },
    };
  });

  editor.main();
}
