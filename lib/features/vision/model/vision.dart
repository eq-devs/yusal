import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// One feature Yusal plans to add, shown under 我的 → 愿景 as a concept.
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

/// The features taken out of the first release, in the order shown.
final visionItems = <VisionItem>[
  VisionItem(
      'hire',
      YIcon.hire,
      () => tr3('找工人、施工队', 'Шебер мен бригада табу', 'Найти мастеров и бригады', 'Find builders and crews', ky: 'Адистерди жана бригадаларды табуу', uz: 'Usta va brigadalarni topish'),
      () => tr3('把设计发成需求，附近的工人和施工队来报名。', 'Жобаны тапсырыс етіп жариялаңыз, жақын шеберлер өтінім береді.', 'Опубликуйте проект как заявку, и мастера рядом откликнутся.', 'Post your design as a request and nearby builders respond.', ky: 'Долбооруңузду суроо-талап катары жарыялаңыз, жакын адистер жооп берет.', uz: 'Loyihangizni soʻrov sifatida eʼlon qiling, yaqin ustalar javob beradi.'),
      [
        (YIcon.plan, () => tr3('我的设计 · 120 m²', 'Жобам · 120 m²', 'Мой проект · 120 m²', 'My design · 120 m²', ky: 'Долбоорум · 120 m²', uz: 'Loyiham · 120 m²')),
        (YIcon.people, () => tr3('3 个施工队报名', '3 бригада өтінім берді', 'Откликнулись 3 бригады', '3 crews responded', ky: '3 бригада жооп берди', uz: '3 brigada javob berdi')),
      ]),
  VisionItem(
      'quotes',
      YIcon.budget,
      () => tr3('比较报价', 'Бағаларды салыстыру', 'Сравнить предложения', 'Compare quotes', ky: 'Сунуштарды салыштыруу', uz: 'Takliflarni solishtirish'),
      () => tr3('几份报价按同一份工程量排在一起，一眼看出差别。', 'Ұсыныстар бір көлем бойынша қатар тұрады.', 'Предложения на одни и те же объёмы рядом, разница видна сразу.', 'Quotes for the same quantities side by side, so the difference is clear.', ky: 'Бир эле көлөмдөргө сунуштар катар турат, айырмасы дароо көрүнөт.', uz: 'Bir xil hajmlar uchun takliflar yonma-yon, farqi darhol koʻrinadi.'),
      [
        (YIcon.contract, () => tr3('报价 A', 'Ұсыныс A', 'Предложение A', 'Quote A', ky: 'Сунуш A', uz: 'Taklif A')),
        (YIcon.contract, () => tr3('报价 B', 'Ұсыныс B', 'Предложение B', 'Quote B', ky: 'Сунуш B', uz: 'Taklif B')),
      ]),
  VisionItem(
      'chat',
      YIcon.chat,
      () => tr3('私信', 'Жеке хабарлар', 'Личные сообщения', 'Messages', ky: 'Жеке билдирүүлөр', uz: 'Shaxsiy xabarlar'),
      () => tr3('和设计者、工人直接聊，设计和报价都能发在对话里。', 'Автор мен шеберлерге тікелей жазыңыз.', 'Пишите авторам и мастерам напрямую, с проектами и предложениями.', 'Talk with designers and builders directly, with designs and quotes in the chat.', ky: 'Авторлор жана адистер менен түз сүйлөшүңүз.', uz: 'Mualliflar va ustalar bilan bevosita yozishing.'),
      [
        (YIcon.profile, () => tr3('你好，这套房子能建吗？', 'Сәлем, бұл үйді салуға бола ма?', 'Здравствуйте, этот дом можно построить?', 'Hi, can this house be built?', ky: 'Салам, бул үйдү курса болобу?', uz: 'Salom, bu uyni qursa boʻladimi?')),
        (YIcon.hire, () => tr3('可以，下周看现场。', 'Иә, келесі аптада көреміз.', 'Да, посмотрим участок на неделе.', 'Yes, we can see the site next week.', ky: 'Ооба, кийинки жумада көрөбүз.', uz: 'Ha, keyingi hafta joyni koʻramiz.')),
      ]),
  VisionItem(
      'site',
      YIcon.progress,
      () => tr3('施工进度和验收', 'Құрылыс барысы мен қабылдау', 'Ход стройки и приёмка', 'Building progress and checks', ky: 'Куруунун жүрүшү жана кабыл алуу', uz: 'Qurilish jarayoni va qabul'),
      () => tr3('地基、墙体、屋顶一步步记录，每一步验收后再往下走。', 'Іргетас, қабырға, шатыр кезең-кезеңімен тексеріледі.', 'Фундамент, стены, крыша: каждый этап принимается по очереди.', 'Foundation, walls, roof: each stage checked before the next.', ky: 'Пайдубал, дубалдар, чатыр: ар бир этап кезеги менен кабыл алынат.', uz: 'Poydevor, devorlar, tom: har bir bosqich navbat bilan qabul qilinadi.'),
      [
        (YIcon.foundation, () => tr3('地基 · 已验收', 'Іргетас · қабылданды', 'Фундамент · принят', 'Foundation · checked', ky: 'Пайдубал · кабыл алынды', uz: 'Poydevor · qabul qilindi')),
        (YIcon.wall, () => tr3('墙体 · 进行中', 'Қабырға · жүріп жатыр', 'Стены · в работе', 'Walls · in progress', ky: 'Дубалдар · жүрүп жатат', uz: 'Devorlar · jarayonda')),
      ]),
  VisionItem(
      'pros',
      YIcon.verified,
      () => tr3('工人名片和认证', 'Шебер профилі мен растау', 'Профили мастеров и проверка', 'Pro profiles and verification', ky: 'Адистин профили жана текшерүү', uz: 'Usta profili va tekshiruv'),
      () => tr3('工人和施工队的名片，附带做过的房子和核验过的身份。', 'Шеберлердің жасаған үйлері мен расталған профилі.', 'Профили мастеров с их домами и проверенной личностью.', 'Profiles of builders with the houses they built and a checked identity.', ky: 'Адистердин курган үйлөрү жана текшерилген профили.', uz: 'Ustalarning qurgan uylari va tekshirilgan profili.'),
      [
        (YIcon.profile, () => tr3('瓦工 · 8 年', 'Қалаушы · 8 жыл', 'Каменщик · 8 лет', 'Mason · 8 years', ky: 'Дубалчы · 8 жыл', uz: 'Gʻishtchi · 8 yil')),
        (YIcon.verified, () => tr3('已核验', 'Расталған', 'Проверен', 'Verified', ky: 'Текшерилген', uz: 'Tekshirilgan')),
      ]),
];
