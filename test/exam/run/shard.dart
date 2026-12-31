import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../exam.dart';

/// Puts every [of]th case, from [n], to the gateway of GATEWAY_URL and
/// writes what came of it to EXAM_OUT. scripts/assistant_exam.sh runs it.
void runShard(int n, int of) {
  final env = Platform.environment;
  final url = env['GATEWAY_URL'];
  final out = env['EXAM_OUT'];
  if (url == null || out == null) {
    test('needs a gateway', () {}, skip: 'see docs/ai/exam.md');
    return;
  }
  final only = env['EXAM_ONLY'];
  final cases =
      ExamCase.load('test/exam/cases/${env['EXAM_SET'] ?? 'dev'}.json');
  final file = File('$out/rows-$n.jsonl')..writeAsStringSync('');
  for (final (i, c) in cases.indexed) {
    if (i % of != n || (only != null && !RegExp(only).hasMatch(c.id))) continue;
    testWidgets(c.id, (t) async {
      SharedPreferences.setMockInitialValues({});
      HttpOverrides.global = null; // the test binding blocks the network
      final row = await runCase(
          t, c, GatewayBackend(url, env['GATEWAY_KEY'] ?? '', 'exam-${c.id}'));
      file.writeAsStringSync('${jsonEncode(row.toJson())}\n',
          mode: FileMode.append);
    }, timeout: const Timeout(Duration(minutes: 8)));
  }
}
