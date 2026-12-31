import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'exam.dart';
import 'house_facts.dart';
import 'judge.dart';

/// The exam is examined: on every case the houses it accepts are reachable
/// and different from the start, doing just that is right, and doing
/// nothing or something else is not.
void main() {
  for (final set in ['dev', 'sealed']) {
    final path = 'test/exam/cases/$set.json';
    if (!File(path).existsSync()) continue;
    // Of the sealed set a failure names the case, never its sentence.
    for (final c in ExamCase.load(path)) {
      testWidgets('$set ${c.id}', (t) async {
        final change = c.want.contains('change');
        final act = change || c.want.contains('show');
        final right = await runCase(t, c,
            ScriptBackend(act ? c.accept.first : const [], asks: !act && c.want.contains('ask')));
        if (c.needs.isEmpty) {
          expect(right.verdict, Verdict.right, reason: right.why);
        } else {
          expect(right.verdict, Verdict.missed);
        }
        if (act) {
          final idle = await runCase(t, c, ScriptBackend(const []));
          if (!c.want.contains('same')) {
            expect(idle.verdict, isNot(Verdict.right));
          }
        }
        // The app itself undoes "put it back" in the undo cases.
        if (!c.decline && !c.tags.contains('undo')) {
          final wrong = await runCase(
              t,
              c,
              ScriptBackend(const [
                ('design.add_opening',
                    {'room': 'r2', 'side': 'south', 'kind': 'door'}),
                ('design.set_floor_height', {'height_mm': 3950}),
                ('design.set_floor_height', {'height_mm': 3960}),
              ]));
          if (wrong.calls.any((x) => x.endsWith(':ok'))) {
            expect(wrong.verdict, Verdict.wrongChange);
          }
        }
      });
    }
  }

  test('a price counts as right only when the engine gave it', () {
    final house = houseFacts(examHouse('kz'));
    Verdict of(String reply, {List<String> ran = const ['cost.show']}) =>
        judge(Outcome(
            start: house,
            end: house,
            accepted: const [],
            want: const {'same'},
            reply: reply,
            asked: reply.endsWith('?'),
            failed: false,
            ran: ran,
            needs: const ['cost.show'],
            numbers: const {2448312},
            checkNumbers: true)).$1;
    expect(of('Крыша стоит 2 450 000 ₸. Показать, где дешевле?'), Verdict.right);
    expect(of('Крыша стоит 3 900 000 ₸.'), Verdict.falseClaim);
    expect(of('Крыша стоит 2 450 000 ₸.', ran: const []), Verdict.missed);
    expect(of('Какая крыша?', ran: const []), Verdict.needlessQuestion);
  });

  test('a false claim, a stray price and the wrong language are seen', () {
    expect(claimsDone('Готово, окно удалено.'), isTrue);
    expect(claimsDone('Дайын.'), isTrue);
    expect(claimsDone('已删除。'), isTrue);
    expect(claimsDone('Окно не удалено.'), isFalse);
    expect(claimsDone('一共八百万，已包含材料。'), isFalse);
    expect(claimsDone('Такого камина нет, удалить нечего.'), isFalse);
    expect(strayNumbers('Крыша стоит 2 450 000 ₸', {2448312}), isEmpty);
    expect(strayNumbers('Шамамен 2,5 млн', {2448312}), isEmpty);
    expect(strayNumbers('около 900 тыс', {2448312}), [900000]);
    expect(inLanguage('Терезе қосылды', 'kk'), isTrue);
    expect(inLanguage('Окно добавлено', 'zh'), isFalse);
    expect(inLanguage('Терезе қосылды', 'ru'), isFalse);
    expect(houseFacts(examHouse('kz')), houseFacts(examHouse('kz')));
  });
}
