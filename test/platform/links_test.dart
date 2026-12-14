import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/ui/links.dart';

void main() {
  test('a house link is its web route', () {
    expect(houseLink('post_aigerim'),
        'https://yusal-web.web.app/#/h/post_aigerim');
  });
}
