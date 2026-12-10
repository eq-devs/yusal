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

const chapterCount = 7;

IntroCopy introCopy(int i) => switch (i) {
      0 => (
          eyebrow: tr3('之前', 'БҰРЫН', 'ДО', 'BEFORE', ky: 'МУРУН', uz: 'AVVAL'),
          before: tr3('盖房子总是', 'Үй салғанда бәрі ', 'Стройка — это ',
              'Building a house gets ',
              ky: 'Үй куруу — бул ', uz: 'Uy qurish — bu '),
          word: tr3('一团乱', 'шатасады', 'хаос', 'messy',
              ky: 'баш аламан', uz: 'tartibsizlik'),
          after: tr3('。', '.', '.', '.', ky: '.', uz: '.'),
          support: tr3(
              '聊天、报价、图纸和价格，散落在不同地方。',
              'Чаттар, сметалар, сызбалар мен бағалар әр жерде шашылып жатыр.',
              'Чаты, сметы, чертежи и цены — всё в разных местах.',
              'Chats, quotes, drawings and prices, all in different places.',
              ky: 'Чаттар, сметалар, чиймелер жана баалар ар кайсы жерде.',
              uz: 'Chatlar, smetalar, chizmalar va narxlar turli joylarda.'),
          hint: tr3('点一下，更乱', 'Тағы басыңыз', 'Нажмите ещё', 'Tap for more',
              ky: 'Дагы басыңыз', uz: 'Yana bosing'),
          action: tr3(
              '添加一条消息', 'Хабар қосу', 'Добавить сообщение', 'Add a message',
              ky: 'Билдирүү кошуу', uz: 'Xabar qoʻshish'),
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
          eyebrow:
              tr3('造价', 'СМЕТА', 'СМЕТА', 'COST', ky: 'СМЕТА', uz: 'SMETA'),
          before: tr3('开工前，先知道', '', 'Узнайте ', 'Know the ', ky: '', uz: ''),
          word: tr3('花多少', 'Бағасын', 'цену', 'cost',
              ky: 'Баасын', uz: 'Narxini'),
          after: tr3('。', ' құрылысқа дейін біліңіз.', ' до начала стройки.',
              ' before you build.',
              ky: ' курулушка чейин билиңиз.',
              uz: ' qurilishdan oldin biling.'),
          support: tr3(
              '每个构件都有价格。倾斜手机逐个查看；换一种材料，总价马上跟着变。',
              'Әр бөліктің өз бағасы бар. Телефонды еңкейтіп қараңыз; материалды ауыстырсаңыз, жиынтық өзгереді.',
              'У каждой части своя цена. Наклоните телефон, чтобы рассмотреть; смените материал — итог пересчитается.',
              'Every part has its price. Tilt to look around; change a material and the total follows.',
              ky: 'Ар бир бөлүктүн өз баасы бар. Телефонду ийип караңыз; материалды алмаштырсаңыз, жыйынтык өзгөрөт.',
              uz: 'Har bir qismning oʻz narxi bor. Telefonni egib koʻring; materialni almashtirsangiz, jami oʻzgaradi.'),
          hint: tr3('点一下换材料', 'Материалды ауыстыру үшін басыңыз',
              'Нажмите, чтобы сменить материал', 'Tap to change the material',
              ky: 'Материалды алмаштыруу үчүн басыңыз',
              uz: 'Materialni almashtirish uchun bosing'),
          action: tr3('更换墙体材料', 'Қабырға материалын ауыстыру',
              'Сменить материал стен', 'Change the wall material',
              ky: 'Дубал материалын алмаштыруу',
              uz: 'Devor materialini almashtirish'),
        ),
      5 => (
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
              '靠谱的师傅、清楚的合同，还有盖过房的邻居。',
              'Тәжірибелі шеберлер, түсінікті келісімшарттар және үй салған көршілер.',
              'Опытные строители, понятные договоры и соседи, которые уже строили.',
              'Experienced builders, clear contracts, and neighbours who have done it.',
              ky: 'Тажрыйбалуу усталар, түшүнүктүү келишимдер жана үй салган коңшулар.',
              uz: 'Tajribali ustalar, aniq shartnomalar va uy qurgan qoʻshnilar.'),
          hint: tr3('点一下翻看', 'Парақтау үшін басыңыз', 'Нажмите, чтобы листать',
              'Tap to flip through',
              ky: 'Барактоо үчүн басыңыз', uz: 'Varaqlash uchun bosing'),
          action: tr3('下一张', 'Келесі карта', 'Следующая карточка', 'Next card',
              ky: 'Кийинки карта', uz: 'Keyingi karta'),
        ),
      _ => (
          eyebrow: 'ÜISAL',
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

/// The messages of chapter 1, then the pool a tap adds from.
List<String> chapterOneChips() => [
      tr3('你好，屋顶多少钱？', 'Сәлем, шатыр қанша тұрады?',
          'Привет, сколько стоит крыша?', 'Hi, how much for the roof?',
          ky: 'Салам, чатыр канча турат?', uz: 'Salom, tom qancha turadi?'),
      tr3('图纸晚点发！', 'Сызбаны кейін жіберем!', 'Чертёж пришлю позже!',
          'send the plan later!',
          ky: 'Чиймени кийин жиберем!', uz: 'Chizmani keyin yuboraman!'),
      tr3('砖每平米价格', 'Кірпіш бағасы м²', 'цена кирпича за м²',
          'brick price per m²',
          ky: 'Кирпич баасы м²', uz: 'gʻisht narxi m²'),
      '•  •  •',
      tr3('给电工打电话', 'Электрикке қоңырау шалу', 'Позвонить электрику',
          'Call the electrician',
          ky: 'Электрикке чалуу', uz: 'Elektrikka qoʻngʻiroq qilish'),
      'plans/house-v3.pdf',
      tr3(
          '看房能改到周六吗？',
          'Нысанды сенбіге ауыстырсақ бола ма?',
          'Перенесём осмотр на субботу?',
          'Can we push the site visit to Saturday?',
          ky: 'Объектини ишембиге жылдырсак болобу?',
          uz: 'Obyektni shanbaga koʻchirsak boʻladimi?'),
    ];

List<String> chapterOnePool() => [
      tr3('图纸在哪？', 'Сызбалар қайда?', 'Где чертежи?', 'Where are the drawings?',
          ky: 'Чиймелер кайда?', uz: 'Chizmalar qayerda?'),
      tr3('水泥又涨价了', 'Цемент тағы қымбаттады', 'Цемент опять подорожал',
          'Cement went up again',
          ky: 'Цемент дагы кымбаттады', uz: 'Sement yana qimmatladi'),
      tr3('钥匙在谁那？', 'Кілт кімде?', 'У кого ключ?', 'Who has the key?',
          ky: 'Ачкыч кимде?', uz: 'Kalit kimda?'),
      tr3('晚到 20 分钟', '20 минут кешігем', 'Опоздаю на 20 минут',
          'Running 20 min late',
          ky: '20 мүнөт кечигем', uz: '20 daqiqa kechikaman'),
      'budget_final_v2.xlsx',
      tr3('银行打电话了吗？', 'Банкке хабарластың ба?', 'Ты звонил в банк?',
          'Did you call the bank?',
          ky: 'Банкка чалдыңбы?', uz: 'Bankka qoʻngʻiroq qildingmi?'),
    ];

String get introSkip =>
    tr3('跳过', 'Өткізу', 'Пропустить', 'Skip', ky: 'Өткөрүү', uz: 'Oʻtkazish');
String get introNext =>
    tr3('下一步', 'Келесі', 'Далее', 'Next', ky: 'Кийинки', uz: 'Keyingi');
String get introStart =>
    tr3('开始设计', 'Жобалауды бастау', 'Начать проект', 'Start designing',
        ky: 'Долбоорду баштоо', uz: 'Loyihalashni boshlash');
String introPageOf(int n) => tr3(
    '第 $n 页，共 $chapterCount 页',
    '$chapterCount беттің $n-беті',
    'Страница $n из $chapterCount',
    'Page $n of $chapterCount',
    ky: '$chapterCount барактын $n-барагы',
    uz: '$chapterCount sahifadan $n-sahifa');
String get introFloors =>
    tr3('地面', 'Едендер', 'Полы', 'Floors', ky: 'Полдор', uz: 'Pollar');
String get introOpenings =>
    tr3('门窗', 'Есік-терезе', 'Окна и дверь', 'Windows, door',
        ky: 'Эшик-терезе', uz: 'Eshik-deraza');
String get introBrick =>
    tr3('砖', 'кірпіш', 'кирпич', 'brick', ky: 'кирпич', uz: 'gʻisht');
String get introBlock => tr3('加气块', 'газоблок', 'газоблок', 'gas block',
    ky: 'газоблок', uz: 'gazoblok');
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
