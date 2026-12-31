import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/features/editor/widgets/scene_peek.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/features/editor/widgets/dock_sheet.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart'
    show pushPage;
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The phone layout: the drawing fills the page; a frosted bar on top
/// (back, name and floor, history, more) and one at the bottom (plan or
/// 3D, the one "add" button, the assistant) float over it. Everything
/// else is one tap away on a sheet, and the other pages open over the
/// drawing with a way back.
extension PhoneLayoutPart on HouseEditorState {
  /// Two rows: "add room" and the assistant, then the common tools.
  static const bottomBar = 128.0;

  /// Taller with large text, so the name and the floor both fit; and
  /// with the view switch under them on the pages it moves between.
  double get topBar =>
      math.max(56, _nameAndFloor(MediaQuery.textScalerOf(context)) + 8) +
      (switchTab ? PhoneLayoutPart.switchRow : 0);

  /// The name over the floor's pill. Each size is scaled by itself: phones
  /// enlarge small text more than large, so 40 scaled is less than its parts.
  static double _nameAndFloor(TextScaler s) =>
      s.scale(16) * 1.25 + 2 + s.scale(12) * 1.5 + 4;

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

  /// The pages under the view switch: plan, 3D and walking inside it, and
  /// the price, which is the third of them.
  bool get switchTab => mainTab || priceShell;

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
      planPanel = null;
    }
    if (toolHeld && browse) planPanel = null;
    toolHeld = !browse;
    // Walking inside takes the whole screen: the room, a way out at the
    // top, and its own controls; no bars.
    if (tab == 'walk') {
      final t = Tokens.of(context);
      return Stack(children: [
        Positioned.fill(child: tabBody(false)),
        PositionedDirectional(
            // As far in from the picture's edges as the bar is from the
            // screen's.
            top: 8 + PhoneLayoutPart.sideGap,
            end: 8 + PhoneLayoutPart.sideGap,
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
    // The price has the whole screen too, in colours of its own.
    if (priceWhole && !priceShell) {
      return Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(top: -up, bottom: -down, child: tabBody(false)),
      ]);
    }
    return LayoutBuilder(
        builder: (context, c) => Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                  // Running under the bar at the top as well puts the house
                  // over the middle, clear of what opens at the bottom.
                  top: priceShell
                      ? -up
                      : topBar -
                          (tab == 'ext' && !costView
                              ? PhoneLayoutPart.sceneRise
                              : 0),
                  // The drawing runs to the floating tools, not to the
                  // gap under them; the house in 3D runs under everything.
                  bottom: priceShell || tab == 'ext' && !costView
                      ? -down
                      : main
                          ? phoneBar - PhoneLayoutPart.dockGap
                          : 0,
                  child: tab == 'plan'
                      ? phonePlan(
                          sheetAtTop: card is DockParts
                              ? panelFull && !panelCollapsed
                              : dockDetent == DockDetent.large)
                      : tabBody(false)),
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
    final planOpen = selected ? null : openPlanPanel;
    final hint =
        tab == 'plan' && !selected && planOpen == null ? phoneHint() : null;
    final panel =
        planOpen == null ? scenePanelOpen() : planPanelCard(planOpen);
    final planBody = planPanelBody(planOpen);
    // The assistant has a place of its own beside the bar; once the
    // sheet rises it takes the whole width and the assistant rides on it.
    final raised = detent != DockDetent.small;
    // What rides on top of the sheet, as a map's buttons ride on its
    // sheet: over the plan undo and redo, and with nothing selected what
    // the tool in hand wants next, at every stop of the sheet; the 3D views have
    // their own buttons there.
    final Widget? above = tab == 'ext' && !costView
        ? Padding(
            padding: const EdgeInsets.fromLTRB(
                PhoneLayoutPart.sideGap, 0, PhoneLayoutPart.sideGap, 12),
            child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: sceneFit()))
        : tab != 'plan'
        ? null
        : Padding(
            // Undo stands on the assistant's centre line.
            padding: const EdgeInsets.fromLTRB(
                PhoneLayoutPart.sideGap, 0, PhoneLayoutPart.sideGap + 4, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                  child: hint ??
                      // Nothing in hand: the house in 3D stands in the
                      // corner, one tap from the 3D view.
                      (selected || planOpen != null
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
              // With the sheet up the assistant rides here too, beside
              // undo and never in its place.
              ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width -
                          2 * PhoneLayoutPart.sideGap -
                          (hint == null && !selected && planOpen == null
                              ? 128
                              : 20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: undoRedo()),
                    if (raised) ...[
                      const SizedBox(width: 8),
                      const VoiceSlot(size: 52, beside: true),
                    ],
                  ])),
            ]));
    // One sheet: with something selected it holds that thing's card in
    // place of the tools, which are back when it is let go.
    final sheetRoom = math.max(200.0, room);
    final sheet = DockSheet(
            contentKey: selected
                ? 'sel:$selectionIdentity'
                : planOpen != null
                    ? 'plan:${planOpen.name}:${heldPanel == null}'
                    : panel != null
                        ? scenePanelKey
                        : 'bar:$tab',
            gripKey: Key(selected ? 'selection-grip' : 'dock-grip'),
            detent: detent,
            maxHeight: sheetRoom,
            // Undo rides on the sheet at its top stop too, clear of the bar
            // at the top on the smallest phone.
            largeFraction: tab == 'plan'
                ? math.min(
                    0.88, (room - down - PhoneLayoutPart.dockGap - 68) / sheetRoom)
                : 0.88,
            color: t.panel,
            gripColor: t.line,
            // The bar opens nothing by itself, so it has no grip.
            grip: panel != null || selected,
            reduceMotion: Motion.reduced(context),
            onDetent: (d) => update(() {
                  if (selected) {
                    panelCollapsed = d == DockDetent.small;
                    panelFull = d == DockDetent.large;
                  } else {
                    dockDetent = d;
                    // Pulled down off the furniture: back to the bar.
                    if (d == DockDetent.small) planPanel = null;
                  }
                }),
            onDismiss: planOpen != null
                ? closePlanPanel
                : panel == null
                    ? null
                    : closeScenePanel,
            header: selected ? parts.header : panel ?? phoneToolbar(),
            body: selected ? parts.body : planBody);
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
                  PhoneLayoutPart.sideGap,
                  0,
                  PhoneLayoutPart.sideGap,
                  down + PhoneLayoutPart.dockGap),
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                        child: DecoratedBox(
                            decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                    PhoneLayoutPart.barRadius),
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black.withValues(
                                          alpha: t.dark ? 0.32 : 0.12),
                                      blurRadius: 18,
                                      offset: const Offset(0, 4))
                                ]),
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                    PhoneLayoutPart.barRadius),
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
  Widget phonePlan({required bool sheetAtTop}) {
    return Stack(key: planSheetKey, clipBehavior: Clip.none, children: [
      Positioned.fill(child: planCanvas()),
      if (roomReaders() case final readers?) readers,
      if (inkTrailMark() case final ink?) ink,
      if (roomImpactMark() case final impact?) impact,
      if (snapPulseMark() case final pulse?) pulse,
      // A live status takes the line while it has something to say.
      // Under a sheet at its top stop, undo has this place.
      if (liveStatus == null && !sheetAtTop)
        Positioned(top: 8, left: 12, right: 12, child: planStateRow()),
      Positioned(top: 12, left: 12, right: 12, child: statusChip()),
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

  /// Back through the changes, under the thumb: there once something was
  /// changed, and forward again once something was undone. For a moment
  /// after a change it says what undoing would take back.
  Widget undoRedo() {
    final t = Tokens.of(context);
    if (!history.canUndo && !history.canRedo) return const SizedBox.shrink();
    Widget button(Key key, String tip, IconData data, VoidCallback onTap) =>
        IconButton(
            key: key,
            tooltip: tip,
            onPressed: onTap,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            padding: EdgeInsets.zero,
            icon: Icon(data, size: 22));
    final note = changeNote;
    return Material(
        color: t.panel.withValues(alpha: 0.96),
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (note != null)
            Flexible(
                child: InkWell(
                    onTap: quoteWas == null ? null : openChange,
                    child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                        start: 16, top: 12, bottom: 12),
                    child: Semantics(
                        liveRegion: true,
                        child: Text(note,
                            key: const Key('change-note'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: t.ink)))))),
          if (note != null && changeWas != null)
            Icon(YIcons.chevronRight, size: 16, color: t.muted),
          if (history.canUndo)
            button(const Key('phone-undo'), _undoTip, YIcons.undo, undo),
          if (history.canRedo)
            button(const Key('phone-redo'), _redoTip, YIcons.redo, redo),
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
    final title = switchTab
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
                final roomy = c.maxWidth >= (priceShell ? 215 : 120);
                Widget pill(Widget child) => priceShell
                    ? ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: c.maxWidth * 0.8),
                        child: child)
                    : Flexible(child: child);
                return Row(children: [
                  // The floor being drawn; a tap lists the floors. It
                  // gives way to the view switch on a narrow phone.
                  pill(Material(
                      color: softFill(t),
                      shape: const StadiumBorder(),
                      child: InkWell(
                          key: const Key('floor-pill'),
                          customBorder: const StadiumBorder(),
                          // The price is of the whole house, not a floor.
                          onTap: priceShell ? null : floorOptions,
                          child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                  9, 2, priceShell ? 9 : 4, 2),
                              child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                        child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                            maxWidth: priceShell ? 170 : 110),
                                        child: Text(
                                            priceShell
                                                ? PriceHomePart(this).houseSize
                                                : displayFloorName(floor.name),
                                            key: priceShell
                                                ? const Key('price-size')
                                                : null,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: t.ink)))),
                                    if (!priceShell)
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
                  ] else ...[
                    const SizedBox(width: 4),
                    saveIndicator(brief: true),
                  ],
                ]);
                }),
              ])
        : Text(
            costPageTitle ??
                (tab == 'cost'
                    ? costTrail.isEmpty
                        ? doc.meta.name
                        : quoteName(costTrail.last)
                    : labels[tab] ?? ''),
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
              if (tab != 'plan' && costPageTitle == null && !priceShell) ...[
                icon(_undoTip, YIcons.undo, history.canUndo ? undo : null),
                icon(_redoTip, YIcons.redo, history.canRedo ? redo : null),
              ],
              if (switchTab ||
                  tab == 'cost' &&
                      (costOpen == 'list' ||
                          (costOpen ?? '').startsWith('buy:')))
                IconButton(
                    key: const Key('editor-send'),
                    tooltip: tr3('发出去', 'Жіберу', 'Отправить', 'Send out',
                        ky: 'Жөнөтүү', uz: 'Yuborish'),
                    // What is on the page is what goes.
                    onPressed: tab == 'cost' ? sendCost : exportOptions,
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
              // The lists of the cost are sums down to the foot.
              if (tab == 'cost' && costPageTitle != null) const VoiceSlot(),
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
    final scaler =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2);
    TextStyle labelStyle(bool on) => TextStyle(
        fontSize: 14,
        height: 1.2,
        color: on ? t.ink : t.muted,
        fontWeight: on ? FontWeight.w700 : FontWeight.w500);
    Widget segment(String key, String label, String tip, bool on, String to,
            IconData icon, double width, {VoidCallback? go, VoidCallback? again}) =>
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
                    onTap: on ? again : go ?? () => showTab(to),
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
                                  // Shrunk a little rather than cut: a
                                  // price with its end cut off misleads.
                                  Flexible(
                                      child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(label,
                                              maxLines: 1,
                                              textScaler: scaler,
                                              style: labelStyle(on)))),
                                ]))))));
    return Material(
        color: softFill(t),
        shape: const StadiumBorder(),
        child: Padding(
            padding: const EdgeInsets.all(2),
            child: LayoutBuilder(builder: (context, c) {
              final plan = tr3('平面', 'Жоспар', 'План', 'Plan',
                  ky: 'План', uz: 'Reja');
              final cost = tr3('造价', 'Құны', 'Стоимость', 'Cost',
                  ky: 'Наркы', uz: 'Narxi');
              // The sum is said here, once, with what is tried in it.
              final tried = priceShell ? draftSumNow?.after : null;
              final costLabel = tab == 'cost' && !priceShell
                  ? priceName
                  : tried != null
                  ? headlineTotal(tried, (v) => costShort(v, tried.currency))
                  : dragCostText ??
                  (costChipText.isEmpty ? cost : costChipText);
              // Three equal parts while each label fits its third; on a
              // narrow phone each part is as wide as its label needs, the
              // price first among them.
              double need(String label) =>
                  (TextPainter(
                          text: TextSpan(text: label, style: labelStyle(true)),
                          maxLines: 1,
                          textScaler: scaler,
                          textDirection: Directionality.of(context))
                        ..layout())
                      .width +
                  20 + 6 + 16;
              final needs = [need(plan), need('3D'), need(costLabel)];
              final third = c.maxWidth / 3;
              final total = needs.fold(0.0, (a, b) => a + b);
              final widths = needs.every((n) => n <= third)
                  ? [third, third, third]
                  : total <= c.maxWidth
                      ? [
                          for (final n in needs)
                            n + (c.maxWidth - total) / 3
                        ]
                      : [for (final n in needs) n * c.maxWidth / total];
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
                        YIcons.plan, widths[0]),
                    segment('quick-3d', '3D', '3D', tab == 'ext' && !priced,
                        'ext', YIcons.cube, widths[1],
                        go: priced ? leaveCostView : null),
                    segment(
                        'quick-cost',
                        costLabel,
                        cost,
                        tab == 'cost',
                        'cost',
                        YIcons.tag,
                        widths[2],
                        // From a part, back to the whole estimate.
                        go: priced ? backFromCost : null,
                        // From a stage, back to the whole price.
                        again: priceShell && costOpen != null
                            ? () => openCost(null)
                            : null),
                  ]);
            })));
  }

  /// A floor with nothing drawn asks for its first room in a button of
  /// its own; after that a room is one tool among the others.
  bool get emptyFloor => floor.rooms.isEmpty;

  /// Room the bar keeps at the bottom of the screen: the view switch, one
  /// row of tools, and on an empty floor the first-room button between.
  double get phoneBar =>
      (emptyFloor ? PhoneLayoutPart.bottomBar : 74 + _secondLine) +
      PhoneLayoutPart.dockGap;

  /// What a name of two words adds to the row of tools on a narrow phone.
  double get _secondLine {
    if (MediaQuery.sizeOf(context).width >= 600 ||
        !planPanelName(PlanPanel.opening).contains(RegExp('[ -]'))) {
      return 0;
    }
    final line = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.2)
        .scale(12 * 1.2);
    // The row is a finger tall even with one line.
    return math.max(0, 22 + 4 + 2 * line - 48);
  }

  /// One tool of the bar: what it is over what it is called, a finger
  /// wide and tall.
  Widget dockButton(String key, IconData icon, String label, bool on,
      VoidCallback onTap,
      {bool accent = false}) {
    final t = Tokens.of(context);
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
            PhoneLayoutPart.barRadius - PhoneLayoutPart.barPad));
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
                              // Two words take two lines; only a word too
                              // long for the button is drawn smaller.
                              Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 2),
                                  child: _dockLabel(label, ink)),
                            ]))))));
  }

  Widget _dockLabel(String label, Color ink) =>
      LayoutBuilder(builder: (context, room) {
        final scaler =
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2);
        final style = TextStyle(
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: ink);
        // A word may break after its hyphen: «Есік-терезе».
        final text = label.replaceAll('-', '-\u200b');
        final own = DefaultTextStyle.of(context).style.merge(style);
        var word = 0.0;
        for (final part in text.split(RegExp('[ \u200b]'))) {
          final measure = TextPainter(
              text: TextSpan(text: part, style: own),
              textScaler: scaler,
              textDirection: Directionality.of(context))
            ..layout();
          word = math.max(word, measure.width.ceilToDouble());
          measure.dispose();
        }
        return FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: math.max(word, room.maxWidth)),
                child: Text(text,
                    semanticsLabel: label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    textScaler: scaler,
                    style: style)));
      });

  /// A line of a hint and its buttons. With large text the words keep the
  /// whole width and the buttons go under them.
  List<Widget> hintLine(List<Widget> children) {
    final said = children.whereType<Expanded>().firstOrNull;
    if (said == null || MediaQuery.textScalerOf(context).scale(10) <= 13) {
      return children;
    }
    final at = children.indexOf(said);
    final rest = children.sublist(at + 1);
    if (rest.isEmpty) return children;
    return [
      Expanded(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Row(children: children.sublist(0, at + 1)),
            Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: rest)),
          ]))
    ];
  }

  Widget phoneToolbar() => tab == 'ext' ? sceneBar() : planBar();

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
                    child: Row(children: hintLine(children))))));
  }

  static final _stateKeys = <Key?>{const Key('plan-issues')};

  /// Over the plan, under the bar: at the left the floors of a house with
  /// more than one, at the right its open issues. There whatever tool is in
  /// hand; the cost is in the view switch.
  Widget planStateRow() {
    final t = Tokens.of(context);
    final chips = [
      for (final c in hintChildren(t, false, always: true))
        if (_stateKeys.contains(c.key)) c
    ];
    return Row(children: [
      Expanded(
          child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: history.present.floors.length < 2
                  ? const SizedBox.shrink()
                  : floorSwitch())),
      for (final chip in chips)
        Padding(
            padding: const EdgeInsetsDirectional.only(start: 8),
            child: _overPlan(SizedBox(height: 44, child: chip))),
    ]);
  }

  /// What floats over the plan: a pill of the bar's own colour.
  Widget _overPlan(Widget child) => Material(
      color: Tokens.of(context).panel.withValues(alpha: 0.96),
      elevation: 2,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: child);

  /// One tap to another floor, the plan staying where it is so the two can
  /// be compared. Adding and naming floors is the list under the title.
  Widget floorSwitch() {
    final t = Tokens.of(context);
    Widget segment(int i, String name) {
      final on = i == floorIndex;
      return Semantics(
          button: true,
          selected: on,
          child: InkWell(
              key: ValueKey('see-floor-$i'),
              customBorder: const StadiumBorder(),
              onTap: on
                  ? null
                  : () {
                      Haptic.tick();
                      selectFloor(i);
                    },
              child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minWidth: 52, maxWidth: 120),
                  child: SizedBox(
                      height: 44,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Center(
                              widthFactor: 1,
                              child: Text(name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: MediaQuery.textScalerOf(context)
                                      .clamp(maxScaleFactor: 1.2),
                                  style: TextStyle(
                                      fontSize: 14,
                                      height: 1.2,
                                      color: on ? t.ink : t.muted,
                                      fontWeight: on
                                          ? FontWeight.w700
                                          : FontWeight.w500))))))));
    }

    return _overPlan(SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ThumbRow(
            selected: floorIndex,
            color: softFill(t),
            radius: 999,
            children: [
              for (final (i, f) in history.present.floors.indexed)
                segment(i, displayFloorName(f.name)),
            ])));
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
                    // The price has no bar to keep these in.
                    if (priceWhole && !priceShell) ...[
                      if (history.canUndo) row('undo', YIcons.undo, _undoTip),
                      if (history.canRedo) row('redo', YIcons.redo, _redoTip),
                    ],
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
                    // PDF, PNG and the .uisal file: one row, then which.
                    row('exports', YIcons.share,
                        tr3('发出去…', 'Жіберу…', 'Отправить…', 'Send out…', ky: 'Жөнөтүү…', uz: 'Yuborish…')),
                    group(tr3('应用', 'Қолданба', 'Приложение', 'App', ky: 'Колдонмо', uz: 'Ilova')),
                    row('lang', YIcons.globe, 'Тіл / Язык / 语言 / Language'),
                    const SizedBox(height: 8),
                  ]))));
        }));
    if (choice == null || !mounted) return;
    if (choice == 'undo') return undo();
    if (choice == 'redo') return redo();
    if (choice == 'exports') {
      return tab == 'cost' ? sendCost() : exportOptions();
    }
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
              row('link', YIcons.link,
                  tr3('请施工方报价', 'Құрылысшыдан баға сұрау',
                      'Узнать цены у строителя', 'Ask a builder for prices',
                      ky: 'Куруучудан баа суроо',
                      uz: 'Quruvchidan narx soʻrash')),
              row('pdf', YIcons.doc,
                  tr3('图纸 PDF', 'Сызбалар PDF', 'Чертежи в PDF', 'Drawings as PDF', ky: 'Чиймелер PDF', uz: 'Chizmalar PDF')),
              row('materials', YIcons.list,
                  tr3('材料清单', 'Материалдар тізімі', 'Список материалов',
                      'Materials list',
                      ky: 'Материалдардын тизмеси', uz: 'Materiallar roʻyxati')),
              row('excel', YIcons.list,
                  tr3('造价 Excel', 'Смета Excel', 'Смета в Excel',
                      'Cost as Excel',
                      ky: 'Смета Excel', uz: 'Smeta Excel')),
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
                  tr3('设计文件 .uisal', 'Жоба файлы .uisal', 'Файл проекта .uisal', 'Design file .uisal', ky: 'Долбоор файлы .uisal', uz: 'Loyiha fayli .uisal')),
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
          [for (final m in estimate.purchases) m.line]);
    }
    if (choice == 'link') return openBuilderLinks();
    if (choice == 'pdf') return openDrawings();
    if (choice == 'excel') return exportWorkbook();
    if (choice == 'image3d') return shareSceneImage();
    if (choice == 'post') {
      return pushPage<void>(
          context,
          (_) => pageFor(
              ToPublishPost(ProjectEntry(widget.entry.id, history.present))));
    }
    menuAction(choice);
  }
}
