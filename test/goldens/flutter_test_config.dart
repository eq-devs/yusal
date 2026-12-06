// The pictures are written on macOS. Other systems smooth a few edge pixels
// differently (25 of 480,000 on Linux), so a difference that small passes;
// anything a person could see still fails.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../flutter_test_config.dart' as root;

/// The share of pixels that may differ: 0.05 %, about 240 of an 800 × 600
/// picture.
const _tolerance = 0.0005;

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final previous = goldenFileComparator;
  if (previous is LocalFileComparator) {
    goldenFileComparator = _Tolerant(previous.basedir.resolve('x.dart'));
  }
  // This file takes the place of test/flutter_test_config.dart here.
  await root.testExecutable(testMain);
}

class _Tolerant extends LocalFileComparator {
  _Tolerant(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
        imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent <= _tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
