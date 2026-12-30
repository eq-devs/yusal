import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// One feature Üisal plans to add, shown under 我的 → 愿景 as a concept.
/// Nothing here works yet: people can only say they want it.
class VisionItem {
  const VisionItem(this.id, this.icon, this.title, this.line, this.mock);

  /// Stable id, also the vote's key on the server.
  final String id;
  final YIcon icon;
  final String Function() title;
  final String Function() line;

  /// The rows of the concept picture: (icon, a short label) each.
  final List<(YIcon, String Function())> mock;
}

/// The features still to come, in the order a house is built: finding
/// people, planning, building, and the builders' own side.
final visionItems = <VisionItem>[
  VisionItem(
      'hire',
      YIcon.hire,
      () => tr3('找工人、施工队', 'Шебер мен бригада табу', 'Найти мастеров и бригады',
          'Find builders and crews',
          ky: 'Адистерди жана бригадаларды табуу',
          uz: 'Usta va brigadalarni topish'),
      () => tr3(
          '把设计发成需求，附近的工人和施工队来报名。',
          'Жобаны тапсырыс етіп жариялаңыз, жақын шеберлер өтінім береді.',
          'Опубликуйте проект как заявку, и мастера рядом откликнутся.',
          'Post your design as a request and nearby builders respond.',
          ky: 'Долбооруңузду суроо-талап катары жарыялаңыз, жакын адистер жооп берет.',
          uz: 'Loyihangizni soʻrov sifatida eʼlon qiling, yaqin ustalar javob beradi.'),
      [
        (
          YIcon.plan,
          () => tr3('我的设计 · 120 m²', 'Жобам · 120 m²', 'Мой проект · 120 m²',
              'My design · 120 m²',
              ky: 'Долбоорум · 120 m²', uz: 'Loyiham · 120 m²')
        ),
        (
          YIcon.people,
          () => tr3('3 个施工队报名', '3 бригада өтінім берді',
              'Откликнулись 3 бригады', '3 crews responded',
              ky: '3 бригада жооп берди', uz: '3 brigada javob berdi')
        ),
      ]),
  VisionItem(
      'pros',
      YIcon.verified,
      () => tr3('工人名片和认证', 'Шебер профилі мен растау',
          'Профили мастеров и проверка', 'Pro profiles and verification',
          ky: 'Адистин профили жана текшерүү', uz: 'Usta profili va tekshiruv'),
      () => tr3(
          '工人和施工队的名片，附带做过的房子和核验过的身份。',
          'Шеберлердің жасаған үйлері мен расталған профилі.',
          'Профили мастеров с их домами и проверенной личностью.',
          'Profiles of builders with the houses they built and a checked identity.',
          ky: 'Адистердин курган үйлөрү жана текшерилген профили.',
          uz: 'Ustalarning qurgan uylari va tekshirilgan profili.'),
      [
        (
          YIcon.profile,
          () => tr3('瓦工 · 8 年', 'Қалаушы · 8 жыл', 'Каменщик · 8 лет',
              'Mason · 8 years',
              ky: 'Дубалчы · 8 жыл', uz: 'Gʻishtchi · 8 yil')
        ),
        (
          YIcon.verified,
          () => tr3('已核验', 'Расталған', 'Проверен', 'Verified',
              ky: 'Текшерилген', uz: 'Tekshirilgan')
        ),
      ]),
  VisionItem(
      'quotes',
      YIcon.budget,
      () => tr3('比较报价', 'Бағаларды салыстыру', 'Сравнить предложения',
          'Compare quotes',
          ky: 'Сунуштарды салыштыруу', uz: 'Takliflarni solishtirish'),
      () => tr3(
          '几份报价按同一份工程量排在一起，一眼看出差别。',
          'Ұсыныстар бір көлем бойынша қатар тұрады.',
          'Предложения на одни и те же объёмы рядом, разница видна сразу.',
          'Quotes for the same quantities side by side, so the difference is clear.',
          ky: 'Бир эле көлөмдөргө сунуштар катар турат, айырмасы дароо көрүнөт.',
          uz: 'Bir xil hajmlar uchun takliflar yonma-yon, farqi darhol koʻrinadi.'),
      [
        (
          YIcon.contract,
          () => tr3('报价 A', 'Ұсыныс A', 'Предложение A', 'Quote A',
              ky: 'Сунуш A', uz: 'Taklif A')
        ),
        (
          YIcon.contract,
          () => tr3('报价 B', 'Ұсыныс B', 'Предложение B', 'Quote B',
              ky: 'Сунуш B', uz: 'Taklif B')
        ),
      ]),
  VisionItem(
      'chat',
      YIcon.chat,
      () => tr3('私信', 'Жеке хабарлар', 'Личные сообщения', 'Messages',
          ky: 'Жеке билдирүүлөр', uz: 'Shaxsiy xabarlar'),
      () => tr3(
          '和设计者、工人直接聊，设计和报价都能发在对话里。',
          'Автор мен шеберлерге тікелей жазыңыз.',
          'Пишите авторам и мастерам напрямую, с проектами и предложениями.',
          'Talk with designers and builders directly, with designs and quotes in the chat.',
          ky: 'Авторлор жана адистер менен түз сүйлөшүңүз.',
          uz: 'Mualliflar va ustalar bilan bevosita yozishing.'),
      [
        (
          YIcon.profile,
          () => tr3(
              '你好，这套房子能建吗？',
              'Сәлем, бұл үйді салуға бола ма?',
              'Здравствуйте, этот дом можно построить?',
              'Hi, can this house be built?',
              ky: 'Салам, бул үйдү курса болобу?',
              uz: 'Salom, bu uyni qursa boʻladimi?')
        ),
        (
          YIcon.hire,
          () => tr3(
              '可以，下周看现场。',
              'Иә, келесі аптада көреміз.',
              'Да, посмотрим участок на неделе.',
              'Yes, we can see the site next week.',
              ky: 'Ооба, кийинки жумада көрөбүз.',
              uz: 'Ha, keyingi hafta joyni koʻramiz.')
        ),
      ]),
  VisionItem(
      'schedule',
      YIcon.calendar,
      () => tr3(
          '施工日程表', 'Құрылыс кестесі', 'График стройки', 'Building schedule',
          ky: 'Курулуш графиги', uz: 'Qurilish jadvali'),
      () => tr3(
          '地基、墙体、屋顶各在哪几周，谁哪天到场，材料哪天要到，一张表看清。',
          'Іргетас, қабырға, шатыр қай аптада, кім қай күні келеді, материал қашан керек: бәрі бір кестеде.',
          'Фундамент, стены, крыша по неделям: кто когда приходит и к какому дню нужны материалы, всё в одном графике.',
          'Foundation, walls and roof week by week: who comes when and which day the materials must arrive, on one chart.',
          ky: 'Пайдубал, дубал, чатыр жумалар боюнча: ким качан келет, материал качан керек, баары бир графикте.',
          uz: 'Poydevor, devor, tom haftalar boʻyicha: kim qachon keladi, material qachon kerak, hammasi bitta jadvalda.'),
      [
        (
          YIcon.foundation,
          () => tr3('地基 · 第 1–3 周', 'Іргетас · 1–3 апта',
              'Фундамент · недели 1–3', 'Foundation · weeks 1–3',
              ky: 'Пайдубал · 1–3-жума', uz: 'Poydevor · 1–3-hafta')
        ),
        (
          YIcon.wall,
          () => tr3('墙体 · 第 4–8 周', 'Қабырға · 4–8 апта', 'Стены · недели 4–8',
              'Walls · weeks 4–8',
              ky: 'Дубалдар · 4–8-жума', uz: 'Devorlar · 4–8-hafta')
        ),
      ]),
  VisionItem(
      'plan',
      YIcon.list,
      () => tr3(
          '从设计到入住的全计划',
          'Жобадан қоныстануға дейінгі толық жоспар',
          'Полный план: от проекта до переезда',
          'The whole plan, from design to moving in',
          ky: 'Долбоордон көчүп кирүүгө чейинки толук план',
          uz: 'Loyihadan koʻchib kirishgacha toʻliq reja'),
      () => tr3(
          '设计、预算、招人、备料、施工、验收排成一条线：下一步做什么、花了多少，随时知道。',
          'Жоба, бюджет, шебер, материал, құрылыс, қабылдау бір жолда: келесі қадам мен жұмсалған ақша әрдайым көз алдыңызда.',
          'Проект, бюджет, мастера, материалы, стройка и приёмка в одной линии: всегда видно, что дальше и сколько потрачено.',
          'Design, budget, hiring, materials, building and checks in one line: you always know the next step and what has been spent.',
          ky: 'Долбоор, бюджет, усталар, материал, курулуш жана кабыл алуу бир сапта: кийинки кадам менен чыгым дайыма көрүнөт.',
          uz: 'Loyiha, byudjet, ustalar, material, qurilish va qabul bitta chiziqda: keyingi qadam va sarflangan pul doim koʻrinadi.'),
      [
        (
          YIcon.calendarCheck,
          () => tr3('已完成 3 / 8 步', '8 қадамның 3-і бітті',
              'Сделано 3 из 8 шагов', '3 of 8 steps done',
              ky: '8 кадамдын 3ү бүттү', uz: '8 qadamdan 3 tasi bajarildi')
        ),
        (
          YIcon.budget,
          () => tr3('下一步：签约', 'Келесі қадам: келісім', 'Дальше: договор',
              'Next: the agreement',
              ky: 'Кийинки кадам: келишим', uz: 'Keyingi qadam: kelishuv')
        ),
      ]),
  VisionItem(
      'site',
      YIcon.progress,
      () => tr3('施工进度和验收', 'Құрылыс барысы мен қабылдау',
          'Ход стройки и приёмка', 'Building progress and checks',
          ky: 'Куруунун жүрүшү жана кабыл алуу',
          uz: 'Qurilish jarayoni va qabul'),
      () => tr3(
          '地基、墙体、屋顶一步步记录，每一步验收后再往下走。',
          'Іргетас, қабырға, шатыр кезең-кезеңімен тексеріледі.',
          'Фундамент, стены, крыша: каждый этап принимается по очереди.',
          'Foundation, walls, roof: each stage checked before the next.',
          ky: 'Пайдубал, дубалдар, чатыр: ар бир этап кезеги менен кабыл алынат.',
          uz: 'Poydevor, devorlar, tom: har bir bosqich navbat bilan qabul qilinadi.'),
      [
        (
          YIcon.foundation,
          () => tr3('地基 · 已验收', 'Іргетас · қабылданды', 'Фундамент · принят',
              'Foundation · checked',
              ky: 'Пайдубал · кабыл алынды', uz: 'Poydevor · qabul qilindi')
        ),
        (
          YIcon.wall,
          () => tr3('墙体 · 进行中', 'Қабырға · жүріп жатыр', 'Стены · в работе',
              'Walls · in progress',
              ky: 'Дубалдар · жүрүп жатат', uz: 'Devorlar · jarayonda')
        ),
      ]),
  VisionItem(
      'jobs',
      YIcon.tools,
      () => tr3('找活干', 'Жұмыс табу', 'Найти работу', 'Find work',
          ky: 'Жумуш табуу', uz: 'Ish topish'),
      () => tr3(
          '给工人和施工队：附近要建的房子按工种推给你，看得到图纸和工程量再报名。',
          'Шеберлер мен бригадаларға: жақын жердегі салынатын үйлер мамандығыңыз бойынша келеді, сызбасы мен көлемін көріп барып өтінім бересіз.',
          'Мастерам и бригадам: дома, которые будут строить рядом, приходят по вашей специальности; вы видите чертёж и объёмы и только потом откликаетесь.',
          'For builders and crews: houses to be built nearby come to you by trade; you see the drawing and the quantities before you apply.',
          ky: 'Усталар менен бригадаларга: жакын жерде курула турган үйлөр кесибиңиз боюнча келет; чиймени жана көлөмдү көрүп анан өтүнмө бересиз.',
          uz: 'Ustalar va brigadalarga: yaqin atrofda quriladigan uylar kasbingiz boʻyicha keladi; chizma va hajmni koʻrib, keyin ariza berasiz.'),
      [
        (
          YIcon.location,
          () => tr3(
              '塔尔加尔 · 一层砖房 · 120 m²',
              'Талғар · бір қабатты кірпіш үй · 120 m²',
              'Талгар · одноэтажный кирпичный дом · 120 m²',
              'Talgar · one-storey brick house · 120 m²',
              ky: 'Талгар · бир кабаттуу кирпич үй · 120 m²',
              uz: 'Talgar · bir qavatli gʻishtli uy · 120 m²')
        ),
        (
          YIcon.hire,
          () => tr3('需要瓦工 · 6 月开工', 'Қалаушы керек · маусымда басталады',
              'Нужен каменщик · старт в июне', 'Mason needed · starts in June',
              ky: 'Дубалчы керек · июнда башталат',
              uz: 'Gʻishtchi kerak · iyunda boshlanadi')
        ),
      ]),
];

/// One stretch of the way from a drawing to a house, with the planned
/// features that belong to it. The first is what the app does today.
class VisionStage {
  const VisionStage(this.title, this.line, this.items);
  final String Function() title;
  final String Function() line;
  final List<String> items;
}

final visionStages = <VisionStage>[
  VisionStage(
      () => tr3(
          '设计房子', 'Үйді жобалау', 'Спроектировать дом', 'Design the house',
          ky: 'Үйдү долбоорлоо', uz: 'Uyni loyihalash'),
      () => tr3('画平面、看 3D、算造价', 'Жоспар сызу, 3D көру, құнын есептеу',
          'План, 3D и смета', 'Plan, 3D and the cost',
          ky: 'План, 3D жана смета', uz: 'Reja, 3D va smeta'),
      const []),
  VisionStage(
      () => tr3('找人来建', 'Салатын адамдарды табу', 'Найти, кто построит',
          'Find who will build it',
          ky: 'Куруучуларды табуу', uz: 'Quruvchilarni topish'),
      () => tr3(
          '发需求、看名片、比报价、直接聊',
          'Тапсырыс, профильдер, бағалар, хат алмасу',
          'Заявка, профили, предложения, переписка',
          'A request, profiles, quotes, messages',
          ky: 'Буйрутма, профилдер, сунуштар, кат алышуу',
          uz: 'Buyurtma, profillar, takliflar, yozishma'),
      const ['hire', 'pros', 'quotes', 'chat']),
  VisionStage(
      () => tr3('排日程，做计划', 'Кесте мен жоспар құру', 'Составить график и план',
          'Schedule and plan',
          ky: 'График жана план түзүү', uz: 'Jadval va reja tuzish'),
      () => tr3(
          '哪周做什么，下一步是什么',
          'Қай аптада не істеледі, келесі қадам қандай',
          'Что на какой неделе и что дальше',
          'What happens which week, and what is next',
          ky: 'Кайсы жумада эмне болот, кийинкиси эмне',
          uz: 'Qaysi haftada nima boʻladi, keyingisi nima'),
      const ['schedule', 'plan']),
  VisionStage(
      () => tr3('施工和验收', 'Құрылыс және қабылдау', 'Стройка и приёмка',
          'Building and checks',
          ky: 'Курулуш жана кабыл алуу', uz: 'Qurilish va qabul'),
      () => tr3(
          '一步步记录，验收后再往下走',
          'Кезең-кезеңімен жазылады, қабылданған соң жалғасады',
          'Этап за этапом, дальше только после приёмки',
          'Stage by stage, moving on only once checked',
          ky: 'Этап-этабы менен, кабыл алынгандан кийин гана улантылат',
          uz: 'Bosqichma-bosqich, qabuldan keyingina davom etadi'),
      const ['site']),
  VisionStage(
      () => tr3('给工人：找活干', 'Шеберлерге: жұмыс табу', 'Мастерам: найти работу',
          'For builders: find work',
          ky: 'Усталарга: жумуш табуу', uz: 'Ustalarga: ish topish'),
      () => tr3(
          '附近要建的房子，按工种找上门',
          'Жақын жердегі үйлер мамандығыңыз бойынша келеді',
          'Дома рядом приходят по вашей специальности',
          'Houses nearby come to you by trade',
          ky: 'Жакын жердеги үйлөр кесибиңиз боюнча келет',
          uz: 'Yaqin atrofdagi uylar kasbingiz boʻyicha keladi'),
      const ['jobs']),
];
