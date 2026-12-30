import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The issue list: what the checks found and what the user wrote down, the
/// fixes the app can make by itself, and the way to each on a drawing.
extension IssuesTabPart on HouseEditorState {
  Widget issuesTab(bool wide) {
    final t = Tokens.of(context);
    final doc = history.present;
    final results = runChecks(doc, derived);
    final building = [
      ...constructionChecks(doc, derived, nameOf: displayRoomName),
      ...heatChecks(doc, heatLoss(doc, derived)),
      ...siteChecks(doc, nameOf: siteItemName),
    ];
    const ruleTitles = {
      'R01': ('房间偏窄', 'Бөлме тар'),
      'R02': ('墙占满了空间', 'Қабырға орынды толық алды'),
      'R03': ('面积偏小', 'Аудан аз'),
      'R04': ('房间没有门', 'Бөлменің есігі жоқ'),
      'R05': ('卧室没有窗', 'Жатын бөлмеде терезе жоқ'),
      'R06': ('楼梯放不下', 'Баспалдақ сыймайды'),
      'R07': ('门窗位置无效', 'Есік-терезе орны жарамсыз'),
      'R08': ('主入口', 'Басты кіреберіс'),
      'R09': ('有空间未划分', 'Бөлінбеген орын бар'),
      'R10': ('门窗重叠', 'Есік-терезе қабаттасады'),
      'R11': ('卫生间门对着厨房', 'Дәретхана есігі асүйге ашылады'),
      'R12': ('厨房或客厅没有窗', 'Асүйде не қонақ бөлмеде терезе жоқ'),
      'R13': ('门偏窄', 'Есік тар'),
      'R14': ('墙没有接上', 'Қабырға жалғанбаған'),
      'R15': ('家具被压住了', 'Жиһаз қысылып қалды'),
      'R16': ('门外没有阳台', 'Есіктің сыртында балкон жоқ'),
      'R17': ('只能从外面进', 'Тек сырттан кіреді'),
    };
    // Which floor and which room a finding is about: several rooms are
    // often all called "房间", and their messages then read the same.
    String? where(String? floorId, [List<String> ids = const []]) {
      final f = doc.floors.indexWhere((x) => x.id == floorId);
      if (f < 0) return null;
      final name = displayFloorName(doc.floors[f].name);
      final room =
          doc.floors[f].rooms.where((r) => ids.contains(r.id)).firstOrNull;
      if (room == null) return name;
      final area = derived.floors[f].base.roomGeometry
          .where((g) => g.id == room.id)
          .firstOrNull
          ?.area(doc.extras.areaBasis);
      return [
        name,
        displayRoomName(room),
        if (area != null) '${dec((area / 1e6).toStringAsFixed(1))} $unitM2'
      ].join(' · ');
    }

    final items = <({
      Level level,
      String title,
      String text,
      String? where,
      String? floorId,
      List<PlanRect> areas,
      bool foundation,
      bool site,
      UserIssue? own,
      String key,
      VoidCallback? fix
    })>[
      for (final i in doc.extras.issues)
        (
          key: 'own:${i.id}',
          fix: null,
          level: Level.values[i.level.index],
          title: i.title,
          text: i.text,
          where: where(i.floorId),
          floorId: i.floorId,
          areas: [
            for (final a in i.areas)
              PlanRect(a.$1.toDouble(), a.$2.toDouble(), a.$3.toDouble(),
                  a.$4.toDouble())
          ],
          foundation: false,
          site: false,
          own: i
        ),
      for (final r in results)
        (
          key: issueKey(r.ruleId, r.floorId, r.objectIds.join(',')),
          fix: fixFor(r),
          level: r.level == 'important' ? Level.crit : Level.warn,
          title: tr(ruleTitles[r.ruleId]!.$1, ruleTitles[r.ruleId]!.$2),
          text: coreMessage(r.message),
          where: where(r.floorId, r.objectIds),
          floorId: r.floorId,
          areas: [if (r.focus != null) r.focus!],
          foundation: false,
          site: false,
          own: null
        ),
      for (final c in building)
        (
          key: issueKey(c.code, c.floorId, c.title.$1),
          fix: null,
          level: Level.values[c.level.index],
          title: tr3(c.title.$1, c.title.$2, c.title.$3, c.title.$4,
              ky: c.title.$5, uz: c.title.$6),
          text: tr3(c.text.$1, c.text.$2, c.text.$3, c.text.$4,
              ky: c.text.$5, uz: c.text.$6),
          where: where(c.floorId),
          floorId: c.floorId,
          areas: c.areas,
          foundation: c.showFoundation,
          site: c.site,
          own: null
        ),
    ]
      ..removeWhere((i) => ignoredIssues.contains(i.key))
      ..sort((a, b) {
        // The user's own notes first, then by severity.
        final own = (a.own == null ? 1 : 0).compareTo(b.own == null ? 1 : 0);
        return own != 0 ? own : a.level.index.compareTo(b.level.index);
      });
    final asking = items
        .where((i) =>
            i.own != null || i.level == Level.crit || i.level == Level.warn)
        .toList();
    // "All" leads with what asks for a change, in plain words; the checks
    // for the builder (often trade terms) and the good points wait below.
    final folded = issueFilter == null && !issuesUnfolded
        ? items.length - asking.length
        : 0;
    final shown = issueFilter == null
        ? (issuesUnfolded ? items : asking)
        : items.where((i) => i.level == issueFilter).toList();
    String levelName(Level l) => switch (l) {
          Level.crit => tr3('严重', 'Маңызды', 'Критично', 'Critical',
              ky: 'Олуттуу', uz: 'Jiddiy'),
          Level.warn => tr3(
              '建议改', 'Өзгерткен жөн', 'Стоит исправить', 'Worth fixing',
              ky: 'Оңдоого татыктуу', uz: 'Tuzatish kerak'),
          Level.chk => tr3(
              '需确认', 'Тексеру керек', 'Нужно проверить', 'Needs checking',
              ky: 'Текшерүү керек', uz: 'Tekshirish kerak'),
          Level.ok => tr3(
              '做得好', 'Жақсы шешім', 'Удачное решение', 'Good choice',
              ky: 'Жакшы тандоо', uz: 'Yaxshi tanlov'),
        };
    // The same number as the "issues" chip on the plan: what asks for a
    // change. The rest only asks to be checked, or says what is good.
    final toFix = items
        .where((i) => i.level == Level.crit || i.level == Level.warn)
        .length;
    return page([
      Text(
          key: const Key('issues-to-fix'),
          toFix == 0
              ? tr3('没有需要改的问题', 'Түзететін мәселе жоқ', 'Нечего исправлять',
                  'Nothing to fix',
                  ky: 'Оңдой турган маселе жок', uz: 'Tuzatadigan muammo yoʻq')
              : tr3('$toFix 个问题需要改', 'Түзетуге $toFix мәселе',
                  'Замечаний к исправлению: $toFix', 'Issues to fix: $toFix',
                  ky: 'Оңдоочу маселелер: $toFix',
                  uz: 'Tuzatiladigan muammolar: $toFix'),
          style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: toFix == 0 ? t.ink : t.warnText)),
      Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PillToggle(
                label: tr3('全部', 'Барлығы', 'Все', 'All',
                    ky: 'Баары', uz: 'Hammasi'),
                checkbox: false,
                selected: issueFilter == null,
                onChanged: (_) => update(() => issueFilter = null)),
            for (final l in Level.values)
              PillToggle(
                  label:
                      '${levelName(l)} ${items.where((i) => i.level == l).length}',
                  checkbox: false,
                  selected: issueFilter == l,
                  onChanged: (v) => update(() => issueFilter = v ? l : null)),
            Btn(
                label: tr3(
                    '添加问题', 'Мәселе қосу', 'Добавить замечание', 'Add an issue',
                    ky: 'Маселе кошуу', uz: 'Muammo qoʻshish'),
                icon: YIcons.add,
                primary: true,
                onPressed: () => editIssue(null)),
          ]),
      if (shown.isEmpty)
        InfoCard(children: [
          Text(
              tr3(
                  '没有需要处理的提示',
                  'Өңдейтін ескерту жоқ',
                  'Нет предупреждений, требующих действий',
                  'No warnings that need action',
                  ky: 'Чара көрүүнү талап кылган эскертүү жок',
                  uz: 'Choralar talab qiladigan ogohlantirish yoʻq'),
              style: TextStyle(color: t.muted))
        ]),
      for (final i in shown)
        Sheet(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: IntrinsicHeight(
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Container(
                      width: 4,
                      decoration: BoxDecoration(
                          color: levelColor(t, i.level),
                          borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Row(children: [
                          TagPill(levelName(i.level), levelColor(t, i.level)),
                          if (i.own != null) ...[
                            const SizedBox(width: 6),
                            TagPill(
                                tr3('我的记录', 'Менің жазбам', 'Моя запись',
                                    'My note',
                                    ky: 'Менин эскертмем', uz: 'Mening izohim'),
                                t.muted),
                          ],
                          if (i.where != null) ...[
                            const SizedBox(width: 6),
                            Flexible(
                                child: Text(i.where!,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: t.muted))),
                          ],
                        ]),
                        const SizedBox(height: 4),
                        Text(i.title,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        if (i.text.isNotEmpty)
                          Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 8),
                              child: Text(i.text,
                                  style: TextStyle(
                                      fontSize: 13,
                                      height: 1.5,
                                      color: t.muted))),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (i.fix != null)
                            Btn(
                                key: Key('issue-fix-${i.key}'),
                                label: tr3('帮我改', 'Түзетіп бер', 'Исправить',
                                    'Fix it for me',
                                    ky: 'Оңдоп бер', uz: 'Tuzatib ber'),
                                icon: YIcons.ai,
                                primary: true,
                                onPressed: i.fix),
                          if (i.own == null &&
                              (i.level == Level.crit || i.level == Level.warn))
                            Btn(
                                key: Key('issue-ignore-${i.key}'),
                                label: tr3('先不管', 'Әзірге қалсын',
                                    'Пока оставить', 'Not now',
                                    ky: 'Азырынча калсын',
                                    uz: 'Hozircha qolsin'),
                                onPressed: () {
                                  update(() => ignoredIssues.add(i.key));
                                  notify(
                                      tr3('先不管这一条', 'Бұл әзірге қалды',
                                          'Пока оставлено', 'Left for now',
                                          ky: 'Бул азырынча калды',
                                          uz: 'Bu hozircha qoldi'),
                                      undo: () => update(
                                          () => ignoredIssues.remove(i.key)));
                                }),
                          if (i.areas.isNotEmpty)
                            Btn(
                                label: i.site
                                    ? tr3(
                                        '在宅基地图中定位',
                                        'Учаскеден көрсету',
                                        'Показать на участке',
                                        'Show on the site',
                                        ky: 'Участокто көрсөтүү',
                                        uz: 'Uchastkada koʻrsatish')
                                    : tr3('在平面图中定位', 'Жоспардан көрсету',
                                        'Показать на плане', 'Show on the plan',
                                        ky: 'Планда көрсөтүү',
                                        uz: 'Rejada koʻrsatish'),
                                icon: YIcons.location,
                                onPressed: () => i.site
                                    ? locateOnSite(i.areas)
                                    : locate(i.floorId, i.areas,
                                        foundation: i.foundation)),
                          if (i.own != null) ...[
                            Btn(
                                label: tr3('编辑', 'Өзгерту', 'Изменить', 'Edit',
                                    ky: 'Түзөтүү', uz: 'Tahrirlash'),
                                icon: YIcons.edit,
                                onPressed: () => editIssue(i.own)),
                            Btn(
                                label: deleteText,
                                icon: YIcons.delete,
                                danger: true,
                                onPressed: () => action(
                                    'DeleteIssue', {'issueId': i.own!.id})),
                          ],
                        ]),
                      ])),
                ]))),
      if (folded > 0)
        Btn(
            key: const Key('issues-unfold'),
            label: tr3(
                '还有 $folded 项：给施工队确认的和做得好的',
                'Тағы $folded: құрылысшылар тексеретіні мен жақсы шешімдер',
                'Ещё $folded: что проверить строителям и удачные решения',
                '$folded more: checks for the builder and good points',
                ky: 'Дагы $folded: куруучулар текшере турган жана жакшы чечимдер',
                uz: 'Yana $folded: quruvchilar tekshiradigan va yaxshi yechimlar'),
            icon: YIcons.chevronDown,
            onPressed: () => update(() => issuesUnfolded = true)),
      Note(tr3(
          '这些是设计建议，不能代替当地规范和结构计算。',
          'Бұл — жобалау ұсыныстары. Жергілікті норма мен конструкция есебін алмастырмайды.',
          'Это рекомендации по проекту. Они не заменяют местные нормы и расчёт конструкций.',
          "These are design suggestions. They don't replace local codes or structural calculation.",
          ky: 'Булар долбоорлоо сунуштары. Жергиликтүү ченемдерди жана конструкция эсебин алмаштырбайт.',
          uz: 'Bular loyihalash tavsiyalari. Mahalliy meʼyorlar va konstruksiya hisobini almashtirmaydi.')),
    ]);
  }

  /// What a finding is called in [ignoredIssues].
  String issueKey(String code, String? floorId, String what) =>
      '$code:${floorId ?? ''}:$what';

  /// The walls of [roomId] on floor [index]: outside ones, or the ones it
  /// shares with another room, longest first.
  List<WallSegment> roomWalls(int index, String roomId,
      {required bool outside}) {
    final base = derived.floors[index].base;
    bool mine(UnitEdge e) =>
        base.owners[e.negative] == roomId || base.owners[e.positive] == roomId;
    bool between(UnitEdge e) =>
        base.owners[e.negative] != null && base.owners[e.positive] != null;
    return [
      for (final w in base.wallSegments)
        if (w.kind != 'open' &&
            (w.kind == 'exterior') == outside &&
            w.edges.any(mine) &&
            (outside || w.edges.any((e) => mine(e) && between(e))))
          w
    ]..sort(
        (a, b) => (b.end.pos - b.start.pos).compareTo(a.end.pos - a.start.pos));
  }

  /// Puts a door or window in the middle of the first of [walls] that takes
  /// it; its id, or null when none does.
  String? putOn(String floorId, List<WallSegment> walls, OpeningKind kind) {
    for (final w in walls) {
      final before = {
        for (final f in history.present.floors) ...f.openings.map((o) => o.id)
      };
      final r = action(
          'AddOpening',
          {
            'floorId': floorId,
            'anchor': w.ref.anchor,
            'kind': kind,
            'tapT': (w.end.pos - w.start.pos) / 2,
            'centerAtTap': true,
          },
          quiet: true);
      if (r is Applied) {
        return history.present.floors
            .expand((f) => f.openings)
            .firstWhere((o) => !before.contains(o.id))
            .id;
      }
    }
    return null;
  }

  /// "Fix it for me" for a layout finding with one plain fix: a door into a
  /// room shut off, a window where one is missing, a way in, a wider door,
  /// furniture moved back into a room. Null for the others.
  VoidCallback? fixFor(CheckResult r) {
    final floorId = r.floorId;
    final index = history.present.floors.indexWhere((f) => f.id == floorId);
    void done(bool ok) {
      if (ok) {
        notify(
            tr3('改好了', 'Түзетілді', 'Исправлено', 'Fixed',
                ky: 'Оңдолду', uz: 'Tuzatildi'),
            undo: undo);
      } else {
        notify(tr3(
            '这一条没法自动改，请在图上改',
            'Мұны өзі түзете алмадым, жоспардан түзетіңіз',
            'Это не исправить само, поправьте на плане',
            "This can't be fixed by itself; change it on the plan",
            ky: 'Муну өзү оңдой албадым, планда оңдоңуз',
            uz: 'Buni oʻzi tuzatib boʻlmadi, rejada tuzating'));
      }
    }

    switch (r.ruleId) {
      case 'R04' when index >= 0 && r.objectIds.isNotEmpty:
        return () => done(putOn(
                floorId!,
                [
                  ...roomWalls(index, r.objectIds.first, outside: false),
                  ...roomWalls(index, r.objectIds.first, outside: true),
                ],
                OpeningKind.door) !=
            null);
      case 'R17' when index >= 0 && r.objectIds.isNotEmpty:
        return () => done(putOn(
                floorId!,
                roomWalls(index, r.objectIds.first, outside: false),
                OpeningKind.door) !=
            null);
      case 'R05' || 'R12' when index >= 0 && r.objectIds.isNotEmpty:
        return () => done(putOn(
                floorId!,
                roomWalls(index, r.objectIds.first, outside: true),
                OpeningKind.window) !=
            null);
      case 'R08':
        return () {
          final ground = history.present.floors.first;
          final way = derived.floors.first.openings
              .where((p) =>
                  p.opening is! WindowOpening &&
                  p.status == 'ok' &&
                  p.host?.kind == 'exterior')
              .firstOrNull;
          String? door = way?.opening.id;
          if (door == null) {
            final rooms = [...ground.rooms]..sort((a, b) =>
                (a.type == RoomType.hall || a.type == RoomType.living ? 0 : 1)
                    .compareTo(
                        b.type == RoomType.hall || b.type == RoomType.living
                            ? 0
                            : 1));
            for (final room in rooms) {
              door = putOn(ground.id, roomWalls(0, room.id, outside: true),
                  OpeningKind.door);
              if (door != null) break;
            }
          }
          done(door != null &&
              action('SetMainEntrance', {'openingId': door}, quiet: true)
                  is Applied);
        };
      case 'R13' when r.objectIds.isNotEmpty:
        final id = r.objectIds.first;
        final entrance = id == history.present.mainEntranceOpeningId;
        return () => done(action(
            'ResizeOpening', {'openingId': id, 'width': entrance ? 900 : 700},
            quiet: true) is Applied);
      case 'R15' when floorId != null:
        return () => done(
            action('MoveFurnitureIn', {'floorId': floorId}, quiet: true)
                is Applied);
    }
    return null;
  }

  /// Show [areas] on the drawing of the plot and make them pulse.
  void locateOnSite(List<PlanRect> areas) => update(() {
        tab = 'site';
        siteHighlights = areas;
        beat();
      });

  /// Show [areas] on the plan of [floorId]: zoom there and make them pulse.
  void locate(String? floorId, List<PlanRect> areas,
      {bool foundation = false}) {
    final index = history.present.floors.indexWhere((f) => f.id == floorId);
    update(() {
      cancelDrag();
      clearWallSelection();
      clearSelection();
      if (index >= 0) floorIndex = index;
      derive();
      if (foundation) showFoundation = true;
      tab = 'plan';
      tool = EditorTool.browse;
      focus = null;
      flash([
        for (final a in areas)
          a.area == 0
              ? PlanRect(
                  a.left - 400, a.bottom - 400, a.right + 400, a.top + 400)
              : a
      ]);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || canvasSize.isEmpty || highlights.isEmpty) return;
      var box = highlights.first;
      for (final a in highlights.skip(1)) {
        box = PlanRect(
            math.min(box.left, a.left),
            math.min(box.bottom, a.bottom),
            math.max(box.right, a.right),
            math.max(box.top, a.top));
      }
      final r = interactionPainter().rectangle(box, canvasSize).inflate(40);
      final scale = math
          .min(canvasSize.width / r.width, canvasSize.height / r.height)
          .clamp(1.0, 3.0);
      final m = Matrix4.identity()
        ..translateByDouble(canvasSize.width / 2, canvasSize.height / 2, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1)
        ..translateByDouble(-r.center.dx, -r.center.dy, 0, 1);
      canvasTransform.value = m;
    });
  }

  Future<void> editIssue(UserIssue? issue) async {
    final title = TextEditingController(text: issue?.title ?? '');
    final text = TextEditingController(text: issue?.text ?? '');
    var level = issue?.level ?? IssueLevel.chk;
    String? roomId;
    final rooms = floor.rooms;
    final saved = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, setDialog) => AlertDialog(
                    title: Text(issue == null
                        ? tr3('添加问题', 'Мәселе қосу', 'Добавить замечание',
                            'Add an issue',
                            ky: 'Маселе кошуу', uz: 'Muammo qoʻshish')
                        : tr3('编辑问题', 'Мәселені өзгерту', 'Изменить замечание',
                            'Edit the issue',
                            ky: 'Маселени түзөтүү', uz: 'Muammoni tahrirlash')),
                    content: SizedBox(
                        width: 460,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                              Wrap(spacing: 6, children: [
                                for (final l in IssueLevel.values)
                                  ChoiceChip(
                                      label: Text(switch (l) {
                                        IssueLevel.crit => tr3('严重', 'Маңызды',
                                            'Критично', 'Critical',
                                            ky: 'Олуттуу', uz: 'Jiddiy'),
                                        IssueLevel.warn => tr3(
                                            '建议改',
                                            'Өзгерткен жөн',
                                            'Стоит исправить',
                                            'Worth fixing',
                                            ky: 'Оңдоого татыктуу',
                                            uz: 'Tuzatish kerak'),
                                        IssueLevel.chk => tr3(
                                            '需确认',
                                            'Тексеру керек',
                                            'Нужно проверить',
                                            'Needs checking',
                                            ky: 'Текшерүү керек',
                                            uz: 'Tekshirish kerak'),
                                        IssueLevel.ok => tr3(
                                            '做得好',
                                            'Жақсы шешім',
                                            'Удачное решение',
                                            'Good choice',
                                            ky: 'Жакшы тандоо',
                                            uz: 'Yaxshi tanlov'),
                                      }),
                                      selected: level == l,
                                      onSelected: (_) =>
                                          setDialog(() => level = l)),
                              ]),
                              const SizedBox(height: 10),
                              TextField(
                                  textInputAction: TextInputAction.next,
                                  controller: title,
                                  autofocus: true,
                                  decoration: InputDecoration(
                                      labelText: tr3(
                                          '标题', 'Тақырып', 'Заголовок', 'Title',
                                          ky: 'Аталышы', uz: 'Sarlavha'))),
                              const SizedBox(height: 10),
                              TextField(
                                  controller: text,
                                  minLines: 3,
                                  maxLines: 8,
                                  decoration: InputDecoration(
                                      labelText: tr3('说明', 'Түсіндірме',
                                          'Описание', 'Description',
                                          ky: 'Сүрөттөмө', uz: 'Tavsif'))),
                              const SizedBox(height: 10),
                              if (rooms.isNotEmpty)
                                DropdownButtonFormField<String?>(
                                    initialValue: roomId,
                                    decoration: InputDecoration(
                                        labelText: tr3(
                                            '在平面上标记的房间 (可选)',
                                            'Жоспарда белгілейтін бөлме (міндетті емес)',
                                            'Комната для отметки на плане (необязательно)',
                                            'Room to mark on the plan (optional)',
                                            ky:
                                                'Планда белгилей турган бөлмө (милдеттүү эмес)',
                                            uz:
                                                'Rejada belgilanadigan xona (ixtiyoriy)')),
                                    items: [
                                      DropdownMenuItem(
                                          child: Text(issue?.areas.isNotEmpty ??
                                                  false
                                              ? tr3(
                                                  '保留原区域',
                                                  'Бұрынғы аймақ',
                                                  'Оставить прежнюю область',
                                                  'Keep the previous area',
                                                  ky:
                                                      'Мурунку аймакты калтыруу',
                                                  uz:
                                                      'Oldingi hududni qoldirish')
                                              : tr3('不标记', 'Белгілемеу',
                                                  'Не отмечать', "Don't mark",
                                                  ky: 'Белгилебөө',
                                                  uz: 'Belgilamaslik'))),
                                      for (final r in rooms)
                                        DropdownMenuItem(
                                            value: r.id,
                                            child: Text(displayRoomName(r))),
                                    ],
                                    onChanged: (v) =>
                                        setDialog(() => roomId = v)),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(cancelText)),
                      FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text(tr3('保存', 'Сақтау', 'Сохранить', 'Save',
                              ky: 'Сактоо', uz: 'Saqlash'))),
                    ])));
    if (saved != true || !mounted) return;
    List<(int, int, int, int)>? areas;
    if (roomId != null) {
      final g = base.roomGeometry.firstWhere((r) => r.id == roomId);
      areas = [
        for (final r in g.clearRects)
          (r.left.round(), r.bottom.round(), r.right.round(), r.top.round())
      ];
    }
    if (issue == null) {
      action('AddIssue', {
        'level': level,
        'title': title.text,
        'text': text.text,
        if (areas != null) 'floorId': floor.id,
        if (areas != null) 'areas': areas,
      });
    } else {
      action('UpdateIssue', {
        'issueId': issue.id,
        'level': level,
        'title': title.text,
        'text': text.text,
        if (areas != null) 'floorId': floor.id,
        if (areas != null) 'areas': areas,
      });
    }
  }
}
