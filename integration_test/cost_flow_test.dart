// Run the cost UI regression suite with a real Android/iOS Flutter engine.
import 'package:integration_test/integration_test.dart';

import '../test/cost/pages_test.dart' as pages;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  pages.main();
}
