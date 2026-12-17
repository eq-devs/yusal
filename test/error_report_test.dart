import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';

void main() {
  tearDown(() => FirebaseSetup.onReport = null);

  test('a reported error reaches the hook with its place', () {
    final seen = <(Object, String)>[];
    FirebaseSetup.onReport = (e, _, where) => seen.add((e, where));
    final error = StateError('disk gone');
    FirebaseSetup.report(error, StackTrace.current, where: 'test.place');
    expect(seen, [(error, 'test.place')]);
  });

  test('a server answer or no connection is not reported', () {
    final seen = <String>[];
    FirebaseSetup.onReport = (_, __, where) => seen.add(where);
    FirebaseSetup.report(const ApiFailure(ApiCodes.network), StackTrace.current,
        where: 'test.place');
    expect(seen, isEmpty);
  });

  test('without Firebase a report does nothing and never throws', () {
    expect(FirebaseSetup.ready, isFalse);
    expect(
        () => FirebaseSetup.report(
            const FormatException('bad', '{"name":1'), StackTrace.current,
            where: 'test.place'),
        returnsNormally);
  });
}
