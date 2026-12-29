// Run the cost UI regression suite with a real Android/iOS Flutter engine.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/cost/pages_test.dart' as pages;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // The suite supplies text with enterText. Do not also open the system
  // keyboard over the fixed-size test surface while the form is animating.
  setUp(() {
    binding.testTextInput.register();
    addTearDown(binding.testTextInput.unregister);
  });
  pages.main();
}
