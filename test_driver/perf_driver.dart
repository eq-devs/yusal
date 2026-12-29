import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver.dart';

/// Driver for `integration_test/editor_perf_test.dart` and
/// `perf_baseline_test.dart`; prints the figures the test reports and writes
/// them to PERF_OUT (build/editor_perf.json), with PERF_DEVICE and the date.
Future<void> main() => integrationDriver(responseDataCallback: (data) async {
      if (data == null) return;
      final env = Platform.environment;
      final text = const JsonEncoder.withIndent('  ').convert({
        'date': DateTime.now().toIso8601String().substring(0, 10),
        if (env['PERF_DEVICE'] case final device?) 'device': device,
        if (env['PERF_NOTE'] case final note?) 'note': note,
        ...data,
      });
      stdout.writeln('EDITOR_PERF $text');
      final out = File(env['PERF_OUT'] ?? 'build/editor_perf.json');
      await out.parent.create(recursive: true);
      await out.writeAsString('$text\n');
    });
