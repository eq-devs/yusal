import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/shared/model/models.dart';

/// Names of codes and common words of the platform in Chinese, Kazakh and
/// Russian.

String regionName(String code) => switch (code) {
      'almaty' => tr3('阿拉木图', 'Алматы', 'Алматы', 'Almaty', ky: 'Алматы', uz: 'Olmaota'),
      'talgar' => tr3('塔尔加尔', 'Талғар', 'Талгар', 'Talgar', ky: 'Талгар', uz: 'Talgar'),
      'kaskelen' => tr3('卡斯克连', 'Қаскелең', 'Каскелен', 'Kaskelen', ky: 'Каскелең', uz: 'Qaskelen'),
      'esik' => tr3('伊塞克', 'Есік', 'Есик', 'Esik', ky: 'Есик', uz: 'Esik'),
      'konaev' => tr3('科纳耶夫', 'Қонаев', 'Конаев', 'Konaev', ky: 'Конаев', uz: 'Qonayev'),
      'otegen' => tr3('乌特根巴特尔', 'Өтеген батыр', 'Отеген батыр', 'Otegen Batyr', ky: 'Өтөгөн Батыр', uz: 'Oʻtegen Botir'),
      '' => '',
      _ => code,
    };

/// Square and cubic metres: Cyrillic "м" outside Chinese.
String get sqm => isKk ? 'м²' : 'm²';
String get sqm3 => isKk ? 'м³' : 'm³';

String unitLabel(String code) => switch (code) {
      'total' => tr3('总价', 'жалпы', 'итого', 'total', ky: 'бардыгы', uz: 'jami'),
      'day' => tr3('天', 'күн', 'день', 'day', ky: 'күн', uz: 'kun'),
      'm3' => sqm3,
      'm2' => sqm,
      'm' => tr3('米', 'м', 'м', 'm', ky: 'м', uz: 'm'),
      'pcs' => tr3('个', 'дана', 'шт.', 'pcs', ky: 'даана', uz: 'dona'),
      't' => tr3('吨', 'т', 'т', 't', ky: 'т', uz: 't'),
      'hour' => tr3('小时', 'сағ', 'час', 'hour', ky: 'саат', uz: 'soat'),
      _ => code,
    };

/// "per m³" style suffix; empty for totals.
String perUnit(String code) => code == 'total' ? '' : ' / ${unitLabel(code)}';

String postTagName(String code) => switch (code) {
      'one_floor' => tr3('一层', 'Бір қабат', 'Один этаж', 'One floor', ky: 'Бир кабат', uz: 'Bir qavat'),
      'two_floors' => tr3('两层', 'Екі қабат', 'Два этажа', 'Two floors', ky: 'Эки кабат', uz: 'Ikki qavat'),
      'brick' => tr3('砖混', 'Кірпіш', 'Кирпич', 'Brick', ky: 'Кыш', uz: 'Gʻisht'),
      'wood' => tr3('木结构', 'Ағаш', 'Дерево', 'Timber', ky: 'Жыгач', uz: 'Yogʻoch'),
      'sip' => tr3('SIP 板', 'SIP', 'SIP-панели', 'SIP panels', ky: 'SIP панелдер', uz: 'SIP panellar'),
      'garage' => tr3('带车库', 'Гараж', 'С гаражом', 'With a garage', ky: 'Гараж менен', uz: 'Garaj bilan'),
      'budget' => tr3('经济型', 'Үнемді', 'Бюджетный', 'Budget', ky: 'Үнөмдүү', uz: 'Tejamkor'),
      'large' => tr3('大户型', 'Үлкен', 'Большой', 'Large', ky: 'Чоң', uz: 'Katta'),
      _ => code,
    };

String feedSortName(FeedSort s) => switch (s) {
      FeedSort.newest => tr3('最新', 'Жаңа', 'Новые', 'Newest', ky: 'Эң жаңылары', uz: 'Eng yangilari'),
      FeedSort.popular => tr3('最热', 'Танымал', 'Популярные', 'Popular', ky: 'Популярдуу', uz: 'Ommabop'),
      FeedSort.topRated => tr3('评分最高', 'Үздік', 'Лучшие', 'Top rated', ky: 'Эң жогору бааланган', uz: 'Eng yuqori baholangan'),
    };

String noticeText(AppNotification n) {
  final t = quoteTitle(n.title);
  final text = switch (n.kind) {
    NoticeKind.newApplication =>
      tr3('$t收到新的报名／报价', '$t жаңа өтінім келді', '$t новый отклик', 'New response $t', ky: 'Жаңы жооп $t', uz: 'Yangi javob $t'),
    NoticeKind.postLiked =>
      tr3('有人喜欢你的房子$t', 'Біреуге $t үйіңіз ұнады', 'Ваш дом $t кому-то понравился', 'Someone liked your house $t', ky: 'Бирөө сиздин $t үйүңүздү жактырды', uz: 'Kimdir $t uyingizni yoqtirdi'),
    NoticeKind.milestoneRequested => tr3('$t师傅申请节点验收',
        '$t кезеңді қабылдау сұралды', '$t мастер просит принять этап', '$t: the pro asks you to accept a stage', ky: '$t: адис этапты кабыл алууну суранат', uz: '$t: mutaxassis bosqichni qabul qilishni soʻramoqda'),
    NoticeKind.milestoneAnswered => tr3('$t房主回复了节点验收',
        '$t кезең бойынша жауап', '$t владелец ответил по этапу', '$t: the owner replied about the stage', ky: '$t: ээси этап боюнча жооп берди', uz: '$t: egasi bosqich boʻyicha javob berdi'),
    NoticeKind.workLogged => tr3('$t今天的记工已提交，请确认', '$t бүгінгі жұмыс жазылды',
        '$t записан рабочий день, подтвердите',
        "$t: today's work day was logged; please confirm", ky: '$t: бүгүнкү иш күнү жазылды; ырастаңыз', uz: '$t: bugungi ish kuni qayd etildi; tasdiqlang'),
    NoticeKind.postReused => tr3(
        '有人用你的房子$t开始了自己的设计',
        'Біреу $t үйіңізден жоба бастады',
        'По вашему дому $t начали новый проект',
        'Someone started a design from your house $t', ky: 'Бирөө сиздин $t үйүңүздөн долбоор баштады', uz: 'Kimdir $t uyingizdan loyiha boshladi'),
    NoticeKind.postCommented =>
      tr3('你的房子$t收到新评论', '$t үйіңізге жаңа пікір', 'Новый комментарий к дому $t', 'New comment on your house $t', ky: '$t үйүңүзгө жаңы комментарий', uz: '$t uyingizga yangi izoh'),
    NoticeKind.commentReplied =>
      tr3('$t有人回复了你的评论', '$t үйіндегі пікіріңізге жауап келді', 'Ответ на ваш комментарий к дому $t', '$t: someone replied to your comment', ky: '$t: комментарийиңизге жооп беришти', uz: '$t: izohingizga javob berishdi'),
    NoticeKind.commentHelpful => tr3(
        '作者觉得你对$t的评论有用',
        '$t авторы пікіріңізді пайдалы деді',
        'Автор $t считает ваш комментарий полезным',
        'The author of $t found your comment helpful', ky: '$t автору комментарийиңизди пайдалуу деп тапты', uz: '$t muallifi izohingizni foydali deb topdi'),
    NoticeKind.confirmRequest => tr3('$t对方发起合作约定，请确认', '$t келісімді растаңыз',
        '$t вам предложили соглашение',
        "$t: you've been offered an agreement; please confirm", ky: '$t: сизге макулдашуу сунушталды; ырастаңыз', uz: '$t: sizga kelishuv taklif qilindi; tasdiqlang'),
    NoticeKind.cooperationConfirmed => tr3(
        '$t合作已双方确认', '$t келісім расталды', '$t сотрудничество подтверждено', '$t: cooperation confirmed by both sides', ky: '$t: кызматташууну эки тарап ырастады', uz: '$t: hamkorlikni ikkala tomon tasdiqladi'),
    NoticeKind.cooperationDeclined => tr3(
        '$t合作未成立', '$t келісім жасалмады', '$t сотрудничество не состоялось', "$t: the cooperation didn't happen", ky: '$t: кызматташуу болгон жок', uz: '$t: hamkorlik amalga oshmadi'),
    NoticeKind.agreementChange =>
      tr3('$t合作约定有变更', '$t келісім өзгерді', '$t изменение соглашения', '$t: the agreement changed', ky: '$t: макулдашуу өзгөрдү', uz: '$t: kelishuv oʻzgardi'),
    NoticeKind.endRequest =>
      tr3('$t对方请求结束合作', '$t аяқтау сұралды', '$t запрос на завершение', '$t: the other side asks to finish', ky: '$t: экинчи тарап бүтүрүүнү суранат', uz: '$t: ikkinchi tomon yakunlashni soʻramoqda'),
    NoticeKind.ended =>
      tr3('$t合作已结束', '$t келісім аяқталды', '$t сотрудничество завершено', '$t: cooperation finished', ky: '$t: кызматташуу бүттү', uz: '$t: hamkorlik yakunlandi'),
    NoticeKind.reviewReceived =>
      tr3('$t收到评价，提交你的评价后双方公开', '$t пікір келді', '$t вам оставили отзыв', '$t: you got a review; post yours and both go public', ky: '$t: сизге пикир калтырышты; өзүңүздүкүн жарыялаңыз, экөө тең ачылат', uz: '$t: sizga sharh qoldirishdi; oʻzingiznikini eʼlon qiling, ikkalasi ham ochiladi'),
    NoticeKind.demandExpiring =>
      tr3('$t即将到期', '$t мерзімі бітуде', '$t скоро истекает', '$t expires soon', ky: '$t мөөнөтү жакында бүтөт', uz: '$t muddati tez orada tugaydi'),
    NoticeKind.demandExpired =>
      tr3('$t已到期，可续期或关闭', '$t мерзімі өтті', '$t срок истёк', '$t has expired; extend or close it', ky: '$t мөөнөтү бүттү; узартыңыз же жабыңыз', uz: '$t muddati tugadi; uzaytiring yoki yoping'),
    NoticeKind.outcomeFollowUp => tr3('$t找到合适的人了吗？', '$t адам таптыңыз ба?',
        '$t удалось найти исполнителя?',
        '$t: did you find the right person?', ky: '$t: керектүү адамды таптыңызбы?', uz: '$t: kerakli odamni topdingizmi?'),
    NoticeKind.reviewApproved =>
      tr3('$t已通过审核，开始招募', '$t тексеруден өтті', '$t прошло проверку', '$t passed review; hiring has started', ky: '$t текшерүүдөн өттү; жалдоо башталды', uz: '$t tekshiruvdan oʻtdi; yollash boshlandi'),
    NoticeKind.reviewRejected =>
      tr3('$t审核未通过，请查看原因', '$t қабылданбады', '$t не прошло проверку', "$t didn't pass review; see the reason", ky: '$t текшерүүдөн өткөн жок; себебин караңыз', uz: '$t tekshiruvdan oʻtmadi; sababini koʻring'),
    NoticeKind.demandChanged => tr3(
        '$t需求已修改，请重新确认你的报名／报价', '$t тапсырыс өзгерді', '$t заявка изменилась', '$t: the request changed; please confirm your response again', ky: '$t: суроо-талап өзгөрдү; жообуңузду кайра ырастаңыз', uz: '$t: soʻrov oʻzgardi; javobingizni qayta tasdiqlang'),
    NoticeKind.applicationNotSelected =>
      tr3('$t发布者暂未选用你的报名', '$t сіз таңдалмадыңыз', '$t ваш отклик не выбран', "$t: the poster didn't choose your response", ky: '$t: жарыялоочу сиздин жообуңузду тандаган жок', uz: '$t: eʼlon beruvchi javobingizni tanlamadi'),
    // The title of a removed comment is the comment's own opening words.
    NoticeKind.contentRemoved when n.commentId.isNotEmpty => tr3(
        '你的评论$t因违反社区规范被删除',
        '$t пікіріңіз ереже бұзғаны үшін алынып тасталды',
        'Ваш комментарий $t удалён за нарушение правил',
        'Your comment $t was taken down for breaking the rules', ky: '$t комментарийиңиз эреже бузгандыгы үчүн өчүрүлдү', uz: '$t izohingiz qoidabuzarlik uchun olib tashlandi'),
    NoticeKind.contentRemoved when n.refType == RefType.post => tr3(
        '你的房子$t因违反社区规范已被下架，可申诉',
        '$t үйіңіз ереже бұзғаны үшін алынып тасталды, апелляция беруге болады',
        'Дом $t снят с публикации за нарушение правил, можно обжаловать',
        'Your house $t was taken down for breaking the rules; you can appeal', ky: '$t үйүңүз эрежени бузгандыгы үчүн алынып салынды; даттана аласыз', uz: '$t uyingiz qoidabuzarlik uchun olib tashlandi; apellyatsiya berishingiz mumkin'),
    NoticeKind.contentRemoved when n.refType == RefType.demand => tr3(
        '你的需求$t因违反社区规范已被下架，可申诉',
        '$t тапсырысыңыз ереже бұзғаны үшін алынып тасталды, апелляция беруге болады',
        'Заявка $t снята за нарушение правил, можно обжаловать',
        'Your request $t was taken down for breaking the rules; you can appeal', ky: '$t суроо-талабыңыз эрежени бузгандыгы үчүн алынып салынды; даттана аласыз', uz: '$t soʻrovingiz qoidabuzarlik uchun olib tashlandi; apellyatsiya berishingiz mumkin'),
    NoticeKind.contentRemoved when t.isEmpty => tr3(
        '你的内容因违反社区规范已被下架，可申诉',
        'Жарияланымыңыз ереже бұзғаны үшін алынып тасталды, апелляция беруге болады',
        'Ваша публикация снята за нарушение правил, можно обжаловать',
        'Your post was taken down for breaking the rules; you can appeal', ky: 'Жарыяңыз эрежени бузгандыгы үчүн алынып салынды; даттана аласыз', uz: 'Eʼloningiz qoidabuzarlik uchun olib tashlandi; apellyatsiya berishingiz mumkin'),
    NoticeKind.contentRemoved => tr3(
        '$t因违反社区规范已被下架，可申诉',
        '$t ереже бұзғаны үшін алынып тасталды, апелляция беруге болады',
        'Публикация $t снята за нарушение правил, можно обжаловать',
        '$t was taken down for breaking the rules; you can appeal', ky: '$t эрежени бузгандыгы үчүн алынып салынды; даттана аласыз', uz: '$t qoidabuzarlik uchun olib tashlandi; apellyatsiya berishingiz mumkin'),
    NoticeKind.reportResolved when t.isEmpty => tr3('你的举报已处理，谢谢', 'Шағымыңыз қаралды, рақмет', 'Ваша жалоба рассмотрена, спасибо', 'Your report was handled, thank you', ky: 'Арызыңыз каралды, рахмат', uz: 'Shikoyatingiz koʻrib chiqildi, rahmat'),
    NoticeKind.reportResolved => tr3(
        '你对$t的举报已处理，谢谢',
        '$t туралы шағымыңыз қаралды, рақмет',
        'Ваша жалоба на $t рассмотрена, спасибо',
        'Your report about $t was handled, thank you', ky: '$t жөнүндөгү арызыңыз каралды, рахмат', uz: '$t haqidagi shikoyatingiz koʻrib chiqildi, rahmat'),
    NoticeKind.accountRestricted => tr3(
        '你的账号已被限制发布与联系，可申诉',
        'Аккаунтыңызға жариялау мен байланысу шектелді, апелляция беруге болады',
        'Вам ограничили публикации и сообщения, можно обжаловать',
        'Your account is restricted from posting and contacting; you can appeal', ky: 'Аккаунтуңузга жарыялоо жана байланышуу чектелди; даттана аласыз', uz: 'Akkauntingizda eʼlon va bogʻlanish cheklandi; apellyatsiya berishingiz mumkin'),
    NoticeKind.accountRestored => tr3('你的账号已恢复正常', 'Аккаунтыңыз қалпына келді',
        'Ограничения с аккаунта сняты',
        'Your account is back to normal', ky: 'Аккаунтуңуз кадимки абалына кайтты', uz: 'Akkauntingiz odatiy holatga qaytdi'),
    NoticeKind.appealAnswered when t.isEmpty => tr3('你的申诉有了结果', 'Апелляцияңыз бойынша шешім шықты', 'Есть решение по обжалованию', 'Your appeal was decided', ky: 'Даттанууңуз боюнча чечим чыкты', uz: 'Apellyatsiyangiz boʻyicha qaror chiqdi'),
    NoticeKind.appealAnswered => tr3('你对$t的申诉有了结果',
        '$t бойынша апелляцияңызға шешім шықты', 'Есть решение по обжалованию: $t', 'Your appeal about $t was decided', ky: '$t боюнча даттанууңузга чечим чыкты', uz: '$t boʻyicha apellyatsiyangiz yuzasidan qaror chiqdi'),
    NoticeKind.verificationApproved =>
      tr3('$t已通过实名核验', '$t тексеруден өтті', '$t прошёл проверку', '$t passed identity verification', ky: '$t инсандыкты текшерүүдөн өттү', uz: '$t shaxsni tekshiruvdan oʻtdi'),
    NoticeKind.verificationRejected => tr3(
        '$t核验未通过，请查看原因',
        '$t тексеруден өтпеді, себебін қараңыз',
        '$t не прошёл проверку, см. причину',
        "$t didn't pass verification; see the reason", ky: '$t текшерүүдөн өткөн жок; себебин караңыз', uz: '$t tekshiruvdan oʻtmadi; sababini koʻring'),
    NoticeKind.unknown => tr3('你有一条新通知', 'Жаңа хабарлама', 'Новое уведомление', 'New notification', ky: 'Жаңы билдирме', uz: 'Yangi bildirishnoma'),
    NoticeKind.newDemandMatch => tr3('有符合你订阅条件的新需求$t',
        'Сізге сай жаңа тапсырыс: $t', 'Новая заявка по вашей подписке: $t', 'New request matching your subscription: $t', ky: 'Жазылууңузга ылайык жаңы суроо-талап: $t', uz: 'Obunangizga mos yangi soʻrov: $t'),
  };
  // Without a title the sentence closes up around where it would be.
  return text.replaceAll(RegExp(' {2,}'), ' ').trim();
}

/// A title in the quotes of the app's language.
String quoteTitle(String title) => title.isEmpty
    ? ''
    : switch (appLang) {
        AppLang.zh => '「$title」',
        AppLang.ru || AppLang.kk || AppLang.ky || AppLang.uz => '«$title»',
        _ => '“$title”',
      };

/// What happened, said first and short, for a row in the notices: who did
/// it when the notice knows. The house it is about goes on its own line.
String noticeEvent(AppNotification n) {
  final a = n.actorName;
  final who = a.isNotEmpty;
  return switch (n.kind) {
    NoticeKind.postLiked => who
        ? tr3('$a喜欢你的房子', '$a үйіңізді ұнатты', '$a: нравится ваш дом', '$a liked your house', ky: '$a үйүңүздү жактырды', uz: '$a uyingizni yoqtirdi')
        : tr3('有人喜欢你的房子', 'Біреу үйіңізді ұнатты', 'Ваш дом кому-то понравился', 'Someone liked your house', ky: 'Бирөө үйүңүздү жактырды', uz: 'Kimdir uyingizni yoqtirdi'),
    NoticeKind.postReused => who
        ? tr3('$a用你的房子开始了设计', '$a үйіңізден жоба бастады', '$a: новый проект по вашему дому', '$a started a design from your house', ky: '$a үйүңүздөн долбоор баштады', uz: '$a uyingizdan loyiha boshladi')
        : tr3('有人用你的房子开始了设计', 'Біреу үйіңізден жоба бастады', 'По вашему дому начали проект', 'Someone started a design from your house', ky: 'Бирөө үйүңүздөн долбоор баштады', uz: 'Kimdir uyingizdan loyiha boshladi'),
    NoticeKind.postCommented => who
        ? tr3('$a评论了你的房子', '$a үйіңізге пікір қалдырды', '$a: комментарий к вашему дому', '$a commented on your house', ky: '$a үйүңүзгө комментарий калтырды', uz: '$a uyingizga izoh qoldirdi')
        : tr3('你的房子收到新评论', 'Үйіңізге жаңа пікір', 'Новый комментарий к вашему дому', 'New comment on your house', ky: 'Үйүңүзгө жаңы комментарий', uz: 'Uyingizga yangi izoh'),
    NoticeKind.commentReplied => who
        ? tr3('$a回复了你的评论', '$a пікіріңізге жауап берді', '$a: ответ на ваш комментарий', '$a replied to your comment', ky: '$a комментарийиңизге жооп берди', uz: '$a izohingizga javob berdi')
        : tr3('有人回复了你的评论', 'Пікіріңізге жауап келді', 'Ответ на ваш комментарий', 'Someone replied to your comment', ky: 'Комментарийиңизге жооп келди', uz: 'Izohingizga javob keldi'),
    NoticeKind.commentHelpful => who
        ? tr3('$a觉得你的评论有用', '$a пікіріңізді пайдалы деді', '$a считает ваш комментарий полезным', '$a found your comment helpful', ky: '$a комментарийиңизди пайдалуу деп тапты', uz: '$a izohingizni foydali deb topdi')
        : tr3('作者觉得你的评论有用', 'Пікіріңіз пайдалы деп белгіленді', 'Ваш комментарий отметили полезным', 'Your comment was marked helpful', ky: 'Комментарийиңиз пайдалуу деп белгиленди', uz: 'Izohingiz foydali deb belgilandi'),
    NoticeKind.contentRemoved => n.commentId.isNotEmpty
        ? tr3('你的评论因违反社区规范被删除', 'Пікіріңіз ереже бұзғаны үшін алынып тасталды', 'Ваш комментарий удалён за нарушение правил', 'Your comment was taken down', ky: 'Комментарийиңиз эреже бузгандыгы үчүн өчүрүлдү', uz: 'Izohingiz qoidabuzarlik uchun olib tashlandi')
        : n.refType == RefType.demand
            ? tr3('你的需求已被下架', 'Тапсырысыңыз ереже бұзғаны үшін алынып тасталды', 'Ваша заявка снята за нарушение правил', 'Your request was taken down', ky: 'Суроо-талабыңыз эреже бузгандыгы үчүн алынды', uz: 'Soʻrovingiz qoidabuzarlik uchun olib tashlandi')
        : n.refType == RefType.post
            ? tr3('你的房子已被下架', 'Үйіңіз ереже бұзғаны үшін алынып тасталды', 'Ваш дом снят с публикации за нарушение правил', 'Your house was taken down', ky: 'Үйүңүз эреже бузгандыгы үчүн алынды', uz: 'Uyingiz qoidabuzarlik uchun olib tashlandi')
            : tr3('你的内容已被下架', 'Жарияланымыңыз ереже бұзғаны үшін алынып тасталды', 'Ваша публикация снята за нарушение правил', 'Your post was taken down', ky: 'Жарыяңыз эреже бузгандыгы үчүн алынды', uz: 'Eʼloningiz qoidabuzarlik uchun olib tashlandi'),
    NoticeKind.accountRestricted => tr3('你的账号已被限制', 'Аккаунтыңыз шектелді', 'Аккаунт ограничен', 'Your account is restricted', ky: 'Аккаунтуңуз чектелди', uz: 'Akkauntingiz cheklandi'),
    NoticeKind.reportResolved => tr3('你的举报已处理', 'Шағымыңыз қаралды', 'Ваша жалоба рассмотрена', 'Your report was handled', ky: 'Арызыңыз каралды', uz: 'Shikoyatingiz koʻrib chiqildi'),
    NoticeKind.appealAnswered => tr3('你的申诉有了结果', 'Апелляцияңыз бойынша шешім шықты', 'Есть решение по обжалованию', 'Your appeal was decided', ky: 'Даттанууңуз боюнча чечим чыкты', uz: 'Apellyatsiyangiz boʻyicha qaror chiqdi'),
    _ => noticeText(n),
  };
}

String reasonCodeText(String code) => switch (code) {
      'contact' => tr3('包含联系方式', 'Байланыс деректері бар', 'Указаны контакты', 'Contains contact details', ky: 'Байланыш маалыматтары бар', uz: 'Kontakt maʼlumotlari bor'),
      'fake' =>
        tr3('信息不真实或无法核实', 'Ақпарат шынайы емес', 'Недостоверная информация', 'False information', ky: 'Жалган маалымат', uz: 'Yolgʻon maʼlumot'),
      'illegal' =>
        tr3('包含违规内容', 'Ережеге қайшы мазмұн', 'Запрещённое содержание', 'Prohibited content', ky: 'Тыюу салынган мазмун', uz: 'Taqiqlangan kontent'),
      'incomplete' => tr3('信息不完整，请补充地点、范围和预算', 'Ақпарат толық емес',
          'Не хватает данных: место, объём, бюджет',
          'Missing details: place, scope, budget', ky: 'Маалымат жетишсиз: жер, көлөм, бюджет', uz: 'Maʼlumot yetarli emas: joy, hajm, byudjet'),
      'duplicate' =>
        tr3('重复发布', 'Қайталанған жарияланым', 'Повторная публикация', 'Duplicate post', ky: 'Кайталанган жарыя', uz: 'Takroriy eʼlon'),
      'abuse' =>
        tr3('辱骂、骚扰或歧视', 'Балағат не қудалау', 'Оскорбления или преследование', 'Abuse or harassment', ky: 'Кордоо же куугунтук', uz: 'Haqorat yoki taʼqib'),
      'spam' => tr3('广告或引流', 'Жарнама не спам', 'Реклама или спам', 'Advertising or spam', ky: 'Жарнама же спам', uz: 'Reklama yoki spam'),
      'ok' => tr3(
          '经核查未发现问题', 'Тексеруде бұзушылық табылмады', 'Нарушений не найдено', 'No violation found', ky: 'Бузуу табылган жок', uz: 'Qoidabuzarlik topilmadi'),
      _ => code,
    };

/// A reason as the reader should see it: preset codes are translated.
String reasonText(String reason) =>
    reason.startsWith('code:') ? reasonCodeText(reason.substring(5)) : reason;

/// One line where a part of the app could not be shown; the button under
/// it says what to do.
String get failedText => tr3('出了点问题', 'Қате шықты', 'Что-то пошло не так',
    'Something went wrong',
    ky: 'Бир нерсе туура эмес болду', uz: 'Nimadir notoʻgʻri ketdi');

String failureText(Object e) {
  if (e is! ApiFailure) {
    return tr3('出了点问题，请重试', 'Қате шықты, қайталаңыз', 'Что-то пошло не так', 'Something went wrong', ky: 'Бир нерсе туура эмес болду', uz: 'Nimadir notoʻgʻri ketdi');
  }
  return switch (e.code) {
    ApiCodes.notSignedIn => tr3('请先登录', 'Алдымен кіріңіз', 'Сначала войдите', 'Sign in first', ky: 'Адегенде кириңиз', uz: 'Avval kiring'),
    ApiCodes.forbidden => tr3('没有权限进行这个操作', 'Рұқсат жоқ', 'Нет доступа', 'No access', ky: 'Кирүү укугу жок', uz: 'Ruxsat yoʻq'),
    ApiCodes.notFound =>
      tr3('内容不存在或已下架', 'Табылмады не алынып тасталды', 'Не найдено или снято', 'Not found or taken down', ky: 'Табылган жок же алынып салынган', uz: 'Topilmadi yoki olib tashlangan'),
    ApiCodes.invalidState when e.details.contains('takenDown') => tr3(
        '这栋房子被下架了，不能再发布',
        'Бұл үй алынып тасталған, қайта жариялауға болмайды',
        'Этот дом сняли с публикации, выложить его снова нельзя',
        "This house was taken down and can't be published again",
        ky: 'Бул үй алынып салынган, аны кайра жарыялоого болбойт',
        uz: 'Bu uy olib tashlangan, uni qayta eʼlon qilib boʻlmaydi'),
    ApiCodes.invalidState => tr3('现在不能这样操作', 'Қазіргі күйде болмайды', 'Сейчас это действие недоступно', "This action isn't available right now", ky: 'Бул аракет азыр жеткиликсиз', uz: 'Bu amal hozir mavjud emas'),
    ApiCodes.invalidInput =>
      tr3('请检查填写内容', 'Толтыруды тексеріңіз', 'Проверьте заполнение', 'Check the form', ky: 'Форманы текшериңиз', uz: 'Formani tekshiring'),
    ApiCodes.blocked =>
      tr3('你们之间已拉黑，无法联系', 'Бұғатталған', 'Связь заблокирована', 'Contact blocked', ky: 'Байланыш бөгөттөлгөн', uz: 'Aloqa bloklangan'),
    ApiCodes.rateLimited =>
      tr3('发送太频繁，请稍后再试', 'Тым жиі, кейінірек', 'Слишком часто, подождите', 'Too often; please wait', ky: 'Өтө тез-тез; күтө туруңуз', uz: 'Juda tez-tez; kutib turing'),
    ApiCodes.network =>
      tr3('网络不可用，请稍后重试', 'Желі жоқ, кейінірек қайталаңыз', 'Нет сети, повторите позже', 'No network; try again later', ky: 'Тармак жок; кийинчерээк кайталаңыз', uz: 'Tarmoq yoʻq; keyinroq qayta urining'),
    ApiCodes.restricted =>
      tr3('账号受限，暂时不能发布或联系', 'Аккаунт шектелген', 'Аккаунт ограничен', 'Account restricted', ky: 'Аккаунт чектелген', uz: 'Akkaunt cheklangan'),
    ApiCodes.conflict => tr3('云端备份在别处改过', 'Бұлттағы көшірме басқа жерде өзгерді', 'Копия в облаке изменена в другом месте', 'The cloud copy was changed elsewhere', ky: 'Булуттагы көчүрмө башка жерде өзгөртүлгөн', uz: 'Bulutdagi nusxa boshqa joyda oʻzgartirilgan'),
    ApiCodes.emailTaken => tr3('这个邮箱已注册，请直接登录', 'Бұл пошта тіркелген, кіріңіз',
        'Эта почта уже зарегистрирована, войдите',
        'This email is already registered; sign in', ky: 'Бул email катталган; кириңиз', uz: 'Bu email roʻyxatdan oʻtgan; kiring'),
    ApiCodes.badCredentials =>
      tr3('邮箱或密码不正确', 'Пошта не құпиясөз қате', 'Неверная почта или пароль', 'Wrong email or password', ky: 'Email же сырсөз туура эмес', uz: 'Email yoki parol notoʻgʻri'),
    ApiCodes.invalidCode => tr3('验证码不对或已过期', 'Код қате немесе ескірген',
        'Код неверный или устарел', 'The code is wrong or expired',
        ky: 'Код туура эмес же эскирген', uz: 'Kod notoʻgʻri yoki eskirgan'),
    ApiCodes.providerTaken => tr3(
        '这个账号已经绑定在另一个 Üisal 账号上',
        'Бұл кіру басқа Üisal аккаунтына тіркелген',
        'Этот вход уже привязан к другому аккаунту Üisal',
        'This sign-in is already linked to another Üisal account', ky: 'Бул кирүү ыкмасы башка Üisal аккаунтуна байланган', uz: 'Bu kirish usuli boshqa Üisal akkauntiga ulangan'),
    ApiCodes.providerLinked => tr3(
        '已经绑定了同类账号，请先解绑',
        'Осы түрі қосылған, алдымен ажыратыңыз',
        'Такой вход уже привязан, сначала отвяжите',
        'This sign-in is already linked; unlink it first', ky: 'Бул кирүү ыкмасы буга чейин байланган; адегенде ажыратыңыз', uz: 'Bu kirish usuli allaqachon ulangan; avval uzing'),
    ApiCodes.lastMethod => tr3(
        '至少要保留一种登录方式',
        'Кемінде бір кіру тәсілі қалуы керек',
        'Должен остаться хотя бы один способ входа',
        'At least one sign-in method must remain', ky: 'Жок дегенде бир кирүү ыкмасы калышы керек', uz: 'Kamida bitta kirish usuli qolishi kerak'),
    ApiCodes.noEmail => tr3('账号没有邮箱，无法设置密码', 'Аккаунтта пошта жоқ',
        'У аккаунта нет почты для пароля',
        'The account has no email for a password', ky: 'Аккаунтта сырсөз үчүн email жок', uz: 'Akkauntda parol uchun email yoʻq'),
    _ => tr3('出了点问题，请重试', 'Қате шықты', 'Что-то пошло не так', 'Something went wrong', ky: 'Бир нерсе туура эмес болду', uz: 'Nimadir notoʻgʻri ketdi'),
  };
}

/// 1250000 → "1 250 000 ₸".
String money(num? value, {String unit = 'total'}) =>
    value == null ? '—' : '${groupDigits(value)} ₸${perUnit(unit)}';

/// An amount in a few characters, as the design tool's budget chip writes
/// it: "18,4 млн", "1840 万", "18.4M".
String shortAmount(double v) => v < 1e6
    ? groupDigits((v / 1000).round() * 1000)
    : isKk || isRu || isKy
        ? '${dec((v / 1e6).toStringAsFixed(1))} млн'
        : isUz
            ? '${dec((v / 1e6).toStringAsFixed(1))} mln'
            : isEn
                ? '${(v / 1e6).toStringAsFixed(1)}M'
                : '${(v / 1e4).round()} 万';

/// What a published house costs, in tenge: "≈ 2036 万 ₸".
String shortCost(num value) => '≈ ${shortAmount(value.toDouble())} ₸';

String fmtDay(DateTime? d) {
  if (d == null) return tr3('待协商', 'Келісіледі', 'По договорённости', 'By agreement', ky: 'Макулдашуу боюнча', uz: 'Kelishuv boʻyicha');
  String two(int n) => n.toString().padLeft(2, '0');
  // Day first, as dates are written in Kazakhstan.
  if (isWestern) return '${two(d.day)}.${two(d.month)}.${d.year}';
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// "3 天前" style age.
String ago(DateTime then, DateTime now) {
  final d = now.difference(then);
  if (d.inMinutes < 1) return tr3('刚刚', 'жаңа ғана', 'только что', 'just now', ky: 'азыр эле', uz: 'hozirgina');
  if (d.inHours < 1) {
    return tr3('${d.inMinutes} 分钟前', '${d.inMinutes} мин бұрын',
        '${d.inMinutes} мин назад',
        '${d.inMinutes} min ago', ky: '${d.inMinutes} мүн. мурун', uz: '${d.inMinutes} daq. oldin');
  }
  if (d.inDays < 1) {
    return tr3(
        '${d.inHours} 小时前', '${d.inHours} сағ бұрын', '${d.inHours} ч назад', '${d.inHours} h ago', ky: '${d.inHours} саат мурун', uz: '${d.inHours} soat oldin');
  }
  return tr3(
      '${d.inDays} 天前', '${d.inDays} күн бұрын', '${d.inDays} дн. назад', '${d.inDays} d ago', ky: '${d.inDays} күн мурун', uz: '${d.inDays} kun oldin');
}

String numText(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

String deletedName(Account? a) => a == null || a.deleted
    ? tr3('已注销用户', 'Жойылған пайдаланушы', 'Удалённый пользователь', 'Deleted user', ky: 'Өчүрүлгөн колдонуучу', uz: 'Oʻchirilgan foydalanuvchi')
    : a.displayName;

String feedbackTopicName(String k) => switch (k) {
      'layout' => tr3('布局', 'Жоспар', 'Планировка', 'Layout', ky: 'Пландоо', uz: 'Rejalashtirish'),
      'light' => tr3('采光朝向', 'Жарық', 'Свет и ориентация', 'Light and orientation', ky: 'Жарык жана багыт', uz: 'Yorugʻlik va yoʻnalish'),
      'cost' => tr3('项目预算', 'Жоба сметасы', 'Смета проекта', 'Project budget', ky: 'Долбоор сметасы', uz: 'Loyiha smetasi'),
      'structure' => tr3('结构', 'Құрылым', 'Конструкция', 'Structure', ky: 'Конструкция', uz: 'Konstruksiya'),
      'look' => tr3('外观', 'Сыртқы түрі', 'Внешний вид', 'Appearance', ky: 'Сырткы көрүнүш', uz: 'Tashqi koʻrinish'),
      'warmth' => tr3('保暖', 'Жылу', 'Утепление', 'Insulation', ky: 'Жылуулоо', uz: 'Issiqlik izolyatsiyasi'),
      _ => k,
    };
