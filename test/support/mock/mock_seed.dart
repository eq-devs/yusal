import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'mock_backend.dart';
import 'package:yusal/features/shared/model/design_snapshot.dart';

/// Ids of the seeded demo accounts; developer tools sign in as them.
abstract final class SeedIds {
  static const owner = 'acc_owner';
  static const owner2 = 'acc_owner2';
  static const mason = 'acc_mason';
  static const team = 'acc_team';
  static const electrician = 'acc_elec';
  static const roofTeam = 'acc_roof';
  static const admin = 'acc_admin';
}

/// Demo data for the pilot region (Almaty surroundings): a handful of
/// accounts, published houses with comments, and a report.
/// Demo text in the language the app was opened in, so a Kazakh or Russian
/// speaker does not meet a feed written in Chinese. The seed is built once,
/// when the backend starts.
String _l(String zh, String kk, String ru) => tr3(zh, kk, ru, null);

void seedMockData(MockBackend b) {
  final now = b.now;
  DateTime ago(int days, [int hours = 0]) =>
      now.subtract(Duration(days: days, hours: hours));

  void account(String id, String phone, String name, {bool admin = false}) =>
      b.accounts[id] = Account(
          id: id,
          phone: phone,
          displayName: name,
          createdAt: ago(60),
          role: admin ? AdminRoles.superadmin : null);
  account(SeedIds.owner, '+77010000001', 'Айгерім');
  account(SeedIds.owner2, '+77010000002', 'Динара');
  account(SeedIds.mason, '+77010000003', 'Болат');
  account(SeedIds.team, '+77010000004', 'Нұрлан');
  account(SeedIds.electrician, '+77010000005', 'Ерлан');
  account(SeedIds.roofTeam, '+77010000006', 'Самат');
  account(SeedIds.admin, '+77010000009',
      _l('Ūisal 审核', 'Ūisal модераторы', 'Модератор Ūisal'),
      admin: true);

  // Snapshots and house posts: the feed everyone sees first.
  final demoFacts = <String, DesignExtract>{};
  DesignSnapshot snap(String id, String owner, String project, String name,
      String summary, List<QtyItem> lines) {
    var counter = 0;
    final kind = id == 'snap_erlan' || id == 'snap_dinara' ? 'two' : 'three';
    final doc = createTemplate(
        kind, ago(6).toUtc().toIso8601String(), () => 'demo${counter++}');
    final facts = extractDesign(doc, snapshotStages);
    demoFacts[id] = facts;
    final frozen = buildSnapshot(
        projectId: project,
        doc: doc,
        stages: snapshotStages,
        lines: lines,
        summary: tr3(
            '${facts.width / 1000} × ${facts.depth / 1000} 米 · ${facts.floors} 层 · 建筑面积 ${facts.buildingArea.toStringAsFixed(0)} ㎡',
            '${facts.width / 1000} × ${facts.depth / 1000} м · ${facts.floors} қабат · ${facts.buildingArea.toStringAsFixed(0)} м²',
            '${facts.width / 1000} × ${facts.depth / 1000} м · этажей: ${facts.floors} · ${facts.buildingArea.toStringAsFixed(0)} м²',
            null));
    return DesignSnapshot(
        id: id,
        ownerId: owner,
        projectId: project,
        projectName: name,
        designUpdatedAt: doc.meta.updatedAt,
        extractedAt: ago(6),
        stages: snapshotStages,
        lines: lines,
        summary: frozen.summary,
        planJson: frozen.planJson);
  }

  const q = QtySource.design;
  b.snapshots['snap_aigerim'] = snap(
      'snap_aigerim',
      SeedIds.owner,
      'seed_p1',
      _l('塔尔加尔一层砖房', 'Талғардағы бір қабатты кірпіш үй',
          'Одноэтажный кирпичный дом в Талгаре'),
      _l('12 × 11 m，一层，130 m²，4 个房间', '12 × 11 м, бір қабат, 130 м², 4 бөлме',
          '12 × 11 м, один этаж, 130 м², 4 комнаты'),
      [
        QtyItem(
            name: _l('条形基础混凝土', 'Таспалы іргетас бетоны',
                'Бетон ленточного фундамента'),
            quantity: 28,
            unit: 'm3',
            source: q,
            stage: 'found'),
        QtyItem(
            name: _l('外墙砌筑', 'Сыртқы қабырға қалау', 'Кладка наружных стен'),
            quantity: 62,
            unit: 'm3',
            source: q,
            stage: 'walls'),
        QtyItem(
            name: _l('内墙砌筑', 'Ішкі қабырға қалау', 'Кладка внутренних стен'),
            quantity: 21,
            unit: 'm3',
            source: q,
            stage: 'walls'),
        QtyItem(
            name: _l('屋面', 'Шатыр', 'Кровля'),
            quantity: 168,
            unit: 'm2',
            source: q,
            stage: 'roof'),
      ]);
  b.snapshots['snap_dinara'] = snap(
      'snap_dinara',
      SeedIds.owner2,
      'seed_p2',
      _l('卡斯克连两层别墅', 'Қаскелеңдегі екі қабатты коттедж',
          'Двухэтажный коттедж в Каскелене'),
      _l(
          '14 × 12 m，两层，290 m²，7 个房间，带车库',
          '14 × 12 м, екі қабат, 290 м², 7 бөлме, гаражы бар',
          '14 × 12 м, два этажа, 290 м², 7 комнат, с гаражом'),
      [
        QtyItem(
            name: _l('条形基础混凝土', 'Таспалы іргетас бетоны',
                'Бетон ленточного фундамента'),
            quantity: 46,
            unit: 'm3',
            source: q,
            stage: 'found'),
        QtyItem(
            name: _l('外墙砌筑', 'Сыртқы қабырға қалау', 'Кладка наружных стен'),
            quantity: 128,
            unit: 'm3',
            source: q,
            stage: 'walls'),
        QtyItem(
            name: _l('楼板', 'Аражабын плитасы', 'Перекрытие'),
            quantity: 168,
            unit: 'm2',
            source: q,
            stage: 'walls'),
        QtyItem(
            name: _l('屋面', 'Шатыр', 'Кровля'),
            quantity: 210,
            unit: 'm2',
            source: q,
            stage: 'roof'),
      ]);
  b.snapshots['snap_team'] = snap(
      'snap_team',
      SeedIds.team,
      'seed_p3',
      _l('伊西克紧凑型住宅', 'Есіктегі шағын үй', 'Компактный дом в Есике'),
      _l('10 × 9 m，一层，86 m²，3 个房间', '10 × 9 м, бір қабат, 86 м², 3 бөлме',
          '10 × 9 м, один этаж, 86 м², 3 комнаты'),
      [
        QtyItem(
            name: _l('条形基础混凝土', 'Таспалы іргетас бетоны',
                'Бетон ленточного фундамента'),
            quantity: 19,
            unit: 'm3',
            source: q,
            stage: 'found'),
        QtyItem(
            name: _l('外墙砌筑', 'Сыртқы қабырға қалау', 'Кладка наружных стен'),
            quantity: 44,
            unit: 'm3',
            source: q,
            stage: 'walls'),
        QtyItem(
            name: _l('屋面', 'Шатыр', 'Кровля'),
            quantity: 118,
            unit: 'm2',
            source: q,
            stage: 'roof'),
      ]);
  b.snapshots['snap_erlan'] = snap(
      'snap_erlan',
      SeedIds.electrician,
      'seed_p4',
      _l('阿拉木图郊区一层半', 'Алматы маңындағы мансардалы үй',
          'Дом с мансардой под Алматы'),
      _l(
          '11 × 10 m，一层加阁楼，150 m²，5 个房间',
          '11 × 10 м, бір қабат пен мансарда, 150 м², 5 бөлме',
          '11 × 10 м, этаж с мансардой, 150 м², 5 комнат'),
      [
        QtyItem(
            name: _l('条形基础混凝土', 'Таспалы іргетас бетоны',
                'Бетон ленточного фундамента'),
            quantity: 25,
            unit: 'm3',
            source: q,
            stage: 'found'),
        QtyItem(
            name: _l('外墙砌筑', 'Сыртқы қабырға қалау', 'Кладка наружных стен'),
            quantity: 58,
            unit: 'm3',
            source: q,
            stage: 'walls'),
        QtyItem(
            name: _l('屋面', 'Шатыр', 'Кровля'),
            quantity: 172,
            unit: 'm2',
            source: q,
            stage: 'roof'),
      ]);

  HousePost post(String id, String owner, String snapId, String title,
          String story, String region,
          {required double area,
          required int floors,
          required int rooms,
          required int cost,
          required int days,
          List<String> tags = const [],
          bool open = true,
          List<String> focus = const [],
          int likes = 0}) =>
      HousePost(
          id: id,
          ownerId: owner,
          projectId: b.snapshots[snapId]!.projectId,
          snapshotId: snapId,
          title: title,
          story: story,
          region: region,
          createdAt: ago(days),
          updatedAt: ago(days),
          area: demoFacts[snapId]!.buildingArea,
          floors: demoFacts[snapId]!.floors,
          rooms: demoFacts[snapId]!.rooms,
          estimatedCost: cost,
          tags: tags,
          openForBuilders: open,
          focus: focus,
          likeCount: likes);
  b.posts['post_aigerim'] = post(
      'post_aigerim',
      SeedIds.owner,
      'snap_aigerim',
      _l('给父母盖的一层砖房', 'Ата-анама арналған бір қабатты кірпіш үй',
          'Одноэтажный кирпичный дом для родителей'),
      _l(
          '父母年纪大了，想要一层、没有台阶的房子。客厅朝南，两个卧室朝东。基础已经打好，现在找砌墙的师傅。',
          'Ата-анам қартайды, сондықтан бір қабатты, баспалдақсыз үй керек. Қонақ бөлме оңтүстікке, екі жатын бөлме шығысқа қарайды. Іргетас құйылды, енді қабырға қалайтын шебер іздеп жүрмін.',
          'Родители уже в возрасте, поэтому дом в один этаж и без ступенек. Гостиная смотрит на юг, две спальни — на восток. Фундамент залит, теперь ищу каменщиков.'),
      'talgar',
      area: 130,
      floors: 1,
      rooms: 4,
      cost: 18500000,
      days: 6,
      tags: const ['one_floor', 'brick'],
      likes: 3);
  b.posts['post_dinara'] = post(
      'post_dinara',
      SeedIds.owner2,
      'snap_dinara',
      _l('两层别墅，带车库和露台', 'Гаражы мен террасасы бар екі қабатты үй',
          'Двухэтажный дом с гаражом и террасой'),
      _l(
          '一家五口住。一楼公共空间，二楼四个卧室。想明年春天开工，先听听大家的意见，预算是不是合理。',
          'Бес адамдық отбасыға арналған. Бірінші қабатта ортақ бөлмелер, екіншіде төрт жатын бөлме. Келесі көктемде бастағымыз келеді; алдымен пікіріңізді білгіміз келеді: бюджет шындыққа жанаса ма?',
          'Для семьи из пяти человек. На первом этаже общие комнаты, на втором четыре спальни. Хотим начать весной; сначала послушаем мнения — реален ли бюджет?'),
      'kaskelen',
      area: 290,
      floors: 2,
      rooms: 7,
      cost: 52000000,
      days: 12,
      tags: const ['two_floors', 'garage', 'large'],
      open: false,
      focus: const ['cost', 'layout'],
      likes: 5);
  b.posts['post_team'] = post(
      'post_team',
      SeedIds.team,
      'snap_team',
      _l('120 平米紧凑型住宅方案（可承建）', '120 м² шағын үй жобасы (салып береміз)',
          'Проект компактного дома 120 м² (можем построить)'),
      _l(
          '我们施工队做过三栋这个户型，工期 70 天左右。分享出来给预算有限的家庭参考，欢迎直接联系。',
          'Біздің бригада осындай үш үй салды, мерзімі шамамен 70 күн. Бюджеті шектеулі отбасыларға үлгі ретінде бөлісіп отырмыз, тікелей жазыңыз.',
          'Наша бригада построила три таких дома, срок около 70 дней. Делимся для семей с небольшим бюджетом — пишите напрямую.'),
      'esik',
      area: 86,
      floors: 1,
      rooms: 3,
      cost: 11800000,
      days: 20,
      tags: const ['one_floor', 'budget'],
      open: false,
      likes: 2);
  b.posts['post_erlan'] = post(
      'post_erlan',
      SeedIds.electrician,
      'snap_erlan',
      _l('一层半带阁楼，自己画的第一版', 'Мансардалы үй, өзім сызған алғашқы нұсқа',
          'Дом с мансардой, мой первый вариант'),
      _l(
          '第一次用软件画房子，阁楼想做两个孩子的房间。不确定楼梯位置合不合理，请大家看看。',
          'Үйді бағдарламада бірінші рет сыздым, мансардаға екі балалар бөлмесін жасағым келеді. Баспалдақтың орны дұрыс па, білмеймін — қарап беріңізші.',
          'Впервые рисую дом в программе, в мансарде хочу сделать две детские. Не уверен, что лестница стоит удачно — посмотрите, пожалуйста.'),
      'almaty',
      area: 150,
      floors: 2,
      rooms: 5,
      cost: 23000000,
      days: 2,
      tags: const ['brick'],
      open: false,
      focus: const ['layout', 'structure'],
      likes: 1);
  b.likes['post_aigerim'] = {SeedIds.mason, SeedIds.team, SeedIds.owner2};
  b.likes['post_dinara'] = {
    SeedIds.mason,
    SeedIds.team,
    SeedIds.owner,
    SeedIds.roofTeam,
    SeedIds.electrician
  };
  b.likes['post_team'] = {SeedIds.owner, SeedIds.owner2};
  b.likes['post_erlan'] = {SeedIds.owner};

  void cmt(String id, String postId, String author, String text, int days,
      {int? rating, String? topic, String? parent, bool helpful = false}) {
    b.commentsById[id] = PostComment(
        id: id,
        postId: postId,
        authorId: author,
        text: text,
        createdAt: ago(days),
        rating: rating,
        topic: topic,
        parentId: parent,
        helpful: helpful);
    final p = b.posts[postId]!;
    b.posts[postId] = p.copyWith(
        commentCount: p.commentCount + 1,
        ratingSum: p.ratingSum + (rating ?? 0),
        ratingCount: p.ratingCount + (rating == null ? 0 : 1));
  }

  cmt(
      'cmt1',
      'post_aigerim',
      SeedIds.mason,
      _l(
          '布局很实用。外墙 300 加气块冬天够用，建议内墙也做 200。',
          'Жоспары ыңғайлы. Сыртқы қабырғаға 300 мм газоблок қыста жетеді, ішкісін де 200 мм еткен дұрыс.',
          'Планировка практичная. Газоблока 300 мм снаружи на зиму хватит, внутренние стены советую тоже делать 200.'),
      5,
      rating: 5);
  cmt(
      'cmt2',
      'post_aigerim',
      SeedIds.team,
      _l(
          '基础 28 方混凝土对 120 平米来说偏少，建议复核一下地基宽度。',
          '120 м² үйге 28 м³ бетон аздау сияқты, іргетастың енін қайта тексеріп көріңіз.',
          '28 м³ бетона на фундамент для 120 м² маловато, проверьте ширину ленты.'),
      4,
      rating: 4);
  cmt(
      'cmt3',
      'post_dinara',
      SeedIds.roofTeam,
      _l(
          '双坡屋面 210 平米，金属瓦大概 3 周。预算里屋面部分合理。',
          '210 м² қос беткейлі шатырды металл жабынқышпен шамамен 3 аптада жабамыз. Бюджеттегі шатыр бөлігі орынды.',
          'Двускатная кровля 210 м² из металлочерепицы — примерно 3 недели. Кровля в бюджете посчитана разумно.'),
      10,
      rating: 4,
      topic: 'cost');
  cmt(
      'cmt4',
      'post_dinara',
      SeedIds.owner,
      _l(
          '很漂亮，二楼卫生间最好和一楼上下对齐，省管道。',
          'Өте әдемі. Екінші қабаттағы санторапты біріншінің үстіне қойған дұрыс, құбыр үнемделеді.',
          'Очень красиво. Санузел на втором этаже лучше поставить над нижним — сэкономите на трубах.'),
      9,
      rating: 5,
      topic: 'layout',
      helpful: true);
  cmt(
      'cmt4r',
      'post_dinara',
      SeedIds.owner2,
      _l(
          '好建议，我把二楼卫生间挪到楼梯旁边。',
          'Жақсы кеңес, екінші қабаттағы санторапты баспалдақтың жанына жылжытамын.',
          'Хороший совет, перенесу санузел второго этажа к лестнице.'),
      8,
      parent: 'cmt4');
  cmt(
      'cmt5',
      'post_erlan',
      SeedIds.owner2,
      _l(
          '楼梯放客厅角落会更省空间。',
          'Баспалдақты қонақ бөлменің бұрышына қойса, орын үнемделеді.',
          'Лестница в углу гостиной сэкономит место.'),
      1,
      topic: 'layout');
  cmt(
      'cmt6',
      'post_erlan',
      SeedIds.mason,
      _l(
          '阁楼层高要留够 2.4 米的地方才能放床，屋架坡度可能要调陡。',
          'Мансардада кереует қоятын жерде биіктік 2,4 м болуы керек, шатыр еңісін тіктеу қажет болуы мүмкін.',
          'В мансарде там, где встанут кровати, нужна высота 2,4 м — возможно, скат придётся сделать круче.'),
      1,
      topic: 'structure');

  // One report waiting for the moderator.
  b.reportsById['rep_seed'] = Report(
      id: 'rep_seed',
      reporterId: SeedIds.mason,
      target: ReportTarget.demand,
      targetId: 'dem_rebar',
      reason: _l('工资信息不清楚', 'Жалақы туралы ақпарат түсініксіз',
          'Непонятно, сколько платят'),
      createdAt: ago(1));
}
