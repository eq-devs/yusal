part of '../page.dart';

/// The phone layout: the drawing fills the page; a frosted bar on top
/// (back, name and floor, history, more) and one at the bottom (plan or
/// 3D, the one "add" button, the assistant) float over it. Everything
/// else is one tap away on a sheet, and the other pages open over the
/// drawing with a way back.
extension _PhoneLayout on _HouseEditorState {
  /// Two rows: "add room" and the assistant, then the common tools.
  static const bottomBar = 128.0;

  /// Taller with large text, so the name and the floor both fit; and
  /// with the view switch under them on the pages it moves between.
  double get topBar =>
      math.max(56, MediaQuery.textScalerOf(context).scale(40) + 8) +
      (switchTab ? _PhoneLayout.switchRow : 0);

  /// The space under the floating tools.
  static const dockGap = 8.0;

  /// Either side of what floats over the drawing.
  static const sideGap = 16.0;

  /// Inside the bar of tools, all round; its corners are its buttons'
  /// drawn that much further out.
  static const barPad = 8.0;
  static const barRadius = 28.0;

  /// How far the 3D view reaches up behind the top bar.
  static const sceneRise = 160.0;

  /// The view switch and the space under it.
  static const switchRow = 54.0;

  /// The pages the view switch moves between: plan, 3D (and walking
  /// inside it) and the cost.
  bool get switchTab => mainTab || tab == 'cost' && costPageTitle == null;

  /// The drawing and its two views; any other page opens over them.
  bool get mainTab => tab == 'plan' || tab == 'ext' || tab == 'walk';
  bool get phonePage => phone && !mainTab;

  Widget phoneBody() {
    final main = mainTab;
    final card = tab == 'plan' ? selectionCard() : null;
    final up = safeInsets.top;
    final down = safeInsets.bottom;
    // A new selection takes the sheet over; when it is let go, the sheet
    // is back at its bar, not where the tools were left.
    if (card != null) {
      dockDetent = DockDetent.small;
      dockPage = 'add';
    }
    // Walking inside takes the whole screen: the room, a way out at the
    // top, and its own controls; no bars.
    if (tab == 'walk') {
      final t = Tokens.of(context);
      return Stack(children: [
        Positioned.fill(child: tabBody(false)),
        PositionedDirectional(
            // As far in from the picture's edges as the bar is from the
            // screen's.
            top: 8 + _PhoneLayout.sideGap,
            end: 8 + _PhoneLayout.sideGap,
            child: Material(
                color: t.panel.withValues(alpha: 0.96),
                elevation: 2,
                shadowColor: Colors.black.withValues(alpha: 0.12),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                    key: const Key('walk-close'),
                    tooltip: tr3('回到外面', 'Сыртқа шығу', 'Выйти наружу',
                        'Back outside',
                        ky: 'Сыртка чыгуу', uz: 'Tashqariga chiqish'),
                    onPressed: () => showTab('ext'),
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: const Icon(YIcons.close, size: 22)))),
      ]);
    }
    return LayoutBuilder(
        builder: (context, c) => Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                  // Running under the bar at the top as well puts the house
                  // over the middle, clear of what opens at the bottom.
                  top: topBar -
                      (tab == 'ext' && !costView ? _PhoneLayout.sceneRise : 0),
                  // The drawing runs to the floating tools, not to the
                  // gap under them; the house in 3D runs under everything.
                  bottom: tab == 'ext' && !costView
                      ? -down
                      : main
                          ? phoneBar - _PhoneLayout.dockGap
                          : 0,
                  child: tab == 'plan' ? phonePlan() : tabBody(false)),
              Positioned(
                  top: -up,
                  left: 0,
                  right: 0,
                  height: topBar + up,
                  child: phoneTopBar()),
              if (main)
                Positioned(
                    left: 0,
                    right: 0,
                    bottom: -down,
                    child: phoneDock(card, c.maxHeight - topBar + down)),
            ]));
  }

  /// The one sheet at the bottom of the drawing. It stays: its bar (plan or
  /// 3D, add, the assistant) rises to show the tools, the card of the
  /// selection takes its place, and neither ever dims or blocks the plan.
  Widget phoneDock(Widget? card, double room) {
    final t = Tokens.of(context);
    final down = safeInsets.bottom;
    final parts = card is DockParts ? card : null;
    final selected = parts != null;
    final detent = selected
        ? (panelCollapsed
            ? DockDetent.small
            : panelFull
                ? DockDetent.large
                : DockDetent.medium)
        : dockDetent;
    final hint = tab == 'plan' && !selected ? phoneHint() : null;
    final panel = scenePanelOpen();
    // The assistant has a place of its own beside the bar; once the
    // sheet rises it takes the whole width and the assistant rides on it.
    final raised = detent != DockDetent.small;
    // What rides on top of the sheet, as a map's buttons ride on its
    // sheet: over the plan undo and redo, and with nothing selected what
    // the tool in hand wants next. Out of the way at the top stop; the 3D
    // views have their own buttons there.
    final Widget? above = tab == 'ext' && !costView
        ? Padding(
            padding: const EdgeInsets.fromLTRB(
                _PhoneLayout.sideGap, 0, _PhoneLayout.sideGap, 12),
            child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: sceneFit()))
        : detent == DockDetent.large || tab != 'plan'
        ? null
        : Padding(
            // The upright pill stands on the assistant's centre line.
            padding: const EdgeInsets.fromLTRB(
                _PhoneLayout.sideGap, 0, _PhoneLayout.sideGap + 4, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                  child: hint ??
                      // Nothing in hand: the house in 3D stands in the
                      // corner, one tap from the 3D view.
                      (selected || !browse
                          ? const SizedBox.shrink()
                          : Align(
                              alignment: Alignment.bottomLeft,
                              child: ScenePeek(
                                  key: const Key('plan-3d-peek'),
                                  doc: history.present,
                                  derived: derived,
                                  roomName: displayRoomName,
                                  settings: sceneSettings.copyWith(
                                      dark: t.dark),
                                  label: tr3('看 3D', '3D көру',
                                      'Смотреть в 3D', 'See it in 3D',
                                      ky: '3D көрүү', uz: '3D koʻrish'),
                                  onTap: () => showTab('ext'))))),
              const SizedBox(width: 12),
              // Under the thumb, one over the other: back and forward
              // through the changes.
              Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // With the sheet up one is choosing, not changing:
                    // the assistant rides here and undo waits below.
                    if (raised)
                      const VoiceSlot(size: 52, beside: true)
                    else
                      undoRedo(),
                  ]),
            ]));
    // One sheet: with something selected it holds that thing's card in
    // place of the tools, which are back when it is let go.
    final sheet = DockSheet(
            // The furniture page starts at its top even when the tools were
            // scrolled down to reach it.
            contentKey: selected
                ? 'sel:$selectionIdentity'
                : panel != null
                    ? scenePanelKey
                    : 'bar:$tab:${tab == 'plan' ? dockPage : ''}',
            gripKey: Key(selected ? 'selection-grip' : 'dock-grip'),
            detent: detent,
            maxHeight: math.max(200, room),
            color: t.panel,
            gripColor: t.line,
            // The 3D view's bar opens nothing by itself, so it has no grip.
            grip: tab == 'plan' || panel != null || selected,
            reduceMotion: Motion.reduced(context),
            onDetent: (d) => update(() {
                  if (selected) {
                    panelCollapsed = d == DockDetent.small;
                    panelFull = d == DockDetent.large;
                  } else {
                    dockDetent = d;
                    if (d == DockDetent.small) dockPage = 'add';
                  }
                }),
            onDismiss: panel == null ? null : closeScenePanel,
            header: selected ? parts.header : panel ?? phoneToolbar(),
            body: selected
                ? parts.body
                : tab == 'plan'
                    ? addPanel()
                    : null);
    return Column(
        key: barsKey,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (Motion.reduced(context))
            above ?? const SizedBox.shrink()
          else
            // The card for what was just tapped slides up from the
            // toolbar and settles a touch past its place.
            AnimatedSwitcher(
                duration: Motion.enter,
                reverseDuration: Motion.fast,
                transitionBuilder: (child, a) => FadeTransition(
                    opacity: CurvedAnimation(
                        parent: a, curve: const Interval(0, 0.6)),
                    child: SlideTransition(
                        position: CurvedAnimation(
                                parent: a,
                                curve: Curves.easeOutBack,
                                reverseCurve: Curves.easeIn)
                            .drive(Tween(
                                begin: const Offset(0, 0.18),
                                end: Offset.zero)),
                        child: child)),
                child: above ?? const SizedBox.shrink()),
          // The tools float over the drawing, a card of their own with
          // the page showing around it; a selection's card rises in it.
          Padding(
              padding: EdgeInsets.fromLTRB(
                  _PhoneLayout.sideGap,
                  0,
                  _PhoneLayout.sideGap,
                  down + _PhoneLayout.dockGap),
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                        child: DecoratedBox(
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                    _PhoneLayout.barRadius),
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black.withValues(
                                          alpha: t.dark ? 0.32 : 0.12),
                                      blurRadius: 18,
                                      offset: const Offset(0, 4))
                                ]),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                    _PhoneLayout.barRadius),
                                child: sheet))),
                    // On the tools' centre line, a gap away when it shows.
                    if (!raised)
                      ValueListenableBuilder<int>(
                          valueListenable: VoiceSlot.revision,
                          builder: (context, _, slot) => Padding(
                              padding: EdgeInsetsDirectional.only(
                                  start: VoiceSlot.wanted() ? 12 : 0),
                              child: slot),
                          child: const SizedBox(
                              height: 64,
                              child: Center(
                                  widthFactor: 1,
                                  child: VoiceSlot(size: 52, beside: true)))),
                  ])),
        ]);
  }

  /// The plan with nothing around it: no frame, no zoom buttons, no rows.
  Widget phonePlan() {
    return Stack(key: planSheetKey, clipBehavior: Clip.none, children: [
      Positioned.fill(child: planCanvas()),
      if (inkTrailMark() case final ink?) ink,
      if (roomImpactMark() case final impact?) impact,
      if (snapPulseMark() case final pulse?) pulse,
      // A live status takes the line while it has something to say.
      if (liveStatus == null)
        Positioned(top: 8, left: 12, right: 12, child: planStateRow()),
      Positioned(top: 12, left: 12, right: 12, child: statusChip()),
      if (wallMenuCard() case final menu?) menu,
      if (loupe() case final l?) l,
    ]);
  }

  Widget frostedBar({required Widget child, required bool top}) {
    final t = Tokens.of(context);
    // Flat: the bar is the page's own colour, solid.
    return DecoratedBox(
        decoration: BoxDecoration(color: t.bg), child: child);
  }

  String get _undoTip => '撤销'.trKey('Болдырмау', 'Отменить', 'Undo', 'Артка кайтаруу', 'Bekor qilish');
  String get _redoTip => '重做'.trKey('Қайталау', 'Повторить', 'Redo', 'Кайра аткаруу', 'Qaytarish');

  /// Undo over redo in one upright pill, each a full touch target.
  Widget undoRedo() {
    final t = Tokens.of(context);
    Widget button(Key key, String tip, IconData data, VoidCallback? onTap) =>
        IconButton(
            key: key,
            tooltip: tip,
            onPressed: onTap,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            padding: EdgeInsets.zero,
            icon: Icon(data, size: 22));
    return Material(
        color: t.panel.withValues(alpha: 0.96),
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          button(const Key('phone-undo'), _undoTip, YIcons.undo,
              history.canUndo ? undo : null),
          SizedBox(width: 24, child: Divider(height: 1, color: t.line)),
          button(const Key('phone-redo'), _redoTip, YIcons.redo,
              history.canRedo ? redo : null),
        ]));
  }

  Widget phoneTopBar() {
    final t = Tokens.of(context);
    final doc = history.present;
    final labels = {for (final (key, label) in editorTabs) key: label};
    Widget icon(String tip, IconData data, VoidCallback? onTap, {Key? key}) =>
        IconButton(
        key: key,
        tooltip: tip,
        onPressed: onTap,
        visualDensity: VisualDensity.compact,
        // 36 wide, 44 tall: room for the view switch beside them.
        constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
        padding: EdgeInsets.zero,
        icon: Icon(data, size: 21));
    final title = mainTab
        ? Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: renameProject,
                    // The pencil says the name can be changed here.
                    child: Tooltip(
                        message: tr3('改名', 'Атын өзгерту', 'Переименовать',
                            'Rename',
                            ky: 'Атын өзгөртүү', uz: 'Nomini oʻzgartirish'),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                              child: Text(doc.meta.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 16,
                                      height: 1.25,
                                      fontWeight: FontWeight.w700,
                                      color: t.ink))),
                          const SizedBox(width: 4),
                          Icon(YIcons.edit, size: 14, color: t.muted),
                        ]))),
                const SizedBox(height: 2),
                LayoutBuilder(builder: (context, c) {
                // Narrow, the floor keeps the line; the save state
                // waits for room.
                final roomy = c.maxWidth >= 120;
                return Row(children: [
                  // The floor being drawn; a tap lists the floors. It
                  // gives way to the view switch on a narrow phone.
                  Flexible(
                      child: Material(
                      color: softFill(t),
                      shape: const StadiumBorder(),
                      child: InkWell(
                          key: const Key('floor-pill'),
                          customBorder: const StadiumBorder(),
                          onTap: floorOptions,
                          child: Padding(
                              padding: const EdgeInsets.fromLTRB(9, 2, 4, 2),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                        child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                            maxWidth: 110),
                                        child: Text(
                                            displayFloorName(floor.name),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: t.ink)))),
                                    Icon(YIcons.chevronDown,
                                        size: 16, color: t.muted)
                                  ]))))),
                  if (roomy) ...[
                  const SizedBox(width: 8),
                  Flexible(
                      child: DefaultTextStyle.merge(
                          style: TextStyle(color: t.muted),
                          child: IconTheme.merge(
                              data: IconThemeData(color: t.muted),
                              child: saveIndicator()))),
                  ],
                ]);
                }),
              ])
        : Text(
            costPageTitle ??
                (tab == 'cost' ? doc.meta.name : labels[tab] ?? ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700, color: t.ink));
    return frostedBar(
        top: true,
        child: Padding(
            padding: EdgeInsets.only(right: 4, top: safeInsets.top),
            child: Column(children: [
              Expanded(
                  child: Row(children: [
              BackButton(
                  color: t.ink,
                  style: IconButton.styleFrom(
                      minimumSize: const Size(40, 44),
                      padding: EdgeInsets.zero)),
              Expanded(child: title),
              // Over the plan undo and redo sit above the sheet, under the
              // thumb; every other page keeps them here, but for the lists
              // over the cost, which need the room for their name.
              if (tab != 'plan' && costPageTitle == null) ...[
                icon(_undoTip, YIcons.undo, history.canUndo ? undo : null),
                icon(_redoTip, YIcons.redo, history.canRedo ? redo : null),
              ],
              // How the plan is shown, beside the rest of what can be done
              // to it.
              if (tab == 'plan')
                IconButton(
                    key: const Key('plan-layers'),
                    tooltip: tr3('图层', 'Қабаттар', 'Слои', 'Layers',
                        ky: 'Катмарлар', uz: 'Qatlamlar'),
                    onPressed: layersSheet,
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    padding: EdgeInsets.zero,
                    icon: const Icon(YIcons.layers, size: 22)),
              // The list goes to whoever does the buying.
              if (tab == 'cost' && costOpen == 'list')
                IconButton(
                    key: const Key('shopping-share'),
                    tooltip: tr3('导出', 'Экспорттау', 'Экспорт', 'Export',
                        ky: 'Экспорттоо', uz: 'Eksport'),
                    onPressed: () => shareMaterials(materialList(
                        history.present, derived,
                        estimate: estimate)),
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    padding: EdgeInsets.zero,
                    icon: const Icon(YIcons.share, size: 21)),
              if (switchTab)
                IconButton(
                    key: const Key('editor-send'),
                    tooltip: tr3('发出去', 'Жіберу', 'Отправить', 'Send out',
                        ky: 'Жөнөтүү', uz: 'Yuborish'),
                    onPressed: exportOptions,
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    padding: EdgeInsets.zero,
                    icon: const Icon(YIcons.share, size: 21)),
              IconButton(
                  key: const Key('editor-more'),
                  tooltip: '更多操作'.trKey('Басқа әрекеттер', 'Другие действия', 'More actions', 'Дагы аракеттер', 'Boshqa amallar'),
                  onPressed: phoneMore,
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  padding: EdgeInsets.zero,
                  // Upright, as the last thing in a bar.
                  icon: const RotatedBox(
                      quarterTurns: 1, child: Icon(YIcons.more, size: 22))),
            ])),
              // Plan, 3D and the cost: one switch at the top, where the
              // eye starts, the same on each of them.
              if (switchTab)
                Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 8, 8),
                    child: viewSwitch()),
            ])));
  }

  /// Plan, 3D, the cost: what the app is for, so the switch is the
  /// widest thing at the top, named, one thumb sliding between them. The
  /// cost segment says the amount; walking inside is a button in 3D.
  Widget viewSwitch() {
    final t = Tokens.of(context);
    final flat = tab == 'plan';
    // The house priced part by part belongs to the cost, though it is
    // drawn by the 3D view.
    final priced = tab == 'ext' && costView;
    Widget segment(String key, String label, String tip, bool on, String to,
            IconData icon, double width, {VoidCallback? go}) =>
        Semantics(
            button: true,
            selected: on,
            label: tip,
            excludeSemantics: true,
            child: Material(
                color: Colors.transparent,
                child: InkWell(
                    key: ValueKey(key),
                    customBorder: const StadiumBorder(),
                    onTap: on ? null : go ?? () => showTab(to),
                    child: Tooltip(
                        message: tip,
                        excludeFromSemantics: true,
                        child: SizedBox(
                            width: width,
                            height: 44,
                            child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(icon,
                                      size: 20,
                                      color: on ? t.ink : t.muted),
                                  const SizedBox(width: 6),
                                  Flexible(
                                      child: Text(label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textScaler:
                                              MediaQuery.textScalerOf(context)
                                                  .clamp(maxScaleFactor: 1.2),
                                          style: TextStyle(
                                              fontSize: 14,
                                              height: 1.2,
                                              color: on ? t.ink : t.muted,
                                              fontWeight: on
                                                  ? FontWeight.w700
                                                  : FontWeight.w500))),
                                ]))))));
    return Material(
        color: softFill(t),
        shape: const StadiumBorder(),
        child: Padding(
            padding: const EdgeInsets.all(2),
            child: LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth / 3;
              final plan = tr3('平面', 'Жоспар', 'План', 'Plan',
                  ky: 'План', uz: 'Reja');
              final cost = tr3('造价', 'Құны', 'Стоимость', 'Cost',
                  ky: 'Наркы', uz: 'Narxi');
              return ThumbRow(
                  selected: flat
                      ? 0
                      : priced
                          ? 2
                          : tab == 'ext' || tab == 'walk'
                          ? 1
                          : tab == 'cost'
                              ? 2
                              : -1,
                  color: t.panel,
                  radius: 999,
                  shadow:
                      Colors.black.withValues(alpha: t.dark ? 0.3 : 0.08),
                  children: [
                    segment('quick-2d', plan, plan, flat, 'plan',
                        YIcons.plan, w),
                    segment('quick-3d', '3D', '3D', tab == 'ext' && !priced,
                        'ext', YIcons.cube, w,
                        go: priced ? leaveCostView : null),
                    segment(
                        'quick-cost',
                        costChipText.isEmpty ? cost : costChipText,
                        cost,
                        tab == 'cost',
                        'cost',
                        YIcons.tag,
                        w,
                        // From a part, back to the whole estimate.
                        go: priced ? backFromCost : null),
                  ]);
            })));
  }

  /// The bar under the drawing, the same on the plan and in 3D: "add a
  /// room" (the main way a house is drawn) beside the assistant, and under
  /// them the other common things to put in, with everything else behind
  /// "more".
  /// A floor with nothing drawn asks for its first room in a button of
  /// its own; after that a room is one tool among the others.
  bool get emptyFloor => floor.rooms.isEmpty;

  /// Room the bar keeps at the bottom of the screen: the view switch, one
  /// row of tools, and on an empty floor the first-room button between.
  double get phoneBar =>
      (emptyFloor ? _PhoneLayout.bottomBar : 74) + _PhoneLayout.dockGap;

  /// One tool of the bar: what it is over what it is called, a finger
  /// wide and tall.
  Widget dockButton(String key, IconData icon, String label, bool on,
      VoidCallback onTap,
      {bool accent = false}) {
    final t = Tokens.of(context);
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
            _PhoneLayout.barRadius - _PhoneLayout.barPad));
    final ink = on ? t.panel : t.ink;
    return Expanded(
        child: Semantics(
            button: true,
            selected: on,
            child: Material(
                color: on ? t.ink : Colors.transparent,
                shape: shape,
                child: InkWell(
                    key: ValueKey(key),
                    customBorder: shape,
                    onTap: onTap,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(icon,
                                  size: 22,
                                  color: accent && !on ? t.accent : ink),
                              const SizedBox(height: 4),
                              // A long word is drawn smaller, not cut.
                              Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 2),
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(label,
                                          textScaler: MediaQuery.textScalerOf(
                                                  context)
                                              .clamp(maxScaleFactor: 1.2),
                                          style: TextStyle(
                                              fontSize: 12,
                                              height: 1.2,
                                              fontWeight: FontWeight.w600,
                                              color: ink)))),
                            ]))))));
  }

  Widget phoneToolbar() {
    final t = Tokens.of(context);
    final flat = tab == 'plan';
    // From 3D a tool takes the plan back first; a selection is let go,
    // so the tool acts on the plan, not on what was picked.
    void pick(String key) {
      if (!flat) showTab('plan');
      // One tool at a time: what was in hand (a door, a stamp) is put down.
      update(() {
        resetInteraction();
        roomStamp = null;
        stampStair = false;
      });
      dockChoice('tool:$key');
    }

    final open = flat && dockDetent != DockDetent.small && dockPage == 'add';
    Widget quick(String key, IconData icon, String label, bool on,
            VoidCallback onTap, {bool accent = false}) =>
        dockButton(key, icon, label, on, onTap, accent: accent);
    final stamp = flat && stamping && !stampStair;
    if (tab == 'ext') return sceneBar();
    return Padding(
        // The grip is the space above.
        padding: const EdgeInsets.fromLTRB(
            _PhoneLayout.barPad, 0, _PhoneLayout.barPad, _PhoneLayout.barPad),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (emptyFloor) ...[
            Row(children: [
              Expanded(
                  // Nothing drawn yet: the first room is the one thing
                  // to do, so it alone is large.
                  child: FilledButton.icon(
                      key: const Key('plan-add-room'),
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          backgroundColor: stamp ? t.ink : null,
                          foregroundColor: stamp ? t.panel : null,
                          padding: const EdgeInsets.symmetric(horizontal: 16)),
                      onPressed: () => pick('room'),
                      icon: const Icon(YIcons.houseAdd, size: 20),
                      label: Text(
                          tr3('加房间', 'Бөлме қосу', 'Добавить комнату',
                              'Add a room',
                              ky: 'Бөлмө кошуу', uz: 'Xona qoʻshish'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis))),
            ]),
            const SizedBox(height: 4),
          ],
          Row(children: [
            // With rooms drawn, another room is a tool like the rest:
            // first in the row and in the accent, not a bar of its own.
            if (!emptyFloor)
              quick(
                  'plan-add-room',
                  YIcons.houseAdd,
                  tr3('房间', 'Бөлме', 'Комната', 'Room',
                      ky: 'Бөлмө', uz: 'Xona'),
                  stamp,
                  () => pick('room'),
                  accent: true),
            quick(
                'quick-door',
                YIcons.door,
                tr3('门', 'Есік', 'Дверь', 'Door', ky: 'Эшик', uz: 'Eshik'),
                flat &&
                    tool == EditorTool.placeOpening &&
                    placingOpening == OpeningKind.door,
                () => pick('door')),
            quick(
                'quick-window',
                YIcons.window,
                tr3('窗', 'Терезе', 'Окно', 'Window', ky: 'Терезе', uz: 'Deraza'),
                flat &&
                    tool == EditorTool.placeOpening &&
                    placingOpening == OpeningKind.window,
                () => pick('window')),
            quick(
                'quick-furniture',
                YIcons.chair,
                tr3('家具', 'Жиһаз', 'Мебель', 'Furniture', ky: 'Эмерек', uz: 'Mebel'),
                flat &&
                    (tool == EditorTool.placeFurniture ||
                        (dockPage == 'furniture' &&
                            dockDetent != DockDetent.small)),
                () => pick('furniture')),
            // Every other tool: drawing walls, splitting, measuring, …
            quick(
                'plan-add',
                YIcons.more,
                tr3('更多', 'Тағы', 'Ещё', 'More', ky: 'Дагы', uz: 'Yana'),
                open, () {
              if (!flat) showTab('plan');
              update(() {
                resetInteraction();
                roomStamp = null;
                stampStair = false;
              });
              moreTools();
            }),
          ]),
        ]));
  }

  /// What the tool in hand wants next, with its own buttons; while just
  /// looking, only what the checks found and what the house would cost.
  Widget? phoneHint() {
    final t = Tokens.of(context);
    final coach = !view3d && coachText != null && placementHint == null;
    final idle = browse && !coach && placementHint == null;
    // What the checks found is the house's state: it sits over the plan
    // with the layers, not among the tools; the cost is in the view switch.
    var children = [
      for (final c in hintChildren(t, coach))
        if (!_stateKeys.contains(c.key) && c.key != const Key('plan-cost')) c
    ];
    if (idle) children = [for (final c in children) if (c is! Expanded) c];
    if (children.isEmpty) return null;
    // A first-time hint takes its own line; the issue and cost chips go
    // under it, where they never push it off a small screen.
    if (coach) {
      final cut = children.indexWhere((c) => c is Expanded) + 1;
      final chips = children.sublist(cut);
      return Align(
          alignment: Alignment.bottomLeft,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Material(
                    color: t.panel.withValues(alpha: 0.96),
                    elevation: 2,
                    shadowColor: Colors.black.withValues(alpha: 0.12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18)),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                        child: Row(children: children.sublist(0, cut)))),
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Material(
                      color: t.panel.withValues(alpha: 0.96),
                      elevation: 2,
                      shadowColor: Colors.black.withValues(alpha: 0.12),
                      shape: const StadiumBorder(),
                      child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: chips)))),
                ],
              ]));
    }
    return Align(
        alignment: Alignment.bottomLeft,
        child: Material(
            color: t.panel.withValues(alpha: 0.96),
            elevation: 2,
            shadowColor: Colors.black.withValues(alpha: 0.12),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18)),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Row(children: children)))));
  }

  static final _stateKeys = <Key?>{const Key('plan-issues')};

  /// Over the plan, under the bar, at the right: how the house stands
  /// (its open issues; the cost is in the view switch), there whatever
  /// tool is in hand. Layers are
  /// in the bar beside "more".
  Widget planStateRow() {
    final t = Tokens.of(context);
    final chips = [
      for (final c in hintChildren(t, false, always: true))
        if (_stateKeys.contains(c.key)) c
    ];
    return Align(
          alignment: AlignmentDirectional.topEnd,
          // Two long ones in a long language scroll.
          child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              clipBehavior: Clip.none,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final (i, chip) in chips.indexed)
                  Padding(
                      padding:
                          EdgeInsetsDirectional.only(start: i == 0 ? 0 : 8),
                      child: Material(
                          color: t.panel.withValues(alpha: 0.96),
                          elevation: 2,
                          shadowColor: Colors.black.withValues(alpha: 0.12),
                          shape: const StadiumBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: SizedBox(height: 44, child: chip))),
              ])));
  }

  /// What the plan shows, the ruler, and the key to the drawing.
  Future<void> layersSheet() async {
    final t = Tokens.of(context);
    final choice = await showMotionSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(
            builder: (context, refresh) => SafeArea(
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                      sheetTitle(tr3('图层', 'Қабаттар', 'Слои', 'Layers', ky: 'Катмарлар', uz: 'Qatlamlar')),
                      for (final (label, on, set) in layerToggles())
                        SwitchListTile(
                            contentPadding: tilePad,
                            title: Text(label),
                            value: on,
                            onChanged: (v) {
                              Haptic.tick();
                              set(v);
                              refresh(() {});
                            }),
                      Divider(height: 17, indent: 20, endIndent: 20, color: t.line),
                      ListTile(
                          contentPadding: tilePad,
                          leading: const Icon(YIcons.ruler),
                          title: Text(measureLabel),
                          onTap: () => Navigator.pop(context, 'measure')),
                      ListTile(
                          contentPadding: tilePad,
                          leading: const Icon(YIcons.fit),
                          title: Text(tr3('恢复画布视角', 'Көріністі қалпына келтіру', 'Сбросить вид', 'Reset view', ky: 'Көрүнүштү баштапкы абалга келтирүү', uz: 'Koʻrinishni asliga qaytarish')),
                          onTap: () => Navigator.pop(context, 'fit')),
                      Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          child: legend()),
                    ])))));
    if (!mounted) return;
    if (choice == 'measure') toggleMeasure(true);
    if (choice == 'fit') canvasTransform.value = Matrix4.identity();
  }

  Widget sheetTitle(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Text(text,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)));

  /// Everything that used to sit in the header and the page tabs, in
  /// groups: the other pages, the house, copies and files, the app.
  Future<void> phoneMore() async {
    final t = Tokens.of(context);
    final labels = {for (final (key, label) in editorTabs) key: label};
    // The cost is in the switch at the top and walking in the 3D bar.
    const pageIcons = {
      'site': YIcons.terrain,
      'qty': YIcons.list,
      'build': YIcons.calendar,
      'det': YIcons.design,
      'heat': YIcons.thermometer,
    };
    final choice = await showMotionSheet<String>(
        context: context,
        isScrollControlled: true,
        // The professional switch lists its pages in place.
        builder: (context) => StatefulBuilder(builder: (context, setSheet) {
          Widget group(String name) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Text(name,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: t.muted)));
          Widget row(String value, IconData icon, String text) => ListTile(
              key: value.startsWith('tab:')
                  ? ValueKey('tab-${value.substring(4)}')
                  : ValueKey('more-$value'),
              contentPadding: tilePad,
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: Icon(icon, size: 22),
              title: Text(text, style: const TextStyle(fontSize: 15)),
              onTap: () => Navigator.pop(context, value));
          return SafeArea(
              child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.82),
                  // Not built lazily: the last rows are as real as the first.
                  child: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                    group(tr3('页面', 'Беттер', 'Страницы', 'Pages', ky: 'Барактар', uz: 'Sahifalar')),
                    for (final key in pageIcons.keys)
                      if (listedTab(key))
                        row('tab:$key', pageIcons[key]!, labels[key]!),
                    SwitchListTile.adaptive(
                        key: const ValueKey('pro-pages'),
                        contentPadding: tilePad,
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        title: Text(proPagesLabel,
                            style: const TextStyle(fontSize: 15)),
                        subtitle: Text(proPagesHint),
                        value: proPages,
                        onChanged: (on) {
                          setProPages(on);
                          setSheet(() {});
                        }),
                    group(tr3('房屋', 'Үй', 'Дом', 'House', ky: 'Үй', uz: 'Uy')),
                    row('roof', YIcons.roof,
                        tr3('屋顶样式', 'Шатыр түрі', 'Тип крыши', 'Roof type', ky: 'Чатырдын түрү', uz: 'Tom turi')),
                    // The issue list, also opened from the hint on the plan.
                    row('checks', YIcons.contract,
                        tr3('设计检查', 'Жобаны тексеру', 'Проверка проекта', 'Design check', ky: 'Долбоорду текшерүү', uz: 'Loyihani tekshirish')),
                    row('settings', YIcons.filter,
                        tr3('设置', 'Баптаулар', 'Настройки', 'Settings', ky: 'Жөндөөлөр', uz: 'Sozlamalar')),
                    group(tr3('方案与导出', 'Нұсқалар мен экспорт', 'Варианты и экспорт', 'Options and export', ky: 'Варианттар жана экспорт', uz: 'Variantlar va eksport')),
                    row('variant', YIcons.copy,
                        tr3('复制为新方案', 'Жаңа нұсқа ретінде көшіру', 'Копировать как новый вариант', 'Copy as a new option', ky: 'Жаңы вариант катары көчүрүү', uz: 'Yangi variant sifatida nusxalash')),
                    row('compare', YIcons.swap,
                        tr3('方案对比', 'Нұсқаларды салыстыру', 'Сравнение вариантов', 'Compare options', ky: 'Варианттарды салыштыруу', uz: 'Variantlarni solishtirish')),
                    // PDF, PNG and the .house file: one row, then which.
                    row('exports', YIcons.share,
                        tr3('发出去…', 'Жіберу…', 'Отправить…', 'Send out…', ky: 'Жөнөтүү…', uz: 'Yuborish…')),
                    group(tr3('应用', 'Қолданба', 'Приложение', 'App', ky: 'Колдонмо', uz: 'Ilova')),
                    row('lang', YIcons.globe, 'Тіл / Язык / 语言 / Language'),
                    const SizedBox(height: 8),
                  ]))));
        }));
    if (choice == null || !mounted) return;
    if (choice == 'exports') return exportOptions();
    menuAction(choice);
  }

  /// Sending the house out, grouped by who it is for: drawings and the
  /// shopping list for the builders, a picture or the file for family,
  /// and the community, to hear what others think.
  Future<void> exportOptions() async {
    final t = Tokens.of(context);
    Widget group(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 2),
        child: Text(text, style: TextStyle(fontSize: 13, color: t.muted)));
    Widget row(String value, IconData icon, String text) => Builder(
        builder: (context) => ListTile(
            key: ValueKey('more-$value'),
            contentPadding: tilePad,
            leading: Icon(icon, size: 22),
            title: Text(text),
            trailing: Icon(YIcons.chevronRight, size: 18, color: t.muted),
            onTap: () => Navigator.pop(context, value)));
    final choice = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: SingleChildScrollView(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
              sheetTitle(tr3('发出去', 'Жіберу', 'Отправить', 'Send out',
                  ky: 'Жөнөтүү', uz: 'Yuborish')),
              group(tr3('给盖房的人', 'Құрылысшыларға', 'Строителям',
                  'For the builders',
                  ky: 'Куруучуларга', uz: 'Quruvchilarga')),
              row('pdf', YIcons.doc,
                  tr3('图纸 PDF', 'Сызбалар PDF', 'Чертежи в PDF', 'Drawings as PDF', ky: 'Чиймелер PDF', uz: 'Chizmalar PDF')),
              row('materials', YIcons.list,
                  tr3('材料清单', 'Материалдар тізімі', 'Список материалов',
                      'Materials list',
                      ky: 'Материалдардын тизмеси', uz: 'Materiallar roʻyxati')),
              group(tr3('给家里人', 'Отбасыға', 'Семье', 'For family',
                  ky: 'Үй-бүлөгө', uz: 'Oilaga')),
              if (tab == 'ext')
                row('image3d', YIcons.camera,
                    tr3('这个 3D 画面', 'Осы 3D көрініс', 'Этот вид в 3D',
                        'This 3D view',
                        ky: 'Бул 3D көрүнүш', uz: 'Bu 3D koʻrinish')),
              row('png', YIcons.image,
                  tr3('本层平面图 PNG', 'Қабат жоспары PNG', 'План этажа в PNG', 'This floor plan as PNG', ky: 'Кабат планы PNG', uz: 'Qavat rejasi PNG')),
              row('export', YIcons.share,
                  tr3('设计文件 .house', 'Жоба файлы .house', 'Файл проекта .house', 'Design file .house', ky: 'Долбоор файлы .house', uz: 'Loyiha fayli .house')),
              group(tr3('给大家', 'Барлығына', 'Всем', 'For everyone',
                  ky: 'Баарына', uz: 'Hammaga')),
              row('post', YIcons.people,
                  tr3('发到社区，听听意见', 'Қауымдастыққа жариялау',
                      'Показать сообществу', 'Post it and hear what others think',
                      ky: 'Коомчулукка жарыялоо', uz: 'Hamjamiyatga joylash')),
              const SizedBox(height: 8),
            ]))));
    if (choice == null || !mounted) return;
    if (choice == 'materials') {
      return shareMaterials(
          materialList(history.present, derived, estimate: estimate));
    }
    if (choice == 'pdf') return openDrawings();
    if (choice == 'image3d') return shareSceneImage();
    if (choice == 'post') {
      return pushPage<void>(
          context,
          (_) => pageFor(
              ToPublishPost(ProjectEntry(widget.entry.id, history.present))));
    }
    menuAction(choice);
  }

  /// One thing to put into the house, on the "add" sheet.
  Widget addTile(String key, IconData icon, String label,
      {bool on = false, double? width}) {
    final t = Tokens.of(context);
    return Tooltip(
        message: toolTip(label),
        child: Material(
            color: on ? t.ink : softFill(t),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            child: InkWell(
                key: ValueKey('add-$key'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => dockChoice('tool:$key'),
                child: SizedBox(
                    width: width,
                    height: 76,
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icon, size: 24, color: on ? t.panel : t.ink),
                          const SizedBox(height: 6),
                          Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              // Two lines fit the tile: "Measure
                              // distance" is not cut to "Measure dista…".
                              child: Text(toolLabel(label),
                                  maxLines: 2,
                                  // Two lines at the largest text sizes
                                  // would not fit the tile's height.
                                  textScaler: MediaQuery.textScalerOf(context)
                                      .clamp(maxScaleFactor: 1.15),
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.15,
                                      fontWeight: FontWeight.w600,
                                      color: on ? t.panel : t.ink)))
                        ])))));
  }

  /// Something picked on the sheet's tools: the sheet goes back down to
  /// its bar and the tool is in hand. Furniture first shows what to place.
  void dockChoice(String choice) {
    if (choice == 'tool:furniture') {
      Haptic.tick();
      update(() {
        dockPage = 'furniture';
        if (dockDetent == DockDetent.small) dockDetent = DockDetent.medium;
      });
      return;
    }
    update(() => dockDetent = DockDetent.small);
    applyAddChoice(choice);
  }

  /// What the sheet shows as it rises over its bar: the tools, or the
  /// furniture once furniture was picked.
  Widget addPanel() {
    final t = Tokens.of(context);
    Widget label(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: t.muted)));
    Widget grid(List<Widget Function(double)> tiles) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 20) / 3;
          return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final tile in tiles) tile(w)]);
        }));
    final tools = Column(
        key: const ValueKey('dock-tools'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Rooms, doors, windows and furniture are on the bar; stairs,
          // wanted once a floor, lead the rest.
          label(tr3('更多工具', 'Басқа құралдар', 'Другие инструменты', 'More tools', ky: 'Дагы аспаптар', uz: 'Boshqa asboblar')),
          grid([
            (w) => addTile(
                'stair',
                YIcons.stairs,
                tr3('楼梯', 'Баспалдақ', 'Лестница', 'Stairs',
                    ky: 'Тепкич', uz: 'Zinapoya'),
                on: stairStamping,
                width: w),
            (w) => addTile('wall', YIcons.add, '墙体',
                on: tool == EditorTool.drawWall, width: w),
            (w) => addTile('measure', YIcons.ruler, measureLabel,
                on: tool == EditorTool.measure, width: w),
            (w) => addTile('split', YIcons.split, '拉线分房',
                on: tool == EditorTool.split, width: w),
            (w) => addTile('box', YIcons.room, '拖动划房',
                on: tool == EditorTool.box && !stamping, width: w),
            (w) => addTile(
                'utility', YIcons.bolt, '水电',
                on: tool == EditorTool.placeUtility, width: w),
            (w) => addTile('selectWall', YIcons.wall, '墙体调整',
                on: tool == EditorTool.selectWall ||
                    tool == EditorTool.editWall,
                width: w),
            (w) => addTile('resize', YIcons.expand, '房屋尺寸',
                on: tool == EditorTool.resize, width: w),
            (w) => addTile('trace', YIcons.image, traceTitle,
                on: tool == EditorTool.trace, width: w),
          ]),
          const SizedBox(height: 8),
          for (final entry in addChoices.entries)
            // Stairs are a tile above.
            if (entry.key != 'stair')
              ListTile(
                  contentPadding: tilePad,
                  title: Text(entry.value),
                  onTap: () => dockChoice(entry.key)),
          const SizedBox(height: 8),
        ]);
    final furniture = Padding(
        key: const ValueKey('dock-furniture'),
        padding: const EdgeInsets.fromLTRB(8, 0, 16, 16),
        child: furniturePalette(
            (kind) {
              Haptic.tick();
              update(() {
                dockPage = 'add';
                dockDetent = DockDetent.small;
              });
              resetInteraction(to: tool);
              startFurniture(kind);
            },
            // A page past the tools, with the way back to them, as in
            // any iOS sheet.
            title: Row(children: [
              IconButton(
                  key: const Key('dock-back'),
                  tooltip: tr3('返回', 'Артқа', 'Назад', 'Back', ky: 'Артка', uz: 'Orqaga'),
                  onPressed: () => update(() => dockPage = 'add'),
                  icon: const Icon(YIcons.chevronLeft, size: 26)),
              Text(
                  tr3('选择家具', 'Жиһаз таңдау', 'Выбрать мебель',
                      'Pick furniture',
                      ky: 'Эмерек тандоо', uz: 'Mebel tanlash'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
            ])));
    final page = dockPage == 'furniture' ? furniture : tools;
    if (Motion.reduced(context)) return page;
    return AnimatedSwitcher(
        duration: Motion.fast,
        layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, if (current != null) current]),
        child: page);
  }
}
