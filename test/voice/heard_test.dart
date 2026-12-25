import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/voice/model/heard.dart';
import 'package:yusal/service/voice/number_runs.dart';

void main() {
  group('fixHeard', () {
    test('a bedroom heard as Spain or near it is a bedroom', () {
      expect(fixHeard('Үшінші испаниядағы кереуетті жылжыт'),
          'Үшінші спальнядағы кереуетті жылжыт');
      expect(fixHeard('бірінші испанияға кереует қой'),
          'бірінші спальняға кереует қой');
      expect(fixHeard('4 спанясы бар үй'), '4 спальнясы бар үй');
      expect(fixHeard('спаньяның орнын ауыстыр'), 'спальняның орнын ауыстыр');
      expect(
          fixHeard('Екінші спальядағы шифонер'), 'Екінші спальнядағы шифонер');
      expect(fixHeard('спайниядағы шкаф'), 'спальнядағы шкаф');
      expect(fixHeard('спарниядағы шкаф'), 'спальнядағы шкаф');
      expect(fixHeard('Испания'), 'Спальня');
      expect(fixHeard('4 свальняның'),
          '4 свальняның'.replaceFirst('свальн', 'спальн'));
      expect(fixHeard('спайненің орны'), 'спальняның орны');
    });

    test('a bath heard as a banana is a bath', () {
      expect(fixHeard('Бананы солтүстік жаққа үлкейт'),
          'Ваннаны солтүстік жаққа үлкейт');
      expect(fixHeard('5 на 5 банна қос'), '5×5 ванна қос');
      expect(fixHeard('баннаны столовая қыл'), 'ваннаны столовая қыл');
      expect(fixHeard('банан қос'), 'ванна қос');
      expect(fixHeard('үйі бананының'), 'үйі ваннаның');
      expect(fixHeard('паннаның есігі'), 'ваннаның есігі');
      expect(fixHeard('вананы'), 'ваннаны');
      expect(fixHeard('Ең кіші банаға котел'), 'Ең кіші ваннаға котел');
      expect(fixHeard('Аннаны үлкейт'), 'Ваннаны үлкейт');
      expect(fixHeard('ваннаны'), 'ваннаны');
    });

    test('a living room said with add is not a state farm', () {
      expect(fixHeard('төртке 4 совхоз ваннаны'), '4×4 зал қос ваннаны');
    });

    test('a size said as one number to another is N×M', () {
      expect(fixHeard('Маған тоғызға 11, 2 қабатты үй'),
          'Маған 9×11, 2 қабатты үй');
      expect(fixHeard('ортасына төртке 6 ванна'), 'ортасына 4×6 ванна');
      expect(fixHeard('5 на 5 ванна'), '5×5 ванна');
      expect(fixHeard('10-ға 12 үй'), '10×12 үй');
      expect(fixHeard('4 те 6 ванна'), '4×6 ванна');
      expect(fixHeard('Онына 8, 2 этаж'), '10×8, 2 этаж');
      expect(fixHeard('5 мына 6 ванна'), '5×6 ванна');
    });

    test('words that only look close stay', () {
      for (final s in [
        'спальня мен ванна',
        'бірге 2 терезе',
        'солтүстікке 30 сантиметр жылжыт',
        '6 метрге дейін үлкейт',
        'ғана',
        'компания',
        'ванна',
        'Анна',
      ]) {
        expect(fixHeard(s), s, reason: s);
      }
    });
  });

  group('splitNumberRuns', () {
    test('two numbers said one after another stay two numbers', () {
      expect(splitNumberRuns('тоғызға он бір екі қабатты төрт спальнясы'),
          'тоғызға он бір, екі қабатты төрт спальнясы');
      expect(splitNumberRuns('бес жиырма'), 'бес, жиырма');
      expect(splitNumberRuns('жиырма отыз'), 'жиырма, отыз');
    });

    test('one number said in words stays one', () {
      for (final s in [
        'жиырма бес',
        'екі жүз отыз бір',
        'мың тоғыз жүз қырық',
        'он бір, екі',
        'бір адам',
      ]) {
        expect(splitNumberRuns(s), s);
      }
    });
  });
}
