import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/widgets/dock_sheet.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What the plan's bar opens in its own place, one at a time.
enum PlanPanel { room, wall, opening, furniture, show }

/// The phone's plan bar: five things a house is made of and looked at by.
/// Each opens in the bar's place, as the 3D view's do; with a tool in hand
/// the panel says what to do next and holds the way out.
extension PlanDockPart on HouseEditorState {
  /// The panel that belongs to the tool in hand, however it was taken up.
  PlanPanel? get heldPanel => switch (tool) {
        EditorTool.browse => null,
        EditorTool.placeOpening || EditorTool.opening => PlanPanel.opening,
        EditorTool.placeFurniture ||
        EditorTool.placeUtility =>
          PlanPanel.furniture,
        EditorTool.measure => PlanPanel.show,
        EditorTool.wall ||
        EditorTool.drawWall ||
        EditorTool.selectWall ||
        EditorTool.editWall ||
        EditorTool.resize ||
        EditorTool.trace =>
          PlanPanel.wall,
        _ => PlanPanel.room,
      };

  PlanPanel? get openPlanPanel =>
      tab == 'plan' ? heldPanel ?? planPanel : null;

  void closePlanPanel() => update(() {
        resetInteraction();
        planPanel = null;
        dockDetent = DockDetent.small;
      });

  /// Opens [panel] with nothing in hand; walls and openings go straight to
  /// the tool, since there is one thing most people open them for.
  void showPlanPanel(PlanPanel panel) => update(() {
        resetInteraction();
        planPanel = panel;
        furnishRoomId = null;
        furnished = null;
        dockDetent = panel == PlanPanel.furniture
            ? DockDetent.medium
            : DockDetent.small;
        if (panel == PlanPanel.wall) startWallDrawing();
        if (panel == PlanPanel.opening) startOpening(nextOpening);
      });

  /// What the openings panel starts with: the kind last put up; at first a
  /// door, and windows once the floor has one.
  OpeningKind get nextOpening =>
      lastOpening ??
      (floor.openings.any((o) => o is DoorOpening)
          ? OpeningKind.window
          : OpeningKind.door);

  String planPanelName(PlanPanel panel) => switch (panel) {
        PlanPanel.room =>
          tr3('房间', 'Бөлме', 'Комната', 'Room', ky: 'Бөлмө', uz: 'Xona'),
        PlanPanel.wall =>
          tr3('墙', 'Қабырға', 'Стена', 'Wall', ky: 'Дубал', uz: 'Devor'),
        PlanPanel.opening => tr3('门窗', 'Есік-терезе', 'Двери и окна',
            'Doors & windows',
            ky: 'Эшик-терезе', uz: 'Eshik-deraza'),
        PlanPanel.furniture => tr3('家具', 'Жиһаз', 'Мебель', 'Furniture',
            ky: 'Эмерек', uz: 'Mebel'),
        PlanPanel.show => sceneShowName,
      };

  Widget planBar() {
    Widget button(String key, IconData icon, PlanPanel panel,
            {bool accent = false}) =>
        dockButton(key, icon, planPanelName(panel), false,
            () => showPlanPanel(panel),
            accent: accent);
    return Padding(
        // The same bar as the 3D view's.
        padding: const EdgeInsets.all(PhoneLayoutPart.barPad),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Nothing drawn yet: the first room is the one thing to do, so
          // it alone is large.
          if (emptyFloor) ...[
            FilledButton.icon(
                key: const Key('plan-add-room'),
                style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 16)),
                onPressed: () => showPlanPanel(PlanPanel.room),
                icon: const Icon(YIcons.houseAdd, size: 20),
                label: Text(
                    tr3('加房间', 'Бөлме қосу', 'Добавить комнату', 'Add a room',
                        ky: 'Бөлмө кошуу', uz: 'Xona qoʻshish'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis)),
            const SizedBox(height: 4),
          ],
          Row(children: [
            if (!emptyFloor)
              button('plan-add-room', YIcons.houseAdd, PlanPanel.room,
                  accent: true),
            button('quick-wall', YIcons.wall, PlanPanel.wall),
            button('quick-opening', YIcons.door, PlanPanel.opening),
            button('quick-furniture', YIcons.chair, PlanPanel.furniture),
            button('quick-layers', YIcons.eye, PlanPanel.show),
          ]),
        ]));
  }

  /// Electrical and water points, beside the furniture panel's title: its
  /// name while the title keeps one line beside it, else the bolt alone
  /// (the name as its tooltip), as on a narrow phone in Russian.
  Widget utilityButton() {
    final label = '水电'.trKey('Су-электр', 'Электрика и вода',
        'Electrical and water', 'Электр жана суу', 'Elektr va suv');
    Future<void> open() async {
      await chooseUtility();
      if (mounted && browse) closePlanPanel();
    }

    final scaler = MediaQuery.textScalerOf(context);
    double wide(String text, double size, FontWeight weight) => (TextPainter(
            text: TextSpan(
                text: text,
                style: TextStyle(fontSize: size, fontWeight: weight)),
            maxLines: 1,
            textScaler: scaler,
            textDirection: Directionality.of(context))
          ..layout())
        .width;
    // The sheet's inner width: the screen less the panel's own margins.
    final room = MediaQuery.sizeOf(context).width - 2 * 16 - 20 - 8;
    final needs = wide(planPanelName(PlanPanel.furniture), 20, FontWeight.w700) +
        16 +
        (13 + 16 + 6 + wide(label, 13, FontWeight.w500) + 13) +
        48;
    if (needs <= room) {
      return Btn(
          key: const Key('add-utility'),
          label: label,
          icon: YIcons.bolt,
          onPressed: open);
    }
    return IconButton(
        key: const Key('add-utility'),
        tooltip: label,
        onPressed: open,
        icon: const Icon(YIcons.bolt, size: 20));
  }

  /// The open panel: what it is for or what to do next, and its choices.
  Widget planPanelCard(PlanPanel panel) {
    final t = Tokens.of(context);
    final rows = switch (panel) {
      PlanPanel.room => roomChoices(),
      PlanPanel.wall => wallChoices(),
      PlanPanel.opening => openingChoices(),
      PlanPanel.furniture => const <Widget>[],
      PlanPanel.show => showChoices(),
    };
    final held = heldPanel != null;
    return Padding(
        key: ValueKey('plan-panel-${panel.name}'),
        padding: EdgeInsets.fromLTRB(20, 0, 8, rows.isEmpty ? 8 : 16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(children: [
                    if (held)
                      for (final c in hintChildren(t, false))
                        c
                    else ...[
                      Expanded(child: panelTitle(planPanelName(panel), '')),
                      if (panel == PlanPanel.furniture && justFurnished) ...[
                        Btn(
                            key: const Key('furnish-other'),
                            label: tr3('换一种', 'Басқаша', 'Иначе',
                                'Another way', ky: 'Башкача', uz: 'Boshqacha'),
                            icon: YIcons.refresh,
                            onPressed: furnishAnotherWay),
                        const SizedBox(width: 8),
                        Btn(
                            key: const Key('furnish-done'),
                            label: tr3('好了', 'Дайын', 'Готово', 'Done',
                                ky: 'Даяр', uz: 'Tayyor'),
                            primary: true,
                            onPressed: closePlanPanel),
                        const SizedBox(width: 12),
                      ] else if (panel == PlanPanel.furniture)
                        utilityButton(),
                      if (panel != PlanPanel.furniture || !justFurnished)
                        IconButton(
                          key: const Key('plan-panel-close'),
                          tooltip: tr3('关闭', 'Жабу', 'Закрыть', 'Close',
                              ky: 'Жабуу', uz: 'Yopish'),
                          onPressed: closePlanPanel,
                          icon: const Icon(YIcons.close, size: 20)),
                    ],
                  ])),
              for (final (i, row) in rows.indexed)
                Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8, right: 12),
                    child: row),
            ]));
  }

  Widget _choice(String key, String label, bool on, VoidCallback pick,
          {IconData? icon}) =>
      Btn(
          key: ValueKey(key),
          label: label,
          icon: icon,
          selected: on,
          onPressed: () {
            Haptic.tick();
            pick();
          });

  /// A kind of room is put on the plan at its usual size, to be slid into
  /// place; under them the other ways to get a room.
  List<Widget> roomChoices() {
    final stamp = stamping && !stampStair;
    // Splitting, drawing and stairs want the plan, not more choices.
    if (!browse && !stamp) return const [];
    void take(String key) => update(() {
          resetInteraction();
          toolBody(key);
        });
    return [
      fadeRow([
        for (final type in RoomType.values)
          _choice('room-kind-${type.name}', roomTypeName(type),
              stamp && brush == type, () => stampRoom(type)),
      ]),
      if (!stamp)
        fadeRow([
          _choice(
              'add-stair',
              tr3('楼梯', 'Баспалдақ', 'Лестница', 'Stairs',
                  ky: 'Тепкич', uz: 'Zinapoya'),
              false,
              startStairStamp,
              icon: YIcons.stairs),
          _choice('add-split', toolLabel('拉线分房'), false, () => take('split'),
              icon: YIcons.split),
          _choice('add-box', toolLabel('拖动划房'), false, () => take('box'),
              icon: YIcons.room),
          _choice(
              'add-room-size',
              tr3('按尺寸', 'Өлшеммен', 'По размерам', 'By size',
                  ky: 'Өлчөмү боюнча', uz: 'Oʻlcham boʻyicha'),
              false,
              addRoomBySize,
              icon: YIcons.expand),
        ]),
    ];
  }

  /// Takes up a [type] room of the usual clear size, or gives the one in
  /// hand another use where it lies.
  void stampRoom(RoomType type) {
    final (w, d) = HouseEditorState.roomSizes[type]!;
    final fp = history.present.footprint;
    final size = (
      w: math.min((w * 1000).round() + stampWalls, fp.width),
      d: math.min((d * 1000).round() + stampWalls, fp.depth)
    );
    final at = stamping && !stampStair ? spatialStart : null;
    if (at == null) return startStamp(type, size.w, size.d, 'bl');
    update(() {
      brush = type;
      roomStamp = size;
      setStamp(at.dx, at.dy);
    });
  }

  List<Widget> wallChoices() => [
        fadeRow([
          _choice(
              'add-wall',
              tr3('画墙', 'Сызу', 'Рисовать', 'Draw', ky: 'Чийүү', uz: 'Chizish'),
              tool == EditorTool.drawWall,
              () => update(() {
                    resetInteraction();
                    startWallDrawing();
                  })),
          _choice(
              'add-selectWall',
              tr3('改墙', 'Өзгерту', 'Изменить', 'Change',
                  ky: 'Өзгөртүү', uz: 'Oʻzgartirish'),
              tool == EditorTool.selectWall || tool == EditorTool.editWall,
              () => update(() {
                    resetInteraction();
                    toolBody('selectWall');
                  })),
          _choice('add-resize', toolLabel('房屋尺寸'), tool == EditorTool.resize,
              () => update(() {
                    resetInteraction();
                    toolBody('resize');
                  })),
          _choice(
              'add-trace', traceTitle, tool == EditorTool.trace, chooseTrace),
        ]),
        // The whole house's shape, where people look for it: beside its
        // size, not deep in the size dialog.
        fadeRow([
          _choice(
              'add-cut',
              tr3('切角', 'Бұрышты кесу', 'Срезать угол', 'Cut a corner',
                  ky: 'Бурчту кесүү', uz: 'Burchakni kesish'),
              false, () {
            resetInteraction();
            cutCornerDialog();
          }, icon: YIcons.crop),
          _choice(
              'add-flip',
              tr3('翻转', 'Аудару', 'Отразить', 'Mirror',
                  ky: 'Чагылдыруу', uz: 'Aks ettirish'),
              false,
              flipHouse,
              icon: YIcons.flip),
        ]),
      ];

  /// Mirrors the whole house, left to right or top to bottom.
  Future<void> flipHouse() async {
    resetInteraction();
    final direction = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  contentPadding: tilePad,
                  key: const Key('flip-horizontal'),
                  leading: const Icon(YIcons.flip),
                  title: Text(tr3('左右翻转', 'Оңнан солға', 'Слева направо',
                      'Left to right',
                      ky: 'Солдон оңго', uz: 'Chapdan oʻngga')),
                  onTap: () => Navigator.pop(context, 'horizontal')),
              ListTile(
                  contentPadding: tilePad,
                  key: const Key('flip-vertical'),
                  leading: const RotatedBox(
                      quarterTurns: 1, child: Icon(YIcons.flip)),
                  title: Text(tr3('上下翻转', 'Жоғарыдан төменге',
                      'Сверху вниз', 'Top to bottom',
                      ky: 'Үстүдөн ылдый', uz: 'Tepadan pastga')),
                  onTap: () => Navigator.pop(context, 'vertical')),
            ])));
    if (direction == null || !mounted) return;
    if (action('MirrorPlan', {'direction': direction}) is Applied) {
      notify(
          tr3('房子翻转了', 'Үй аударылды', 'Дом отражён', 'The house is mirrored',
              ky: 'Үй чагылдырылды', uz: 'Uy aks ettirildi'),
          undo: undo);
    }
  }

  String capital(String s) => s[0].toUpperCase() + s.substring(1);

  List<Widget> openingChoices() => [
        fadeRow([
          for (final (kind, icon) in const [
            (OpeningKind.door, YIcons.door),
            (OpeningKind.window, YIcons.window),
            (OpeningKind.sliding, YIcons.flip),
          ])
            _choice(
                'quick-${kind.name}',
                capital(openingNames[kind]!),
                tool == EditorTool.placeOpening && placingOpening == kind,
                () => update(() {
                      resetInteraction();
                      lastOpening = kind;
                      startOpening(kind);
                    }),
                icon: icon),
        ]),
      ];

  List<Widget> showChoices() => [
        if (browse) ...[
          fadeRow([
            for (final (label, on, set) in layerToggles())
              PillToggle(label: label, selected: on, onChanged: set),
          ]),
          fadeRow([
            _choice('add-measure', measureLabel, false,
                () => toggleMeasure(true),
                icon: YIcons.ruler),
            _choice(
                'plan-fit',
                tr3('看全图', 'Толық көру', 'Весь план', 'Whole plan',
                    ky: 'Толук көрүү', uz: 'Toʻliq koʻrish'),
                false,
                () => canvasTransform.value = Matrix4.identity(),
                icon: YIcons.fit),
          ]),
          legend(),
        ],
      ];

  /// The furniture to choose from, as the sheet rises with it.
  Widget? planPanelBody(PlanPanel? panel) {
    if (panel != PlanPanel.furniture || !browse) return null;
    return Padding(
        key: const ValueKey('dock-furniture'),
        padding: const EdgeInsets.fromLTRB(20, 0, 16, 16),
        child: furniturePalette((kind) {
          Haptic.tick();
          update(() => dockDetent = DockDetent.small);
          resetInteraction();
          startFurniture(kind);
        },
            title: roomsToFurnish.isEmpty || justFurnished
                ? const SizedBox.shrink()
                : FilledButton.icon(
                    key: const Key('furnish'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(double.infinity, 46)),
                    onPressed: () => askAndFurnish(roomsToFurnish),
                    icon: const Icon(YIcons.ai, size: 20),
                    label: Text(tr3('一键布置', 'Бірден жиһаздау',
                        'Расставить мебель', 'Furnish for me',
                        ky: 'Дароо жайгаштыруу', uz: 'Birdan jihozlash')))));
  }

  /// The room the panel was opened from; from the bar, every room of the
  /// floor with nothing in it yet.
  List<String> get roomsToFurnish {
    if (furnishRoomId case final id?) return [id];
    bool bare(Room room) {
      final clear = base.roomsById[room.id]?.clearRects ?? const [];
      return !floorFurniture.any((f) => clear
          .any((r) => r.contains(f.x + f.width / 2, f.y + f.depth / 2)));
    }

    return [
      for (final r in floor.rooms)
        if (r.type != RoomType.custom && bare(r)) r.id
    ];
  }

  bool get justFurnished =>
      furnished != null &&
      identical(furnished!.all, history.present.extras.furniture);

  /// Furnishes [rooms]; when one already has furniture, asks first whether
  /// to replace it or only add what is missing.
  Future<void> askAndFurnish(List<String> rooms) async {
    final furnished = rooms.any(
        (id) => furnitureInRoom(history.present, floor.id, id).isNotEmpty);
    var replace = false;
    if (furnished) {
      final choice = await showMotionSheet<bool>(
          context: context,
          builder: (context) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                    contentPadding: tilePad,
                    key: const Key('furnish-replace'),
                    leading: const Icon(YIcons.refresh),
                    title: Text(tr3('换掉', 'Ауыстыру', 'Заменить', 'Replace',
                        ky: 'Алмаштыруу', uz: 'Almashtirish')),
                    onTap: () => Navigator.pop(context, true)),
                ListTile(
                    contentPadding: tilePad,
                    key: const Key('furnish-fill'),
                    leading: const Icon(YIcons.add),
                    title: Text(tr3('只补缺的', 'Жетіспейтінін ғана қосу',
                        'Только недостающее', 'Only add what is missing',
                        ky: 'Жетишпегенин гана кошуу',
                        uz: 'Faqat yetishmaganini qoʻshish')),
                    onTap: () => Navigator.pop(context, false)),
              ])));
      if (choice == null || !mounted) return;
      replace = choice;
    }
    furnishRooms(rooms, 0, replace: replace);
  }

  /// Furnishes [rooms] in one step; the sheet goes down so they show.
  bool furnishRooms(List<String> rooms, int variant, {bool replace = false}) {
    final done = action('FurnishRooms', {
      'floorId': floor.id,
      'roomIds': rooms,
      'variant': variant,
      if (replace) 'replace': true
    });
    if (done is! Applied) return false;
    Haptic.snap();
    update(() {
      showFurniture = true;
      dockDetent = DockDetent.small;
      furnished = (
        rooms: rooms,
        variant: variant,
        replace: replace,
        all: history.present.extras.furniture
      );
    });
    return true;
  }

  /// The next layout in place of the last, still one step to undo.
  void furnishAnotherWay() {
    final last = furnished!;
    editor.undo();
    furnishRooms(last.rooms, last.variant + 1, replace: last.replace);
  }
}
