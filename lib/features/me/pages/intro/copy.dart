import 'package:yusal/service/settings/settings.dart';

/// One chapter's words. The headline is `before`, `word`, `after`; the
/// key word is the one that moves.
typedef IntroCopy = ({
  String eyebrow,
  String before,
  String word,
  String after,
  String support,
  String hint,
  String action,
});

const chapterCount = 6;

IntroCopy introCopy(int i) => switch (i) {
      0 => (
          eyebrow: tr3('之前', 'БҰРЫН', 'ДО', 'BEFORE', ky: 'МУРУН', uz: 'AVVAL'),
          before: tr3(
              '盖房子，', 'Үй салу — ', 'Стройка — это ', 'Building a house is ',
              ky: 'Үй куруу — бул ', uz: 'Uy qurish — bu '),
          word: tr3('一团乱', 'әуре', 'хаос', 'messy',
              ky: 'баш аламан', uz: 'tartibsizlik'),
          after: tr3('。', '.', '.', '.', ky: '.', uz: '.'),
          support: tr3(
              '聊天、报价、图纸和价格，散落在八个应用里。',
              'Чаттар, сметалар, сызбалар мен бағалар сегіз қолданбада шашылып жатыр.',
              'Чаты, сметы, чертежи и цены разбросаны по восьми приложениям.',
              'Chats, quotes, drawings and prices, scattered over eight apps.',
              ky: 'Чаттар, сметалар, чиймелер жана баалар сегиз колдонмодо чачылып жатат.',
              uz: 'Chatlar, smetalar, chizmalar va narxlar sakkiz ilovaga sochilgan.'),
          hint: tr3('点一下整理', 'Ретке келтіру үшін басыңыз',
              'Нажмите, чтобы навести порядок', 'Tap to tidy up',
              ky: 'Иретке келтирүү үчүн басыңыз',
              uz: 'Tartibga keltirish uchun bosing'),
          action: tr3('整理一下', 'Ретке келтіру', 'Навести порядок', 'Tidy it up',
              ky: 'Иретке келтирүү', uz: 'Tartibga keltirish'),
        ),
      1 => (
          eyebrow: tr3('设计', 'ЖОБАЛАУ', 'ПРОЕКТ', 'DESIGN',
              ky: 'ДОЛБООР', uz: 'LOYIHA'),
          before: tr3('用手指画出', '', 'Рисуйте ', 'Draw the ', ky: '', uz: ''),
          word: tr3('墙体', 'Қабырғаларды', 'стены', 'walls',
              ky: 'Дубалдарды', uz: 'Devorlarni'),
          after: tr3('。', ' саусақпен сызыңыз.', ' пальцем.', ' with a finger.',
              ky: ' манжа менен чийиңиз.', uz: ' barmoq bilan chizing.'),
          support: tr3(
              '房间自动成形，面积自动算好。',
              'Бөлмелер өзі толып, өзі өлшенеді.',
              'Комнаты заполняются и измеряются сами.',
              'Rooms fill in and measure themselves.',
              ky: 'Бөлмөлөр өзү толуп, өзү өлчөнөт.',
              uz: 'Xonalar oʻzi toʻladi va oʻzi oʻlchanadi.'),
          hint: tr3('点一下画墙', 'Сызу үшін басыңыз', 'Нажмите, чтобы рисовать',
              'Tap to draw',
              ky: 'Чийүү үчүн басыңыз', uz: 'Chizish uchun bosing'),
          action: tr3('画下一面墙', 'Келесі қабырғаны сызу',
              'Нарисовать следующую стену', 'Draw the next wall',
              ky: 'Кийинки дубалды чийүү', uz: 'Keyingi devorni chizish'),
        ),
      2 => (
          eyebrow: '3D',
          before: tr3('然后看它', 'Сосын оның ', 'А потом смотрите, как он ',
              'Then watch it ',
              ky: 'Анан анын ', uz: 'Keyin uning '),
          word: tr3('立起来', 'тұрғанын', 'встаёт', 'stand up',
              ky: 'турганын', uz: 'tiklanishini'),
          after:
              tr3('。', ' көріңіз.', '.', '.', ky: ' көрүңүз.', uz: ' koʻring.'),
          support: tr3(
              '一块砖还没砌，就能走遍每个房间。',
              'Бір кірпіш қаламай тұрып, әр бөлмені аралаңыз.',
              'Пройдите по каждой комнате до первого кирпича.',
              'Walk through every room before a single brick is laid.',
              ky: 'Бир кирпич коюлганга чейин ар бир бөлмөнү кыдырыңыз.',
              uz: 'Bitta gʻisht qoʻyilmasdan har bir xonani aylanib chiqing.'),
          hint: tr3('点一下看里面', 'Ішіне қарау үшін басыңыз',
              'Нажмите, чтобы заглянуть внутрь', 'Tap to look inside',
              ky: 'Ичине кароо үчүн басыңыз',
              uz: 'Ichini koʻrish uchun bosing'),
          action: tr3('看里面', 'Ішіне қарау', 'Заглянуть внутрь', 'Look inside',
              ky: 'Ичине кароо', uz: 'Ichini koʻrish'),
        ),
      3 => (
          eyebrow: tr3('语音', 'ДАУЫС', 'ГОЛОС', 'VOICE', ky: 'ҮН', uz: 'OVOZ'),
          before: tr3('或者，直接', 'Немесе жай ғана ', 'Или просто ', 'Or just ',
              ky: 'Же жөн гана ', uz: 'Yoki shunchaki '),
          word: tr3('说出来', 'айтыңыз', 'скажите', 'say it',
              ky: 'айтыңыз', uz: 'ayting'),
          after: tr3('。', '.', '.', '.', ky: '.', uz: '.'),
          support: tr3('加一间卧室，四乘三。', 'Жатын бөлме қос, төртке үш.',
              'Добавь спальню, четыре на три.', 'Add a bedroom, four by three.',
              ky: 'Уктоочу бөлмө кош, төрткө үч.',
              uz: 'Yotoqxona qoʻsh, toʻrtga uch.'),
          hint: tr3('点一下麦克风', 'Микрофонды басыңыз', 'Нажмите на микрофон',
              'Tap the mic',
              ky: 'Микрофонду басыңыз', uz: 'Mikrofonni bosing'),
          action: tr3('播放语音示例', 'Дауыс мысалын ойнату',
              'Показать пример голоса', 'Play voice example',
              ky: 'Үн мисалын ойнотуу', uz: 'Ovoz misolini koʻrsatish'),
        ),
      4 => (
          eyebrow: tr3('师傅与社区', 'ШЕБЕРЛЕР МЕН ҚАУЫМ', 'СТРОИТЕЛИ И СООБЩЕСТВО',
              'BUILDERS AND COMMUNITY',
              ky: 'УСТАЛАР ЖАНА КООМ', uz: 'USTALAR VA HAMJAMIYAT'),
          before: tr3(
              '和你', '', 'Стройте с теми, кому ', 'Build it with people you ',
              ky: '', uz: ''),
          word: tr3('信得过', 'Сенімді', 'доверяете', 'trust',
              ky: 'Ишенимдүү', uz: 'Ishonchli'),
          after: tr3('的人一起建。', ' адамдармен бірге салыңыз.', '.', '.',
              ky: ' адамдар менен куруңуз.', uz: ' odamlar bilan quring.'),
          support: tr3(
              '认证师傅、清楚的合同，还有盖过房的邻居。',
              'Тексерілген шеберлер, түсінікті келісімшарттар және үй салған көршілер.',
              'Проверенные строители, понятные договоры и соседи, которые уже строили.',
              'Verified builders, clear contracts, and neighbours who have done it.',
              ky: 'Текшерилген усталар, түшүнүктүү келишимдер жана үй салган коңшулар.',
              uz: 'Tekshirilgan ustalar, aniq shartnomalar va uy qurgan qoʻshnilar.'),
          hint: tr3('点一下翻看', 'Парақтау үшін басыңыз', 'Нажмите, чтобы листать',
              'Tap to flip through',
              ky: 'Барактоо үчүн басыңыз', uz: 'Varaqlash uchun bosing'),
          action: tr3('下一张', 'Келесі карта', 'Следующая карточка', 'Next card',
              ky: 'Кийинки карта', uz: 'Keyingi karta'),
        ),
      _ => (
          eyebrow: 'YUSAL',
          before: tr3('一切，', 'Барлығы ', 'Всё ', 'Everything, ',
              ky: 'Баары ', uz: 'Hammasi '),
          word: tr3('在一起', 'бір жерде', 'вместе', 'together',
              ky: 'бир жерде', uz: 'birgalikda'),
          after: tr3('。', '.', '.', '.', ky: '.', uz: '.'),
          support: tr3(
              '设计、社区和师傅，都在一个应用里。',
              'Жобалау, қауымдастық және шеберлер бір қолданбада.',
              'Проект, сообщество и строители в одном приложении.',
              'Design, community and builders, in one app.',
              ky: 'Долбоор, коомчулук жана усталар бир колдонмодо.',
              uz: 'Loyiha, hamjamiyat va ustalar bitta ilovada.'),
          hint: '',
          action: tr3('再来一次', 'Қайталау', 'Повторить', 'Replay',
              ky: 'Кайталоо', uz: 'Qayta'),
        ),
    };

/// Chapter 1 once Yusal has tidied it: the key word that replaces the
/// mess, and the words around it.
({
  String eyebrow,
  String word,
  String support,
  String hint,
  String action
}) introTidy() => (
      eyebrow: tr3('有了 YUSAL', 'YUSAL-МЕН', 'С YUSAL', 'WITH YUSAL',
          ky: 'YUSAL МЕНЕН', uz: 'YUSAL BILAN'),
      word: tr3('很简单', 'оңай', 'просто', 'simple', ky: 'жеңил', uz: 'oson'),
      support: tr3(
          '图纸、估价、师傅和聊天放在一处，随时同步。',
          'Жоспар, смета, шеберлер мен чаттар бір жерде, әрдайым үйлесімді.',
          'План, смета, строители и чаты в одном месте и всегда в синхроне.',
          'Plan, estimate, builders and chats in one place, always in sync.',
          ky: 'План, смета, усталар жана чаттар бир жерде, дайыма шайкеш.',
          uz: 'Reja, smeta, ustalar va chatlar bir joyda, doim sinxron.'),
      hint: tr3('点一下回到混乱', 'Шатасуды қайта көру үшін басыңыз',
          'Нажмите, чтобы вернуть хаос', 'Tap to see the mess again',
          ky: 'Баш аламанды кайра көрүү үчүн басыңыз',
          uz: 'Tartibsizlikni qayta koʻrish uchun bosing'),
      action: tr3('回到混乱', 'Шатасуды көрсету', 'Вернуть хаос', 'Show the mess',
          ky: 'Баш аламанды көрсөтүү', uz: 'Tartibsizlikni koʻrsatish'),
    );

/// The eight apps a build is spread over, in chapter 1's grid order.
List<String> introApps() => [
      tr3('聊天', 'Чаттар', 'Чаты', 'Chats', ky: 'Чаттар', uz: 'Chatlar'),
      tr3('电话', 'Қоңыраулар', 'Звонки', 'Calls',
          ky: 'Чалуулар', uz: 'Qoʻngʻiroqlar'),
      tr3('照片', 'Фото', 'Фото', 'Photos', ky: 'Сүрөттөр', uz: 'Rasmlar'),
      tr3('备忘录', 'Жазбалар', 'Заметки', 'Notes',
          ky: 'Эскертмелер', uz: 'Qaydlar'),
      tr3('计算器', 'Калькулятор', 'Калькулятор', 'Calculator',
          ky: 'Калькулятор', uz: 'Kalkulyator'),
      tr3('文件', 'Файлдар', 'Файлы', 'Files', ky: 'Файлдар', uz: 'Fayllar'),
      tr3('日历', 'Күнтізбе', 'Календарь', 'Calendar',
          ky: 'Календарь', uz: 'Taqvim'),
      tr3('地图', 'Карталар', 'Карты', 'Maps', ky: 'Карталар', uz: 'Xaritalar'),
    ];

/// The notifications that pile up in chapter 1, oldest first: the app
/// each comes from (an index into [introApps]) and what it says.
List<(int, String)> introBanners() => [
      (
        0,
        tr3('你好，屋顶多少钱？', 'Сәлем, шатыр қанша тұрады?',
            'Привет, сколько стоит крыша?', 'Hi, how much for the roof?',
            ky: 'Салам, чатыр канча турат?', uz: 'Salom, tom qancha turadi?')
      ),
      (
        1,
        tr3('未接来电：电工', 'Өткізілген қоңырау: электрик',
            'Пропущенный звонок: электрик', 'Missed call: electrician',
            ky: 'Кабыл алынбаган чалуу: электрик',
            uz: 'Javobsiz qoʻngʻiroq: elektrik')
      ),
      (5, 'plans/house-v3-final-2.pdf'),
      (
        3,
        tr3('砖每平米价格？', 'Кірпіш бағасы м²?', 'Цена кирпича за м²?',
            'Brick price per m²?',
            ky: 'Кирпич баасы м²?', uz: 'Gʻisht narxi m²?')
      ),
      (
        6,
        tr3(
            '看房能改到周六吗？',
            'Нысанды сенбіге ауыстырсақ бола ма?',
            'Перенесём осмотр на субботу?',
            'Can we push the site visit to Saturday?',
            ky: 'Объектини ишембиге жылдырсак болобу?',
            uz: 'Obyektni shanbaga koʻchirsak boʻladimi?')
      ),
    ];

String get introNow =>
    tr3('现在', 'қазір', 'сейчас', 'now', ky: 'азыр', uz: 'hozir');

/// The tally under the eight apps.
String introTally(int apps, int alerts) => tr3(
    '$apps 个应用 · $alerts 条提醒',
    'Қолданба: $apps · Хабарлама: $alerts',
    'Приложений: $apps · Уведомлений: $alerts',
    '$apps apps · $alerts alerts',
    ky: 'Колдонмо: $apps · Билдирүү: $alerts',
    uz: 'Ilova: $apps · Bildirishnoma: $alerts');

/// The rows of the tidy card: the plan, the estimate, the builder and
/// the chats, each with its value.
List<(String, String)> introTidyRows() => [
      (
        tr3('图纸', 'Жоспар', 'План', 'Plan', ky: 'План', uz: 'Reja'),
        tr3('2 个房间 · 48 m²', '2 бөлме · 48 m²', '2 комнаты · 48 m²',
            '2 rooms · 48 m²',
            ky: '2 бөлмө · 48 m²', uz: '2 xona · 48 m²')
      ),
      (tr3('估价', 'Смета', 'Смета', 'Estimate', ky: 'Смета', uz: 'Smeta'), ''),
      (introBricklayer, introVerified),
      (
        tr3('聊天', 'Чаттар', 'Чаты', 'Chats', ky: 'Чаттар', uz: 'Chatlar'),
        tr3('3 条需要你', '3 жауап күтеді', '3 ждут ответа', '3 need you',
            ky: '3 жооп күтөт', uz: '3 tasi sizni kutmoqda')
      ),
    ];

String get introSkip =>
    tr3('跳过', 'Өткізу', 'Пропустить', 'Skip', ky: 'Өткөрүү', uz: 'Oʻtkazish');
String get introNext =>
    tr3('下一步', 'Келесі', 'Далее', 'Next', ky: 'Кийинки', uz: 'Keyingi');
String get introStart =>
    tr3('开始设计', 'Жобалауды бастау', 'Начать проект', 'Start designing',
        ky: 'Долбоорду баштоо', uz: 'Loyihalashni boshlash');
String introPageOf(int n) =>
    tr3('第 $n 页，共 6 页', '6 беттің $n-беті', 'Страница $n из 6', 'Page $n of 6',
        ky: '6 барактын $n-барагы', uz: '6 sahifadan $n-sahifa');
String get introTilt => tr3(
    '倾斜手机看看', 'Телефонды еңкейтіңіз', 'Наклоните телефон', 'Tilt your phone',
    ky: 'Телефонду ийиңиз', uz: 'Telefonni egib koʻring');
String get introEstimate =>
    tr3('示例估价', 'Үлгі смета', 'Пример сметы', 'Example estimate',
        ky: 'Үлгү смета', uz: 'Namuna smeta');
String get introExample =>
    tr3('示例', 'Мысал', 'Пример', 'Example', ky: 'Мисал', uz: 'Misol');
String get introMove => tr3('门挪一下，更亮', 'Есікті жылжыт: жарығырақ',
    'Сдвинь дверь: будет светлее', 'Move the door: more light',
    ky: 'Эшикти жылдыр: жарыгыраак', uz: 'Eshikni suring: yorugʻroq');
String get introBricklayer =>
    tr3('砌砖师傅', 'Кірпіш қалаушы', 'Каменщик', 'Bricklayer',
        ky: 'Кирпич салуучу', uz: 'Gʻishtchi');
String get introYears =>
    tr3('12 年', '12 жыл', '12 лет', '12 years', ky: '12 жыл', uz: '12 yil');
List<String> introStages() => [
      tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
          ky: 'Пайдубал', uz: 'Poydevor'),
      tr3('墙体', 'Қабырғалар', 'Стены', 'Walls', ky: 'Дубалдар', uz: 'Devorlar'),
      tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'),
    ];
List<String> introPieces() => [
      tr3('设计', 'Жобалау', 'Проект', 'Design', ky: 'Долбоор', uz: 'Loyiha'),
      tr3('社区', 'Қауым', 'Сообщество', 'Community',
          ky: 'Коомчулук', uz: 'Hamjamiyat'),
      tr3('师傅', 'Шеберлер', 'Строители', 'Builders',
          ky: 'Усталар', uz: 'Ustalar'),
    ];
String get introVerified => tr3('已认证', 'Тексерілген', 'Проверен', 'Verified',
    ky: 'Текшерилген', uz: 'Tasdiqlangan');
