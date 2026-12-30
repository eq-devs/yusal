import 'dart:async';
import 'package:yusal/features/editor/engine/core/analysis/savings.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/saving_plan.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:yusal/features/editor/engine/render2d/trace_underlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_heat.dart';
import 'package:yusal/features/editor/engine/core/document/site_records.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/commands/drawn_wall_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/changed_places.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/history/design_history.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/storage/last_open.dart';
import 'package:yusal/features/editor/widgets/perf_meter.dart';
import 'package:yusal/features/editor/widgets/dock_sheet.dart';
import 'package:yusal/features/editor/util/next_step.dart';
import 'package:yusal/features/editor/util/undo_note.dart';
import 'package:yusal/features/editor/util/wall_snap.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/actions/design.dart';
import 'package:yusal/features/voice/actions/engine.dart';
import 'package:yusal/features/voice/model/scene.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/editor/state/editor_controller.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/service/funnel.dart';

class HouseEditor extends ConsumerStatefulWidget {
  const HouseEditor(
      {super.key,
      required this.entry,
      required this.store,
      this.initialView3d = false,
      this.initialTab,
      this.initialTool,
      this.compareWithId});
  final bool initialView3d;

  /// The page the design opens on ('cost', 'iss', 'walk'...; 'send' opens
  /// the plan with the ways to send it out) when it is
  /// opened for one thing, as from the home page's tiles; the plan
  /// otherwise.
  final String? initialTab;
  final String? initialTool;

  /// Another design to compare with, e.g. the one this scheme was copied from.
  final String? compareWithId;
  final ProjectEntry entry;
  final ProjectStore store;
  @override
  ConsumerState<HouseEditor> createState() => HouseEditorState();
}

/// What a press on the plan does. One at a time; [EditorTool.browse] is
/// the rest state every other tool goes back to (Esc, the browse button,
/// another tab or floor).
enum EditorTool {
  /// Pan, zoom and tap to pick.
  browse,

  /// Scale the traced photo by two taps, or drag it into place.
  trace,

  /// Draw walls from point to point; a wall tapped while drawing is edited.
  drawWall,

  /// Pick a wall to edit (phone: under 更多工具).
  selectWall,

  /// Move or retype the picked wall's ends.
  editWall,

  /// Drag a straight line across a room to split it.
  split,

  /// Drag a rectangle to carve a room.
  box,

  /// Drag the outline's handles to change the house size.
  resize,

  /// Tap a wall to put the chosen door or window there.
  placeOpening,

  /// Tap to put the chosen furniture.
  placeFurniture,

  /// Tap to put the chosen socket, switch, light or pipe point.
  placeUtility,

  /// Tap points to measure between them.
  measure,

  /// Drag the picked grid wall to move it (advanced).
  wall,

  /// Select openings (advanced).
  opening,

  /// Edit the grid (advanced).
  grid,

  /// Paint or erase rooms over grid cells (advanced, see `erase`).
  room,
}

/// Which handle of the selected wall a finger holds; [middle] is the body.
enum WallGrip { start, middle, end }

/// Which handle of the selected piece of furniture a finger holds.
enum FurnitureGrip { move, resize, rotate }

/// What a finger on the plan is doing with the wall tools, decided on
/// press and refined as it moves.
enum WallGesture {
  /// Not yet anything: a release selects, a move pans.
  tap,
  pan,

  /// Drawing a new wall from its start.
  draw,

  /// Dragging a grip or the body of the selected wall.
  edit,

  /// Dragging a door or window along or off its wall.
  opening,

  /// Held still long enough to open the wall menu.
  held,

  /// Pressed on a wall's line: a move pulls a new wall out of it, a
  /// release selects it.
  fromWall,
}

class HouseEditorState extends ConsumerState<HouseEditor>
    with WidgetsBindingObserver, TickerProviderStateMixin, VoiceScreen
    implements DesignHost {
  @override
  String get screenId => 'editor.$tab';

  /// Walking inside, the screen is the room's.
  @override
  bool get showsAssistant => tab != 'walk';

  /// Floors as f1, f2…, and on the floor being edited rooms as r1…,
  /// openings as o1… and furniture as u1…, in document order.
  @override
  List<Entity> get entities => [
        for (final (i, f) in history.present.floors.indexed)
          Entity('floor', f.id, alias: 'f${i + 1}', title: f.name),
        for (final (i, r) in floor.rooms.indexed)
          Entity('room', r.id,
              alias: 'r${i + 1}',
              title: r.name,
              type: r.type.name,
              size: base.roomsById[r.id]?.nominalArea ?? 0),
        for (final (i, o) in floor.openings.indexed)
          Entity('opening', o.id,
              alias: 'o${i + 1}', title: openingKindName(o)),
        for (final (i, f) in history.present.extras.furniture
            .where((f) => f.floorId == floor.id)
            .indexed)
          Entity('furniture', f.id,
              alias: 'u${i + 1}', title: furnitureName(f.kind)),
        for (final (i, s) in floor.stairs.indexed)
          Entity('stair', s.id,
              alias: 's${i + 1}',
              title: tr3('楼梯', 'Баспалдақ', 'Лестница', 'Stairs',
                  ky: 'Тепкич', uz: 'Zinapoya')),
      ];

  @override
  String get scene => designScene(
      doc: history.present,
      derived: derived,
      floorIndex: floorIndex,
      aliases: {for (final e in entities) e.id: e.alias},
      selectedId: selectedFurnitureId ?? selectedOpeningId ?? selectedRoomId);

  /// The tool in hand, so the assistant knows what a tap on the plan does
  /// right now; nothing while browsing.
  @override
  String get summary => [
        if (!browse) 'tool: ${tool.name}',
        if (wallTrial != null) 'pending wall preview: ${wallTrial!.token}'
      ].join(' ');

  @override
  HouseDocument get document => history.present;

  @override
  FloorBase get floorBase => base;

  @override
  List<String> get actions => [
        for (final a in designActions) a.id,
        for (final a in engineActions) a.id
      ];

  @override
  String get currentFloorId => floor.id;

  @override
  CommandResult runDesign(String kind, Map<String, dynamic> args) =>
      action(kind, args, quiet: true);

  @override
  void beginUndoGroup() {
    _inVoiceTurn = true;
    _beforeVoice = history.present;
    _confirmableToken = wallTrial?.token;
    editor.beginGroup();
  }

  @override
  void endUndoGroup() {
    _inVoiceTurn = false;
    _beforeVoice = null;
    _atPause = null;
    editor.endGroup();
  }

  @override
  void pauseUndoGroup() {
    _atPause = history.present;
    editor.pauseGroup();
  }

  @override
  void resumeUndoGroup() {
    // What a hand changed meanwhile is not the assistant's to point at.
    if (_atPause != null && _atPause != history.present) {
      _beforeVoice = history.present;
    }
    _atPause = null;
    editor.resumeGroup();
  }

  @override
  void replaceDesign(HouseDocument doc) {
    setState(() {
      cancelDrag();
      clearSelection();
      if (editor.commitState(extractDesignState(doc))) {
        changed();
      }
      floorIndex = 0;
      dropStaleWallState();
    });
  }

  @override
  Future<void> saveNow() => save();

  @override
  bool select(String id) {
    final room = floor.rooms.any((r) => r.id == id);
    final opening = floor.openings.any((o) => o.id == id);
    final piece = history.present.extras.furniture
        .any((f) => f.id == id && f.floorId == floor.id);
    if (!room && !opening && !piece) return false;
    setState(() {
      clearSelection();
      clearWallSelection();
      if (room) selectedRoomId = id;
      if (opening) selectedOpeningId = id;
      if (piece) selectedFurnitureId = id;
      panelCollapsed = phoneTools;
      tab = 'plan';
    });
    if (room) revealRoom(id);
    return true;
  }

  @override
  void showRoomWalk(String roomId) {
    showTab('walk');
    walkInto(roomId);
  }

  @override
  Map<String, Object?> showCost(String? part) => voiceCost(part);

  @override
  Map<String, Object?> showSavings() => voiceSavings();

  @override
  Map<String, Object?> showFunds(num? funds) => voiceFunds(funds);

  @override
  void showSharedWall(WallSegment wall) {
    showTab('plan');
    setState(() {
      cancelDrag();
      clearSelection();
      clearWallSelection();
      tool = EditorTool.wall;
      selectedWall = wall;
    });
  }

  WallTrial? wallTrial;
  bool _inVoiceTurn = false;
  String? _confirmableToken;

  /// The design as it was when the assistant's turn began.
  HouseDocument? _beforeVoice;

  /// The design as it was when the assistant last stopped to think.
  HouseDocument? _atPause;

  /// Marks on the plan what the assistant's turn has changed so far. A hand
  /// is where its change is; a voice is not, so the plan says where. On
  /// another floor, that floor comes up.
  void showVoiceChange() {
    final before = _beforeVoice;
    if (before == null) return;
    // The 3D and the cost mark one thing by fading the rest.
    if (tab == 'ext' || tab == 'cost') {
      final source = changedSource(before, history.present);
      if (source != null) scenePicked = source;
      return;
    }
    if (tab != 'plan') return;
    var places = changedPlaces(before, history.present, floor.id);
    if (places.isEmpty) {
      for (final (i, f) in history.present.floors.indexed) {
        places = changedPlaces(before, history.present, f.id);
        if (places.isEmpty) continue;
        floorIndex = i;
        derive();
        break;
      }
    }
    if (places.isEmpty) return;
    flash(places, brief: true);
    reveal(places.reduce((a, b) => PlanRect(
        math.min(a.left, b.left),
        math.min(a.bottom, b.bottom),
        math.max(a.right, b.right),
        math.max(a.top, b.top))));
  }

  @override
  ActionResult previewWallMove(String grow, String shrink, int? distance,
          {double? minRemainingArea, double? targetArea}) =>
      prepareWallTrial(grow, shrink, distance, minRemainingArea,
          target: targetArea);

  @override
  ActionResult finishWallPreview(String token, {required bool apply}) {
    if (apply && _inVoiceTurn && token != _confirmableToken) {
      return const ActionResult.fail('await_user_confirmation');
    }
    return resolveWallTrial(token, apply);
  }

  @override
  bool showFloor(String floorId) {
    final index = history.present.floors.indexWhere((f) => f.id == floorId);
    if (index < 0) return false;
    setState(() {
      resetInteraction();
      floorIndex = index;
      derive();
    });
    return true;
  }

  @override
  bool undoDesign() {
    final can = history.canUndo;
    undo();
    return can;
  }

  @override
  bool redoDesign() {
    final can = history.canRedo;
    redo();
    return can;
  }

  /// The design being edited: the house, its history, the floor, what is
  /// picked and whether it is saved.
  late final EditorController editor;
  DesignHistory get history => editor.history;
  FloorBase get base => editor.base;
  set base(FloorBase value) => editor.base = value;
  DerivedHouse get derived => editor.derived;
  set derived(DerivedHouse value) => editor.derived = value;

  /// The region just picked, whose prices will say what its walls are
  /// usually laid from.
  String? usualWallFor;

  /// The price list of the design's region and what it was read for.
  PriceBook? priceBook;
  String? priceBookKey;

  /// When the price list was last asked for, and whether it is still the
  /// old one or none: it is asked for again after a while.
  DateTime? priceBookAsked;
  bool priceBookOld = false;

  // The estimate shown beside the plan, worked out once per change.
  HouseDocument? costChipFor;

  /// The language [costChip] was written in: a switch writes it again.
  AppLang? costChipLang;
  String costChip = '';

  /// The house under the finger last priced, how far it is from the one the
  /// drag began with, and the pause before the next is priced.
  HouseDocument? dragCostFor;
  double dragCost = 0;
  Timer? dragCostTimer;

  /// How many findings of the issues tab ask for a change (严重 and 建议改),
  /// counted once per document for the plan page's reminder.
  HouseDocument? issueCountFor;
  ({int crit, int warn}) issueCount = (crit: 0, warn: 0);

  /// Current page: plan, ext (3D), walk, site, det, heat, qty, cost, build
  /// or iss.
  String get tab => _tab;
  set tab(String value) {
    if (value == _tab) return;
    final was3d = _is3d(_tab);
    clearCostTrial();
    _tab = value;
    // Analytics: entering the 3D view or the estimate, once per entry.
    if (_is3d(value) && !was3d) Funnel.view3dOpened();
    if (value == 'cost') Funnel.costOpened();
  }

  String _tab = 'plan';
  static bool _is3d(String tab) => tab == 'ext' || tab == 'walk';
  bool get view3d => tab != 'plan';
  set view3d(bool value) {
    if (value != view3d) tab = value ? 'ext' : 'plan';
  }

  /// Plan layers, the selection shown in the card, and transient marks.
  bool showFurniture = true;
  bool showDimensions = true;
  bool showFoundation = false;
  bool showUtilities = false;

  /// Utility point being placed, the selected one and its drag preview.
  UtilityKind? placingUtility;
  String? selectedUtilityId;
  UtilityPoint? utilityDraft;
  Offset? utilityDown;

  /// Site page: the selected item ('@house' for the house), where it was
  /// grabbed, its dragged position and issue areas to flash.
  String? selectedSiteId;
  Offset? siteDown;
  ({int x, int y})? siteDraft;
  List<PlanRect> siteHighlights = [];

  /// The schedule stage opened to show its checklist.
  String? expandedStage;
  bool panelCollapsed = false;

  /// The selection card pulled up to its tallest stop.
  bool panelFull = false;

  /// Phones: how far the bottom sheet is up while nothing is selected.
  DockDetent dockDetent = DockDetent.small;

  /// What the plan's bar has opened in its place; null for the bar.
  PlanPanel? planPanel;

  /// Whether a tool was in hand when the page was last drawn: put down, it
  /// takes its panel with it.
  bool toolHeld = false;

  /// The room's uses stand in place of its buttons.
  bool roomUses = false;

  /// Phone and upright tablet: the drawing fills the page under floating
  /// bars. Decided by the last build.
  bool phone = false;

  /// The screen's own edges (status bar, home indicator), which the
  /// phone's bars and sheets run under.
  EdgeInsets safeInsets = EdgeInsets.zero;

  /// Short-screen layout, decided by the last build.
  bool compact = false;
  List<Offset> measurePoints = [];

  /// The photo traced under each floor's plan (by floor id), kept beside
  /// the design on this device; the two points tapped to scale it; whether
  /// a drag moves it, and where the last drag point was (plan mm).
  final traces = <String, TraceSetup>{};
  final traceImages = <String, ui.Image>{};
  List<Offset> tracePoints = [];
  bool traceMoving = false;
  Offset? traceDragLast;
  String? get selectedRoomId => editor.selectedRoomId;
  set selectedRoomId(String? id) => editor.selectedRoomId = id;
  String? get selectedOpeningId => editor.selectedOpeningId;
  set selectedOpeningId(String? id) => editor.selectedOpeningId = id;
  String? get selectedFurnitureId => editor.selectedFurnitureId;
  set selectedFurnitureId(String? id) => editor.selectedFurnitureId = id;
  FurnitureKind? placingFurniture;

  /// Furniture being moved, resized or turned: the live preview, the grip
  /// and where the press started (plan millimetres).
  FurnitureItem? furnitureDraft;
  FurnitureGrip? furnitureGrip;
  Offset? furnitureDown;
  List<PlanRect> highlights = [];

  /// The side of the selected room in hand, where its wall is now, and how
  /// far beside the wall's axis the finger took it.
  RoomSideLine? roomSide;
  int roomSideAt = 0;
  double roomSideGrab = 0;
  (FloorBase, String, List<RoomSideLine>)? roomSidesMemo;

  /// What the last change came to, shown beside undo for a moment.
  String? changeNote;
  Timer? changeNoteTimer;
  Level? issueFilter;

  /// "All" lists what asks for a change; the checks for the builder and
  /// the good points unfold on demand.
  bool issuesUnfolded = false;

  /// Findings put aside with "not now" in this session, by [issueKey].
  final ignoredIssues = <String>{};

  /// The design shown in the scheme comparison.
  String? compareId;
  HouseDocument? compareDoc;

  /// 3D page state, kept while switching pages.
  SceneSettings sceneSettings = const SceneSettings();

  /// Whether the section slider is being dragged: the 3D view draws fast
  /// frames until it is let go.
  bool sceneAdjusting = false;

  /// The sun slider ticks once an hour under the finger.
  final hourTicks = Haptic.ticker(1);
  String sceneView = 'iso';
  int sceneViewToken = 0;

  /// Takes the 3D view's picture for sharing.
  final sceneStill = SceneStill();
  SourceRef? scenePicked;

  /// What the phone's 3D bar has open in its place.
  ScenePanel? scenePanel;

  /// The 3D page shows what the house and a tapped outside wall cost.
  bool costView = false;

  /// The unit the cost panel shows instead of the walls' own, before it
  /// is applied; whether its small items are opened.
  MasonryUnit? costPreview;
  bool costMore = false;
  CostPanelCache? costCache;
  CostPartsCache? costPartsCache;

  /// The house taken apart in the cost view; the lines folded away on
  /// this device (null until loaded) and whether they are listed.
  bool costHudExpanded = false;
  bool budgetDetailsOpen = false;
  bool modelFromBudget = false;
  CostRender costRender = CostRender.hologram;
  double costLift = 1;
  bool get costExplode => costRender == CostRender.exploded;
  Set<String>? costHidden;
  bool costShowHidden = false;

  /// How tall the cost panel stands (0 low, 1 half, 2 nearly full), the
  /// sums behind a part's amount shown, and the hint gone once a part
  /// has been looked at.
  int costSheet = 0;

  /// The sheet's height while a finger holds it (null at rest), and
  /// whether the plans kept are what it shows.
  final costDrag = ValueNotifier<double?>(null);
  bool costPlanMode = false;

  /// The parts coloured by how much of the money each takes, not each
  /// in its own colour.
  bool costHeatOn = false;
  HeatBy costHeatBy = HeatBy.amount;

  /// The parts by dearness, for the split and the measure worked out from.
  (CostBreakdown, HeatBy, List<PartHeat>)? heatCache;

  /// Each kept plan costed at today's prices, for the house and the
  /// price book it was worked out with (see [CostToolsPart.costPlanToday]).
  final costPlanNow =
      <String, (HouseDocument, PriceBook?, SavedPlan, SavedPlan)>{};
  bool costHow = false;

  /// The plan last compared, for the house and prices it was compared with.
  (SavedPlan, HouseDocument, PriceBook?, CostEstimate)? costCompared;
  bool costHintSeen = false;

  /// The building stage the cost view plays up to, or null for the
  /// finished house.
  int? costStage;

  /// What a phone's cost page has open: `part:` and its key, or 'basis'
  /// (the prices); null for the whole house.
  String? costOpen;

  /// The pages gone through to [costOpen], for the way back; and what was
  /// last looked at on one: a slope of the roof, a wall.
  List<String?> costTrail = const [];

  /// The cost page left to see its place on the plan: the cost opens there
  /// again.
  String? costLeft;

  /// The ways to save, and the estimate and design they were found for.
  (CostEstimate, HouseDocument, List<Saving>)? savingsCache;
  final costSeen = <String, int>{};

  // A press only changes presentation. A choice belongs to the current
  // document + quote list, and cannot be committed after either changes.
  CostChoice? heldCostChoice;
  CostChoice? pendingCostChoice;

  void clearCostTrial() {
    heldCostChoice = null;
    pendingCostChoice = null;
  }

  /// What a phone's cost page shows: 'parts' (the house and its price) or
  /// 'list' (what to buy).
  String costLens = 'parts';

  /// The house read by what it is made of, not by how it is built.
  bool quoteByGoods = false;

  /// The pages of the quotation showing all their rows, by [costOpen].
  final quoteMore = <String>{};

  /// How far each page was read, for the way back to it; and how far the
  /// one open is, which the house over it gives way to.
  final quoteRead = <String, double>{};
  final quoteScroll = ValueNotifier<double>(0);
  bool quoteTucked = false;

  /// Goes up by one when the rows are to be brought into sight.
  final quoteGoTo = ValueNotifier<int>(0);

  /// How far the house is taken apart, 0 to 1, and whether a finger is
  /// pulling at it.
  final quoteOpen = ValueNotifier<double>(1);
  bool quotePulling = false;

  /// The last step was a way back, so the pages move the other way.
  bool quoteBack = false;

  /// The layers of the wall looked at stand apart.
  bool quoteLayers = false;

  /// The house before the plan was changed, until the person has seen what
  /// the change costs; [quoteWasBrief] when it was changed on the cost
  /// itself, which says so at once.
  ({HouseDocument doc, CostEstimate estimate})? quoteWas;
  bool quoteWasBrief = false;

  /// The change page shows the house as it was.
  bool quoteBefore = false;

  /// The money the assistant was told of, whose reach the house shows.
  final costHeld = ValueNotifier<int?>(null);

  /// The estimate before the change just made, while the page says what
  /// that did.
  CostEstimate? costWas;

  /// The same after a change on the plan too, for what the change is made
  /// of; null when it cost nothing.
  CostEstimate? changeWas;

  /// The part of the house pointed at on a product's page, after the page.
  String? buyFocus;

  /// What is looked for in the shopping list; null while it is not
  /// searched.
  String? goodsSearch;

  /// The stage the shopping list is narrowed to.
  String? shoppingStage;

  /// The works opened in place into the products they are made of.
  final stageOpen = <String>{};

  /// What the house would cost built other ways, the plans kept on this
  /// device (null until loaded) and the one open.
  CostChoicesCache? costChoicesCache;
  List<SavedPlan>? costPlans;
  String? costPlanOpen;

  /// What the family puts aside each month, kept on this phone, and
  /// whether it has been read.
  SavingPace? savingPace;
  bool savingPaceRead = false;

  /// Where the walk-through starts; a new token moves the walker there.
  ({int floorIndex, double x, double y, double yaw, int token})? walkStart;
  late final AnimationController pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));
  final barsKey = GlobalKey();

  /// A room of a set size being slid into place: the box tool with the
  /// rectangle given instead of drawn. Null while a rectangle is drawn.
  ({int w, int d})? roomStamp;

  /// Same inputs, same pluses: build, hit tests and hover all ask for them.
  (
    FloorBase,
    double,
    Size,
    Offset?,
    Offset?,
    Offset?,
    List<Offset>
  )? attachmentMemo;

  void update(VoidCallback fn) => setState(fn);

  /// Ten pages are too many to choose from in one row, so they sit in
  /// three groups by what one comes to do: draw, look, or count and build.
  static const tabGroups = {
    'draw': ['plan', 'site', 'iss'],
    'view': ['ext', 'walk'],
    'build': ['cost', 'qty', 'build', 'det', 'heat'],
  };

  /// Pages for builders and engineers, listed only once the professional
  /// switch is on. Nothing in them is lost while they are hidden.
  static const proTabs = {'qty', 'build', 'det', 'heat'};

  /// The page last open in each group; its group button returns there.
  final lastInGroup = <String, String>{};

  @override
  void showTab(String value) {
    if (value == tab) return;
    budgetDetailsOpen = false;
    modelFromBudget = false;
    final from = value == 'cost' ? costFromPlan() : null;
    costOpen = from;
    costTrail = const [];
    costLeft = null;
    costHeld.value = null;
    quoteRead.clear();
    quoteScroll.value = 0;
    quoteTucked = false;
    // Opened anew, the cost starts at the house; the list stays the list.
    if (from != null) costLens = 'parts';
    listPro(value);
    wallTrial = null;
    Haptic.tick();
    setState(() {
      // What was selected or in hand on the plan stays there: a key press
      // on another tab must not act on something no longer on screen.
      resetInteraction();
      planPanel = null;
      dockDetent = DockDetent.small;
      tab = value;
      lastInGroup[tabGroup] = value;
    });
  }

  /// Pieces of furniture picked together ("pick several"): moved and
  /// deleted as one. Empty when one thing at a time is picked.
  final pickedFurniture = <String>{};

  /// The furniture's names on a phone's plan: they come at 1.6 and go below
  /// 1.4, so they do not blink while two fingers hold the edge of it.
  bool get namesAtZoom =>
      _namesAtZoom = canvasZoom >= (_namesAtZoom ? 1.4 : 1.6);
  bool _namesAtZoom = false;

  /// Doors and windows picked together, to be sized as one.
  final pickedOpenings = <String>{};

  void clearSelection() {
    pickedFurniture.clear();
    pickedOpenings.clear();
    panelFull = false;
    roomUses = false;
    selectedRoomId = null;
    selectedOpeningId = null;
    selectedFurnitureId = null;
    selectedUtilityId = null;
    utilityDraft = null;
    utilityDown = null;
    furnitureDraft = null;
    furnitureGrip = null;
  }

  /// Delete key: the selected wall, furniture or door/window.
  void deleteSelection() {
    if (tab != 'plan') return;
    if (editStart != null ||
        selectedUtilityId != null ||
        selectedFurnitureId != null ||
        selectedOpeningId != null) {
      Haptic.thud();
    }
    if (editStart != null) {
      deleteSelectedWall();
    } else if (selectedUtilityId != null) {
      final u = history.present.extras.utilities
          .where((u) => u.id == selectedUtilityId)
          .firstOrNull;
      if (u != null) deleteUtility(u);
    } else if (selectedFurnitureId != null) {
      final f = history.present.extras.furniture
          .where((f) => f.id == selectedFurnitureId)
          .firstOrNull;
      setState(clearSelection);
      if (f != null &&
          action('DeleteFurniture', {'furnitureId': f.id}) is Applied) {
        saidDeleted(f.label ?? furnitureName(f.kind));
      }
    } else if (selectedOpeningId != null) {
      final opening =
          floor.openings.where((o) => o.id == selectedOpeningId).firstOrNull;
      if (opening != null) deleteOpening(opening);
    }
  }

  /// Floors named automatically ("一楼", "二楼 副本") follow the language.
  String displayFloorName(String name) => floorDisplayName(name);

  /// Rooms keep the name the user gave; automatic names follow the language.
  String displayRoomName(Room r) => roomLabel(r);

  Timer? flashTimer;

  /// Flash plan areas (issue locations) until the next edit or tap; [brief]
  /// ones are gone again after two beats.
  void flash(List<PlanRect> areas, {bool brief = false}) {
    highlights = areas;
    flashTimer?.cancel();
    if (brief && areas.isNotEmpty) {
      flashTimer = Timer(pulse.duration! * 2, () {
        if (mounted) update(() => flash(const []));
      });
    }
    if (areas.isEmpty) {
      pulse
        ..stop()
        ..value = 0;
    } else {
      beat(brief ? 2 : 6);
    }
  }

  /// A few beats to draw the eye, then the area stays marked; under reduce
  /// motion it is only marked.
  void beat([int count = 6]) {
    if (Motion.reduced(context)) {
      pulse
        ..stop()
        ..value = 0;
    } else {
      pulse
        ..value = 0
        ..repeat(reverse: true, count: count);
    }
  }

  EditorTool tool = EditorTool.browse;

  /// Panning and tapping to pick, nothing being drawn or placed.
  bool get browse => tool == EditorTool.browse;
  PlanRect? focus;
  Offset? spatialStart;
  Offset? spatialEnd;
  FloorPlanPainter? dragCoordinatePainter;
  WallSegment? selectedWall;
  PlanRect? spatialPreview;
  String? spatialError;
  HouseDocument? spatialDocument;
  FloorBase? spatialBase;

  final canvasKey = GlobalKey();
  final canvasTransform = TransformationController();

  /// Room around the plan inside its sheet for dimension chains, the
  /// north arrow and the zoom buttons.
  EdgeInsets get canvasInsets => const EdgeInsets.fromLTRB(52, 60, 60, 60);

  FloorPlanPainter interactionPainter() =>
      FloorPlanPainter(base, {}, {}, viewportInsets: canvasInsets);

  OpeningKind? placingOpening;
  Map<String, dynamic>? openingDrop;
  (WallSegment, Map<String, dynamic>)? rejectedOpening;
  String? placementHint;

  /// Tool names: Chinese key → (Chinese short, Kazakh full, Kazakh short).
  static const toolText = {
    '浏览': ('浏览', 'Шолу', 'Шолу'),
    '墙体': ('墙体', 'Қабырға салу', 'Қабырға'),
    '独立墙': ('独立墙', 'Бөлек қабырға', 'Бөлек'),
    '拉线分房': ('分房', 'Сызықпен бөлу', 'Бөлу'),
    '拖动划房': ('框房', 'Бөлме сызу', 'Бөлме'),
    '加房间': ('加房间', 'Бөлме қосу', 'Бөлме +'),
    '拖入门': ('门', 'Есік қосу', 'Есік'),
    '拖入窗': ('窗', 'Терезе қосу', 'Терезе'),
    '家具': ('家具', 'Жиһаз қою', 'Жиһаз'),
    '水电': ('水电', 'Су-электр нүктелері', 'Су-электр'),
    '更多工具': ('更多', 'Басқа құралдар', 'Басқа'),
    '墙体调整': ('改墙', 'Қабырғаны түзету', 'Түзету'),
    '房屋尺寸': ('房屋尺寸', 'Үй өлшемі', 'Өлшем'),
  };

  String toolLabel(String label) {
    final text = toolText[label];
    if (text == null) return label;
    return tr(text.$1, text.$3);
  }

  String toolTip(String label) {
    final text = toolText[label];
    return text == null ? label : tr(label, text.$2);
  }

  /// Leaves whatever was in hand and takes up a tool.
  void pickTool(VoidCallback onTap) {
    Haptic.tick();
    resetInteraction(to: tool);
    onTap();
    if (mounted) setState(() {});
  }

  Widget basicTool(
      IconData icon, String label, bool selected, VoidCallback onTap) {
    final t = Tokens.of(context);
    return Semantics(
        button: true,
        selected: selected,
        label: toolTip(label),
        child: Tooltip(
            message: toolTip(label),
            child: Material(
                color: selected ? t.ink : softFill(t),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => pickTool(onTap),
                    child: SizedBox(
                        // Seven tools fit a phone row at 45 wide.
                        width: math.max(
                            phoneTools ? 45 : 52,
                            MediaQuery.textScalerOf(context).scale(11) *
                                    (toolLabel(label).length *
                                        (isWestern ? 0.62 : 1.0)) +
                                14),
                        height: math.max(50,
                            MediaQuery.textScalerOf(context).scale(11) + 38),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(icon,
                                  size: 21, color: selected ? t.panel : t.ink),
                              const SizedBox(height: 3),
                              Text(toolLabel(label),
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: selected ? t.panel : t.ink,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w500))
                            ]))))));
  }

  /// Usual sizes to start from, metres (width, depth).
  static const roomSizes = {
    RoomType.living: (4.5, 5.0),
    RoomType.bedroom: (3.6, 4.0),
    RoomType.kitchen: (3.0, 3.6),
    RoomType.bathroom: (1.8, 2.4),
    RoomType.dining: (3.0, 3.6),
    RoomType.hall: (2.0, 2.4),
    RoomType.corridor: (1.2, 3.0),
    RoomType.storage: (1.5, 2.0),
    RoomType.boiler: (2.0, 2.5),
    RoomType.custom: (3.0, 3.0),
  };

  OpeningKind? draggingNewOpening;

  /// The dragged door or window floats above the finger so the snapped
  /// preview on the wall stays visible. Its arrow tip, not the finger, is
  /// where it lands.
  static const openingDragAnchor = Offset(36, 104);
  static const openingDropPoint = Offset(36, 76);

  /// The room the furniture panel was opened from; null from the bar.
  String? furnishRoomId;

  /// What "furnish" last put in, while it is still the last thing done.
  ({
    List<String> rooms,
    int variant,
    bool replace,
    List<FurnitureItem> all
  })? furnished;

  /// The kind of opening last picked, this time in the editor.
  OpeningKind? lastOpening;

  /// Where in the stamp the finger holds it, from its lower left corner.
  Offset stampGrab = Offset.zero;

  /// The stamp is a stair, not a room; with [movingStairId] one that is
  /// already there, being put somewhere else or given another size.
  bool stampStair = false;
  String? movingStairId;

  /// Whether the floor underneath shows through the plan of this one.
  bool showBelow = true;

  Offset? downPoint;

  /// Screen point of a finger that is dragging a wall, door, room edge or
  /// piece of furniture: a magnifier shows what the finger covers.
  Offset? loupeAt;
  final planSheetKey = GlobalKey();
  int get floorIndex => editor.floorIndex;
  set floorIndex(int value) => editor.floorIndex = value;
  RoomType brush = RoomType.living;
  bool erase = false;
  bool get dirty => editor.dirty;
  bool get saving => editor.saving;
  SaveStatus get status => editor.status;
  final stroke = <Cell>[];
  final pointers = <int>{};
  bool cancelledStroke = false;
  Offset? lastPoint;
  ResolvedAxis? draggingAxis;
  OpeningPlacement? draggingOpening;
  Map<String, dynamic>? dragArguments;
  String? dragKind;
  bool dragged = false;
  bool dragAttempted = false;
  bool dragValid = false;
  Floor get floor => editor.floor;

  UndoableDesignState get presentState => editor.presentState;
  @override
  void initState() {
    super.initState();
    canvasTransform.addListener(onCanvasTransformChanged);
    if (widget.initialView3d) tab = 'ext';
    if (widget.initialTab == 'send') {
      // Opened to be sent out: the plan, with the ways to send it.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) exportOptions();
      });
    } else if (widget.initialTab == 'compare') {
      // Opened to be compared: the quantities, and which design with.
      tab = 'qty';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) chooseCompare();
      });
    } else if (widget.initialTab != null && widget.initialTab != 'next') {
      tab = widget.initialTab!;
    }
    if (widget.compareWithId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) loadCompare(widget.compareWithId!);
      });
    }
    editor = EditorController(
        document: widget.entry.document,
        store: widget.store,
        projectId: widget.entry.id,
        onFirstSaveFailure: () => notify(tr3(
            '没能保存，请检查存储空间',
            'Сақталмады, жадты тексеріңіз',
            'Не удалось сохранить. Проверьте место',
            "Couldn't save. Check storage space",
            ky: 'Сакталган жок. Эстутумду текшериңиз',
            uz: 'Saqlanmadi. Xotirani tekshiring')))
      ..addListener(onEditorChanged);
    LastOpenProject.write(widget.entry.id);
    derive();
    if (widget.initialTab == 'next') openNextStep();
    loadTraces();
    if (widget.initialTool == 'drawWall') startWallDrawing();
    if (widget.initialTool == 'wallContext') {
      final wall =
          base.wallSegments.firstWhere((w) => w.axis.kind != 'boundary');
      final point = wall.axis.dir == AxisDir.H
          ? Offset(
              (wall.start.pos + wall.end.pos) / 2, wall.axis.pos.toDouble())
          : Offset(
              wall.axis.pos.toDouble(), (wall.start.pos + wall.end.pos) / 2);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => showWallContext(wall, point));
      });
    }
    WidgetsBinding.instance.addObserver(this);
  }

  /// Opened to do the next thing: its page, with the place marked.
  void openNextStep() {
    final doc = history.present;
    final next = nextStep(doc, findingsOf(doc, derived));
    if (next == null) return;
    tab = next.tab;
    // The region and the prices are set there on a phone.
    if (tab == 'cost') costOpen = 'basis';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      listPro(tab);
      if (next.areas.isEmpty) return;
      if (tab == 'site') {
        locateOnSite(next.areas);
      } else {
        locate(next.floorId, next.areas, foundation: next.foundation);
      }
    });
  }

  double lastCanvasZoom = 1;

  /// Ticks when the zoom changes: only the plan canvas listens, so a pinch
  /// rebuilds the drawing (grip and label sizes) and not the whole editor.
  final canvasZoomChanged = ValueNotifier<double>(1);

  /// A pure pan only moves the cached drawing. A zoom change rebuilds the
  /// plan canvas alone; the whole editor is rebuilt only while something
  /// outside the canvas follows the view (the wall menu, the loupe).
  void onCanvasTransformChanged() {
    if (!mounted) return;
    final zoom = canvasZoom;
    final follows = menuWall != null && !phone || loupeAt != null;
    if (zoom == lastCanvasZoom && !follows) return;
    lastCanvasZoom = zoom;
    if (follows) {
      setState(() {});
    } else {
      canvasZoomChanged.value = zoom;
    }
  }

  void derive() {
    editor.derive();
    if (wallTrial?.floorId != floor.id) wallTrial = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) save();
  }

  @override
  void dispose() {
    LastOpenProject.write(null);
    wallHoldTimer?.cancel();
    changeNoteTimer?.cancel();
    dragCostTimer?.cancel();
    flashTimer?.cancel();
    previewTimer?.cancel();
    costHeld.dispose();
    quoteScroll.dispose();
    quoteOpen.dispose();
    quoteGoTo.dispose();
    canvasTransform.removeListener(onCanvasTransformChanged);
    canvasTransform.dispose();
    canvasZoomChanged.dispose();
    costDrag.dispose();
    pulse.dispose();
    editor
      ..removeListener(onEditorChanged)
      ..dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> save() => editor.save();

  /// The save state changed on its own.
  void onEditorChanged() {
    if (mounted) setState(() {});
  }

  void changed() {
    wallTrial = null;
    focus = null;
    if (highlights.isNotEmpty) flash(const []);
    derive();
    showVoiceChange();
    editor.markChanged();
  }

  void cancelDrag() {
    wallHoldTimer?.cancel();
    if (pointers.isNotEmpty) cancelledStroke = true;
    spatialStart = null;
    spatialEnd = null;
    spatialPreview = null;
    downPoint = null;
    if (tool == EditorTool.drawWall && drawingStrokeActive) {
      drawingOrigin = drawingBefore;
    }
    drawingStrokeActive = false;
    drawingBefore = null;
    drawingEnd = null;
    spatialError = null;
    wallGrip = null;
    editPreviewStart = null;
    editPreviewEnd = null;
    editDown = null;
    editCommand = null;
    editArgs = null;
    drawConnected = false;
    lastWallSnap = null;
    bodySideways = null;
    alignGuide = null;
    resetPreview();
    spatialDocument = null;
    spatialBase = null;
    draggingAxis = null;
    draggingOpening = null;
    dragArguments = null;
    dragKind = null;
    dragged = false;
    dragAttempted = false;
    dragValid = false;
    roomSide = null;
    furnitureDraft = null;
    furnitureGrip = null;
    furnitureDown = null;
    utilityDraft = null;
    utilityDown = null;
    derive();
  }

  /// Leaves everything transient: the gesture in progress and its preview,
  /// the selection, the wall menu and the tool's mode, and goes back to
  /// browsing. Every way out of what the user was doing (another tab,
  /// another floor, Esc on a tool, a new tool) goes through here, so no
  /// tool's state outlives it.
  void resetInteraction({EditorTool to = EditorTool.browse}) {
    cancelDrag();
    clearSelection();
    clearWallSelection();
    spatialDocument = null;
    spatialBase = null;
    spatialError = null;
    spatialStart = null;
    spatialEnd = null;
    spatialPreview = null;
    placementHint = null;
    placingFurniture = null;
    placingUtility = null;
    placingOpening = null;
    openingDrop = null;
    rejectedOpening = null;
    measurePoints = [];
    roomStamp = null;
    stampStair = false;
    movingStairId = null;
    drawingOrigin = null;
    drawingEnd = null;
    placingWallStart = false;
    wallFromAdjust = false;
    tool = to;
  }

  void sample(Offset p, Size size) {
    final painter = interactionPainter();
    final x = painter.worldPoint(p, size).x;
    final y = painter.worldPoint(p, size).y;
    final i = base.axes.v.indexWhere((a) => a.pos > x) - 1;
    final j = base.axes.h.indexWhere((a) => a.pos > y) - 1;
    if (i >= 0 && j >= 0 && i < base.axes.nx && j < base.axes.ny) {
      final c = Cell(i, j);
      if (!stroke.contains(c)) stroke.add(c);
    }
  }

  void record(Offset p, Size size) {
    if (lastPoint != null) {
      final delta = p - lastPoint!;
      final steps = math.max(1, (delta.distance / 3).ceil());
      for (var i = 1; i <= steps; i++) {
        sample(lastPoint! + delta * (i / steps), size);
      }
    } else {
      sample(p, size);
    }
    lastPoint = p;
  }

  /// Forget a start point or selection that the document no longer has.
  void dropStaleWallState() {
    clearWallSelection();
    drawingEnd = null;
    final seed = drawingOrigin;
    if (seed != null &&
        !base.wallSegments.any((w) =>
            (w.axis.dir == AxisDir.H ? seed.dy : seed.dx) == w.axis.pos &&
            (w.axis.dir == AxisDir.H ? seed.dx : seed.dy) >= w.start.pos &&
            (w.axis.dir == AxisDir.H ? seed.dx : seed.dy) <= w.end.pos)) {
      drawingOrigin = null;
    }
  }

  /// Every delete of one thing is done at once and offers it back.
  void saidDeleted(String what) => notify(
      tr3('已删除$what', '$what жойылды', 'Удалено: $what', 'Deleted: $what',
          ky: 'Өчүрүлдү: $what', uz: 'Oʻchirildi: $what'),
      undo: undo);

  /// The command behind each recent step, with the design it made; and
  /// behind each step undone, with the design it was undone to. A step
  /// that is not the one on top (made some other way) is named from what
  /// changed instead.
  final steps = <({HouseDocument doc, String kind})>[];
  final undone = <({HouseDocument doc, String kind})>[];

  /// Says what an undo or redo changed, and shows where on the plan.
  void sayStep(HouseDocument was, String fallback, {bool redo = false}) {
    final from = redo ? undone : steps;
    final to = redo ? steps : undone;
    final top = from.lastOrNull;
    final kind = top != null && identical(top.doc, was) ? top.kind : null;
    if (kind != null) {
      from.removeLast();
      to.add((doc: history.present, kind: kind));
    } else {
      from.clear();
    }
    final note = stepNote(was, history.present, kind: kind, redo: redo);
    notify(note?.text ?? fallback);
    if (note == null || tab != 'plan') return;
    final away = note.floorId != null && note.floorId != floor.id;
    if (note.area != null || away) {
      locate(note.floorId ?? floor.id, [if (note.area case final a?) a]);
    }
  }

  void undo() {
    if (!history.canUndo) return;
    Haptic.tap();
    final was = history.present;
    setState(() {
      cancelDrag();
      editor.undo();
      changeNote = null;
      costWas = null;
      changeWas = null;
      changed();
      dropStaleWallState();
      if (tool == EditorTool.editWall) {
        tool = EditorTool.browse;
      }
    });
    sayStep(
        was,
        tr3('已撤销上一步', 'Соңғы әрекет болдырылмады',
            'Последнее действие отменено', 'Last action undone',
            ky: 'Акыркы аракет жокко чыгарылды',
            uz: 'Oxirgi amal bekor qilindi'));
  }

  void redo() {
    if (!history.canRedo) return;
    Haptic.tap();
    final was = history.present;
    setState(() {
      cancelDrag();
      editor.redo();
      changeNote = null;
      costWas = null;
      changeWas = null;
      changed();
      dropStaleWallState();
      if (tool == EditorTool.editWall) {
        tool = EditorTool.browse;
      }
    });
    sayStep(
        was,
        tr3('已重做', 'Қайталанды', 'Действие повторено', 'Action redone',
            ky: 'Аракет кайра аткарылды', uz: 'Amal qayta bajarildi'),
        redo: true);
  }

  /// Sets a floor's height and says at once when a stair no longer fits
  /// it, rather than only on the checks page.
  void setFloorHeight(String floorId, int value) {
    Set<String> unfit() => {
          for (final f in derived.floors)
            for (final s in f.stairs)
              if (!s.fits) s.stairId
        };
    final before = unfit();
    if (action('SetFloorHeight', {'floorId': floorId, 'value': value})
        is! Applied) {
      return;
    }
    if (unfit().difference(before).isEmpty) return;
    notify(
        tr3(
            '这个层高楼梯放不下。把楼梯间加大，或者把层高改低。',
            'Бұл биіктікке баспалдақ сыймайды. Баспалдақ орнын үлкейтіңіз не биіктікті азайтыңыз.',
            'При такой высоте лестница не помещается. Увеличьте место под лестницу или уменьшите высоту.',
            "The stairs don't fit this height. Give them more room or lower the floor.",
            ky: 'Бул бийиктикке тепкич батпайт. Тепкичке орун көбөйтүңүз же бийиктикти азайтыңыз.',
            uz: 'Bu balandlikka zinapoya sigʻmaydi. Zinapoyaga joy koʻpaytiring yoki balandlikni pasaytiring.'),
        undo: undo);
  }

  /// Runs a design command and returns what came of it. A failure is
  /// shown to the user unless [quiet], for callers that report it
  /// themselves.
  CommandResult action(String kind, Map<String, dynamic> args,
      {bool quiet = false}) {
    final result = editor.run(kind, args);
    if (result is Applied) {
      final before = derived;
      final was = history.present;
      final notes = phone && (tab == 'plan' || tab == 'cost');
      final earlier = notes ? estimate : null;
      final cost = earlier?.total ?? 0;
      final priced = tab == 'cost' ? earlier : null;
      setState(() {
        if (editor.commitState(result.newState)) {
          changed();
          if (notes) {
            noteChange(before, cost);
            keepQuoteWas(was, earlier!);
            costWas = changeNote == null ? null : priced;
            changeWas =
                changeNote == null || (estimate.total - cost).abs() < 1000
                    ? null
                    : earlier;
          }
          if (onlySiteRecords(was, history.present)) {
            // No step of undo: the last one is still the one on top.
            if (steps.lastOrNull case final top? when identical(top.doc, was)) {
              steps.last = (doc: history.present, kind: top.kind);
            }
          } else {
            steps.add((doc: history.present, kind: kind));
            if (steps.length > 200) steps.removeAt(0);
            undone.clear();
          }
        }
      });
      if (!quiet &&
          !warnBig(was) &&
          kind != 'MoveFurnitureIn' &&
          !warnPressed(was) &&
          kind.endsWith('DrawnWall')) {
        warnNoDoor(was, before);
      }
    } else if (!quiet) {
      final blocked =
          result is Rejected ? openingInTheWay(result.objectIds) : null;
      final message = blocked?.$1 ??
          (result is Rejected
              ? result.message
              : (result as NeedsResolution).conflict.message);
      if (blocked != null) flash([blocked.$2], brief: true);
      notify(message);
    }
    return result;
  }

  /// A house bigger than homes usually are: a side over 30 m, or over
  /// 600 ㎡ a floor.
  static bool bigHouse(int w, int d) =>
      w > 30000 || d > 30000 || w * d > 600000000;

  /// Set while a size already asked about is applied.
  bool bigAsked = false;

  /// The value nearest [want], going from [from] (which works), that
  /// [works] still takes, to 10 mm; [from] itself when nothing past it does.
  static int nearestThatWorks(int from, int want, bool Function(int) works) {
    if (from == want || works(want)) return want;
    var good = from;
    var bad = want;
    while ((bad - good).abs() > 10) {
      final mid = (good + bad) ~/ 2;
      if (works(mid)) {
        good = mid;
      } else {
        bad = mid;
      }
    }
    return good;
  }

  /// The first of [ids] that is a door or window on this house, said by
  /// the rooms it is between, and where it is: what stands in the way of
  /// an edit, so the one refused knows what to move.
  (String, PlanRect)? openingInTheWay(List<String> ids) {
    for (final id in ids) {
      for (var i = 0; i < history.present.floors.length; i++) {
        final g = derived.floors[i];
        final p = g.openings.where((p) => p.opening.id == id).firstOrNull;
        if (p == null) continue;
        final rooms = {
          for (final r in history.present.floors[i].rooms) r.id: r
        };
        final names = <String>{
          for (final e in g.base.edgesOnAxis(p.axis.id))
            if (e.start.pos < p.end && p.start < e.end.pos)
              for (final c in [e.negative, e.positive])
                if (rooms[g.base.owners[c]] case final room?)
                  displayRoomName(room)
        }.toList();
        final kind = openingName(p.opening);
        final where = switch (names.length) {
          0 => kind,
          1 => tr3('「${names[0]}」的$kind', '«${names[0]}» бөлмесінің $kind',
              '$kind в «${names[0]}»', 'the $kind of the ${names[0]}',
              ky: '«${names[0]}» бөлмөсүнүн $kind',
              uz: '“${names[0]}” xonasining $kind'),
          _ => tr3(
              '「${names[0]}」和「${names[1]}」之间的$kind',
              '«${names[0]}» мен «${names[1]}» арасындағы $kind',
              '$kind между «${names[0]}» и «${names[1]}»',
              'the $kind between the ${names[0]} and the ${names[1]}',
              ky: '«${names[0]}» менен «${names[1]}» ортосундагы $kind',
              uz: '“${names[0]}” va “${names[1]}” orasidagi $kind'),
        };
        final u = (p.start + p.end) / 2;
        final c = p.axis.pos.toDouble();
        final half = (p.end - p.start) / 2;
        final at = p.axis.dir == AxisDir.H
            ? PlanRect(u - half, c - 200, u + half, c + 200)
            : PlanRect(c - 200, u - half, c + 200, u + half);
        return (
          tr3(
              '会碰到$where，先挪开它或少改一点',
              '$where кедергі болады: оны жылжытыңыз не азырақ өзгертіңіз',
              'Мешает $where: передвиньте её или измените меньше',
              'It would hit $where; move that first or change less',
              ky: '$where тоскоол болот: аны жылдырыңыз же азыраак өзгөртүңүз',
              uz: '$where xalaqit beradi: uni suring yoki kamroq oʻzgartiring'),
          at
        );
      }
    }
    return null;
  }

  Offset? drawingOrigin;
  Offset? drawingEnd;

  String? selectedDrawnId;
  BoundaryAnchor? selectedDrawnAnchor;
  Offset? editStart;
  Offset? editEnd;
  Offset? editPreviewStart;
  Offset? editPreviewEnd;
  Offset? editDown;
  WallGrip? wallGrip;

  /// Command and arguments of the wall edit being previewed, so release
  /// commits exactly what the preview showed.
  String? editCommand;
  Map<String, dynamic>? editArgs;

  /// Current single-finger gesture in the wall tools: 'draw' from a plus,
  /// 'edit' on the selected wall, 'tap' until it moves, then 'pan'.
  WallGesture? wallGesture;
  Offset? gestureScreen;
  bool drawConnected = false;

  /// The last snap of the wall end being drawn or dragged, so the next
  /// move of the same stroke can hold on to it.
  WallEndSnap? lastWallSnap;

  /// Whether the wall being dragged by its middle moves sideways (true) or
  /// slides along its line (false); null until the drag picks one.
  bool? bodySideways;

  /// Dashed alignment guide for the end being dragged (world mm).
  (Offset, Offset)? alignGuide;

  /// The last joint a drawn wall snapped onto (world mm), and how many
  /// joints this editor has seen, which keys its [SnapPulse].
  (Offset?, int) snapPulse = (null, 0);

  /// Rooms of the floor last drawn, to notice the stroke that makes one.
  String? roomsFloor;
  Set<String> roomsValue = const {};

  /// Where the last new room is (world mm), and how many there have been.
  (Offset?, int) roomImpact = (null, 0);

  /// Wall whose nearby action menu is open, and the pressed point on it.
  WallSegment? menuWall;
  Offset? menuPoint;
  Size canvasSize = Size.zero;
  bool coachDismissed = false;

  /// Full previews (validation plus the resulting rooms) can take tens of
  /// milliseconds on large plans. The line, grips and length update on every
  /// move; when a preview is slow it runs at most every ~100 ms, once more
  /// when the finger rests, and always before release decides.
  String? previewedKind;
  Map<String, dynamic>? previewedArgs;
  Map<String, dynamic>? pendingArgs;
  String? pendingKind;
  ({String ok, String failed})? pendingText;
  Duration previewCost = Duration.zero;
  final previewClock = Stopwatch();
  Timer? previewTimer;

  Offset? drawingBefore;
  bool placingWallStart = false;
  bool drawingStrokeActive = false;
  bool wallFromAdjust = false;
  Timer? wallHoldTimer;
  Offset? wallHoldScreen;

  /// The figure of the dimension chain being typed over.
  DimensionSpan? editingDimension;

  /// Height the folded selection card takes from the bottom of the plan.
  static const foldedCardHeight = 132.0;

  /// Move the canvas with one finger when a gesture started on nothing
  /// editable. Keeps part of the house on screen so it cannot get lost.
  /// Where a mouse dragging the plan with its middle or right button was
  /// last; null when none is.
  Offset? mousePan;

  /// The wall a press in the wall tool landed on, until the finger moves.
  WallSegment? pressedWall;

  /// Whether the active stroke started on a plus (rather than a free start).
  bool strokeFromAttachment = false;

  /// The loose end of the wall just drawn and the way it was heading,
  /// kept while that end is still where the next wall would start.
  ({Offset at, Offset heading})? looseEnd;

  /// The wall a stroke was pulled out of, while its foot may still slide.
  WallSegment? slideHost;

  /// Clear distances along [host] from a new wall at [p] to the walls on
  /// either side of it: the figures the plan will show once it is built.
  (double, double) clearAlong(WallSegment host, double p) {
    final vertical = host.axis.dir == AxisDir.V;
    final c = host.axis.pos.toDouble();
    var lo = host.start.pos.toDouble();
    var hi = host.end.pos.toDouble();
    for (final w in wallsOf(base, const FoundationSpec())) {
      if (w.horizontal != vertical || w.role == WallRole.temporary) continue;
      final r = w.rect;
      final crosses = vertical
          ? r.left <= c + 1 && r.right >= c - 1
          : r.bottom <= c + 1 && r.top >= c - 1;
      if (!crosses) continue;
      final a = vertical ? r.bottom : r.left;
      final b = vertical ? r.top : r.right;
      if (b <= p && b > lo) lo = b;
      if (a >= p && a < hi) hi = a;
    }
    final half = history.present.defaults.innerWallThickness / 2;
    return (p - half - lo, hi - p - half);
  }

  String? slideNote;

  MouseCursor canvasCursor = MouseCursor.defer;

  @override
  Widget build(BuildContext context) => PerfMeter(child: buildPage(context));
}
