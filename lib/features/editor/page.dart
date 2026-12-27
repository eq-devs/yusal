import 'package:yusal/features/shared/ui/components.dart' show SettingsRow;
import 'package:yusal/features/shared/ui/toast.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show confirmDialog;
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:yusal/features/editor/engine/render2d/trace_underlay.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/drawn_wall_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/changed_places.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_snap.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/history/design_history.dart';
import 'package:yusal/features/editor/engine/core/commands/delete_axis.dart';
import 'package:yusal/features/editor/engine/core/commands/house_layout.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/widgets/scene_peek.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/render2d/project_preview.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/storage/house_import.dart';
import 'package:yusal/service/storage/last_open.dart';
import 'package:yusal/features/editor/widgets/footprint_sketch.dart';
import 'package:yusal/features/editor/widgets/wall_length_dialog.dart';
import 'package:yusal/features/editor/widgets/perf_meter.dart';
import 'package:yusal/features/editor/widgets/dock_sheet.dart';
import 'package:yusal/features/shared/motion/sheet_scroll.dart';
import 'package:yusal/features/editor/util/next_step.dart';
import 'package:yusal/features/editor/util/undo_note.dart';
import 'package:yusal/features/editor/util/wall_attachment_points.dart';
import 'package:yusal/features/editor/util/wall_snap.dart';
import 'package:yusal/features/editor/widgets/drawings_page.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/utils/image_bytes.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/sun_day.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/design_summary.dart';
import 'package:yusal/features/editor/engine/core/commands/extras_commands.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render2d/section_painters.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/editor/repository/share_repository.dart';
import 'package:yusal/features/editor/widgets/builder_links_page.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/utility_plan.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render2d/site_plan_painter.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/actions/design.dart';
import 'package:yusal/features/voice/actions/engine.dart';
import 'package:yusal/features/voice/actions/houses.dart';
import 'package:yusal/features/voice/model/scene.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/features/editor/model/house_wish.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart'
    show attempt, pushPage, requireLogin, toast;
import 'package:yusal/localization/l10n.dart' show failureText;
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/service/api/api_failure.dart';

part 'widgets/roof_picker.dart';
part 'widgets/exterior_picker.dart';
part 'widgets/basement_card.dart';
part 'widgets/balcony_sheet.dart';
part 'widgets/chimney_sheet.dart';
part 'widgets/trace_sheet.dart';
part 'widgets/header.dart';
part 'widgets/wall_card.dart';
part 'widgets/phone_layout.dart';
part 'widgets/plan_dock.dart';
part 'tabs/plan.dart';
part 'widgets/selection_cards.dart';
part 'tools/furniture.dart';
part 'tabs/other.dart';
part 'tabs/scene.dart';
part 'widgets/scene_dock.dart';
part 'pages/home.dart';
part 'widgets/start_sheet.dart';
part 'widgets/compare_card.dart';
part 'tabs/builder_link.dart';
part 'tabs/cost.dart';
part 'tabs/cost_phone.dart';
part 'tabs/heat.dart';
part 'tabs/site.dart';
part 'tabs/build.dart';
part 'tools/utility.dart';
part 'tools/outline.dart';
part 'widgets/dialogs.dart';
part 'tools/wall.dart';
part 'tools/voice_wall_preview.dart';
part 'tools/drag.dart';
part 'tools/stair.dart';
part 'tools/picking.dart';
part 'tools/pointer.dart';
part 'tools/room_side.dart';
part 'widgets/cost_panel.dart';
part 'widgets/cost_tools.dart';
part 'widgets/market_prices.dart';
part 'widgets/plan_canvas.dart';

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
  ConsumerState<HouseEditor> createState() => _HouseEditorState();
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

/// The open design's state on disk. An edit makes it unsaved; a save
/// leaves it saved (or saved with the project index still to repair), or
/// unsaved again when it changed meanwhile, or failed, which retries every
/// five seconds until a save works.
enum _SaveStatus {
  saved('已保存'),
  indexPending('已保存，索引待恢复'),
  unsaved('未保存'),
  failed('保存失败');

  const _SaveStatus(this.label);

  /// What screen readers are told, as before.
  final String label;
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

class _HouseEditorState extends ConsumerState<HouseEditor>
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
        if (_wallTrial != null) 'pending wall preview: ${_wallTrial!.token}'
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
    _confirmableToken = _wallTrial?.token;
    history.beginGroup();
  }

  @override
  void endUndoGroup() {
    _inVoiceTurn = false;
    _beforeVoice = null;
    history.endGroup();
  }

  @override
  void replaceDesign(HouseDocument doc) {
    setState(() {
      cancelDrag();
      clearSelection();
      if (history.commit(
          composeDocument(history.present.meta, extractDesignState(doc)))) {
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

  _WallTrial? _wallTrial;
  bool _inVoiceTurn = false;
  String? _confirmableToken;

  /// The design as it was when the assistant's turn began.
  HouseDocument? _beforeVoice;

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

  late final DesignHistory history;
  late FloorBase base;
  late DerivedHouse derived;

  /// The price list of the design's region and what it was read for.
  PriceBook? priceBook;
  String? priceBookKey;

  // The estimate shown beside the plan, worked out once per change.
  HouseDocument? costChipFor;

  /// The language [costChip] was written in: a switch writes it again.
  AppLang? costChipLang;
  String costChip = '';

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
  String? selectedRoomId;
  String? selectedOpeningId;
  String? selectedFurnitureId;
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
  (HouseDocument, PriceBook?, Currency, CostEstimate)? estimateCache;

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

  /// Each kept plan costed at today's prices, for the house and the
  /// price book it was worked out with (see [_CostTools.costPlanToday]).
  final costPlanNow =
      <String, (HouseDocument, PriceBook?, SavedPlan, SavedPlan)>{};
  bool costHow = false;
  bool costHintSeen = false;

  /// The building stage the cost view plays up to, or null for the
  /// finished house.
  int? costStage;

  /// What a phone's cost page has open: `part:` and its key, or 'basis'
  /// (the prices); null for the whole house.
  String? costOpen;

  /// The question a phone's cost page answers: 'parts' (where the money
  /// goes), 'stage' (when it is paid) or 'list' (what to buy).
  String costLens = 'parts';

  /// The building stage looked at under 'stage'; null for the first.
  String? costStep;

  /// Whether the house stands taken apart there, and whether it has been
  /// seen whole once, so that it comes apart before the eyes.
  bool costApart = true;
  bool costEntered = false;

  /// Whether the sheet under the house is pulled up to show every part.
  bool costUp = false;

  /// The house builds itself once, the first time the stages are asked
  /// for; this is that showing, and whether it has been given.
  Timer? costPlay;
  bool costPlayed = false;

  /// The stage the shopping list is narrowed to.
  String? shoppingStage;

  /// What the house would cost built other ways, the plans kept on this
  /// device (null until loaded) and the one open.
  CostChoicesCache? costChoicesCache;
  List<SavedPlan>? costPlans;
  String? costPlanOpen;

  /// Where the walk-through starts; a new token moves the walker there.
  ({int floorIndex, double x, double y, double yaw, int token})? walkStart;
  late final AnimationController pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));
  final barsKey = GlobalKey();

  void update(VoidCallback fn) => setState(fn);

  /// The ten pages in the order of their three groups.
  List<(String, String)> get editorTabs => [
        (
          'plan',
          tr3('2D 平面', '2D жоспар', '2D-план', '2D plan',
              ky: '2D план', uz: '2D reja')
        ),
        (
          'site',
          tr3('宅基地', 'Учаске', 'Участок', 'Site', ky: 'Участок', uz: 'Uchastka')
        ),
        (
          'iss',
          tr3('问题清单', 'Мәселелер тізімі', 'Список замечаний', 'Issue list',
              ky: 'Маселелер тизмеси', uz: 'Muammolar roʻyxati')
        ),
        (
          'ext',
          tr3('3D 外观', '3D сыртқы көрініс', '3D-вид снаружи', '3D exterior',
              ky: '3D сырткы көрүнүш', uz: '3D tashqi koʻrinish')
        ),
        (
          'walk',
          tr3('室内漫游', 'Ішкі серуен', 'Прогулка по дому',
              'Walk through the house',
              ky: 'Үйдүн ичин кыдыруу', uz: 'Uy ichini aylanish')
        ),
        (
          'cost',
          tr3('预算', 'Смета', 'Смета', 'Estimate', ky: 'Смета', uz: 'Smeta')
        ),
        (
          'qty',
          tr3('门窗与工程量', 'Есік-терезе және көлем', 'Проёмы и объёмы работ',
              'Openings and quantities',
              ky: 'Эшик-терезе жана көлөмдөр', uz: 'Eshik-derazalar va hajmlar')
        ),
        (
          'build',
          tr3('施工进度', 'Құрылыс кестесі', 'График строительства',
              'Build schedule',
              ky: 'Курулуш графиги', uz: 'Qurilish jadvali')
        ),
        (
          'det',
          tr3('构造细节', 'Құрылым бөлшектері', 'Детали конструкции',
              'Construction details',
              ky: 'Конструкция деталдары', uz: 'Konstruksiya tafsilotlari')
        ),
        (
          'heat',
          tr3('保温采暖', 'Жылу', 'Тепло', 'Heating', ky: 'Жылытуу', uz: 'Isitish')
        ),
      ];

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

  String get proPagesLabel => tr3('专业页面', 'Кәсіби беттер',
      'Профессиональные страницы', 'Professional pages',
      ky: 'Кесипкөй барактар', uz: 'Professional sahifalar');

  String get proPagesHint => tr3(
      '门窗与工程量、施工进度、构造细节、保温采暖',
      'Есік-терезе мен көлем, кесте, құрылым, жылу',
      'Проёмы и объёмы, график, конструкция, тепло',
      'Openings and quantities, schedule, construction, heating',
      ky: 'Эшик-терезе жана көлөм, график, конструкция, жылуулук',
      uz: 'Eshik-deraza va hajm, jadval, konstruksiya, issiqlik');

  /// Whether the professional pages are listed.
  bool get proPages => ref.read(settingsProvider).pro;

  /// The pages a row or a list offers. The issue list is not one of them:
  /// it is reached from the hint on the plan and from "design check".
  bool listedTab(String key) =>
      key != 'iss' && (proPages || !proTabs.contains(key));

  /// The listed pages of [group].
  List<String> tabsOf(String group) =>
      [for (final key in tabGroups[group]!) if (listedTab(key)) key];

  /// The listed page that stands for the open one: the plan while its
  /// issue list is open.
  String get listedTabNow => tab == 'iss' ? 'plan' : tab;

  /// Turn the professional pages on or off. Turning them off while one is
  /// open returns to the estimate, the page they sit beside.
  void setProPages(bool on) {
    ref.read(settingsProvider.notifier).setPro(on);
    if (!on && proTabs.contains(tab)) {
      lastInGroup.remove('build');
      showTab('cost');
    }
  }

  String get tabGroup =>
      tabGroups.entries.firstWhere((e) => e.value.contains(tab)).key;

  /// The page last open in each group; its group button returns there.
  final lastInGroup = <String, String>{};

  /// Asked for by name (a link on another page, the voice): the
  /// professional pages are listed from then on.
  void _listPro(String value) {
    if (proTabs.contains(value) && !ref.read(settingsProvider).pro) {
      ref.read(settingsProvider.notifier).setPro(true);
    }
  }

  @override
  void showTab(String value) {
    if (value == tab) return;
    budgetDetailsOpen = false;
    modelFromBudget = false;
    costOpen = null;
    _listPro(value);
    _wallTrial = null;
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

  Widget tabBody(bool wide) => switch (tab) {
        'plan' => planTab(wide),
        'ext' || 'walk' => sceneTab(wide),
        'site' => siteTab(wide),
        'det' => detailsTab(wide),
        'heat' => heatTab(wide),
        'qty' => quantitiesTab(wide),
        'cost' => costTab(wide),
        'build' => buildTab(wide),
        _ => issuesTab(wide),
      };

  /// Pieces of furniture picked together ("pick several"): moved and
  /// deleted as one. Empty when one thing at a time is picked.
  final pickedFurniture = <String>{};

  void clearSelection() {
    pickedFurniture.clear();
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

  String openingName(Opening o) => switch (o) {
        DoorOpening() =>
          tr3('门', 'есік', 'дверь', 'door', ky: 'эшик', uz: 'eshik'),
        WindowOpening() =>
          tr3('窗', 'терезе', 'окно', 'window', ky: 'терезе', uz: 'deraza'),
        SlidingOpening() => tr3(
            '推拉门', 'сырғымалы есік', 'раздвижная дверь', 'sliding door',
            ky: 'жылма эшик', uz: 'surma eshik')
      };

  Map<OpeningKind, String> get openingNames => {
        OpeningKind.door:
            tr3('门', 'есік', 'дверь', 'door', ky: 'эшик', uz: 'eshik'),
        OpeningKind.window:
            tr3('窗', 'терезе', 'окно', 'window', ky: 'терезе', uz: 'deraza'),
        OpeningKind.sliding: tr3(
            '推拉门', 'сырғымалы есік', 'раздвижная дверь', 'sliding door',
            ky: 'жылма эшик', uz: 'surma eshik')
      };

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

  void startOpening(OpeningKind kind) {
    placingOpening = kind;
    tool = EditorTool.placeOpening;
    placementHint = phone
        ? tr3('点一下墙面放置', 'Қабырғаны басып қойыңыз',
            'Нажмите на стену, чтобы поставить', 'Tap a wall to place it',
            ky: 'Коюу үчүн дубалды басыңыз', uz: 'Joylash uchun devorga bosing')
        : tr3(
            '点一下墙面放置，也可以从工具栏直接拖入',
            'Қабырғаны басып қойыңыз, не құралдар жолынан сүйреп әкеліңіз',
            'Нажмите на стену, чтобы поставить, или перетащите с панели инструментов',
            'Tap a wall to place it, or drag it from the toolbar',
            ky: 'Коюу үчүн дубалды басыңыз же аспаптар тилкесинен сүйрөп келиңиз',
            uz: 'Joylash uchun devorga bosing yoki asboblar panelidan sudrab keling');
  }

  Widget openingTool(OpeningKind kind, IconData icon, String label) {
    final button = basicTool(
        icon,
        label,
        tool == EditorTool.placeOpening && placingOpening == kind,
        () => startOpening(kind));
    return Draggable<OpeningKind>(
        data: kind,
        // Sideways swipes scroll the tool row; dragging up takes the item.
        affinity: Axis.vertical,
        dragAnchorStrategy: (_, __, ___) => openingDragAnchor,
        feedback: Material(
            color: Colors.transparent,
            child: Container(
                width: 72,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(blurRadius: 8, color: Color(0x33000000))
                    ]),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 28),
                  Text(openingNames[kind]!,
                      style: const TextStyle(fontSize: 13)),
                  const Icon(YIcons.arrowDown, size: 16),
                ]))),
        onDragStarted: () => setState(() {
              cancelDrag();
              clearWallSelection();
              draggingNewOpening = kind;
            }),
        onDragEnd: (_) => setState(() {
              draggingNewOpening = null;
              openingDrop = null;
              placementHint = null;
              derive();
            }),
        child: button);
  }

  bool get spatialTool => tool == EditorTool.box || tool == EditorTool.split;

  /// A room of a set size being slid into place: the box tool with the
  /// rectangle given instead of drawn. Null while a rectangle is drawn.
  ({int w, int d})? roomStamp;

  /// Where in the stamp the finger holds it, from its lower left corner.
  Offset stampGrab = Offset.zero;
  bool get stamping => tool == EditorTool.box && roomStamp != null;

  /// The stamp is a stair, not a room; with [movingStairId] one that is
  /// already there, being put somewhere else or given another size.
  bool stampStair = false;
  String? movingStairId;
  bool get stairStamping => stamping && stampStair;

  /// Whether the floor underneath shows through the plan of this one.
  bool showBelow = true;

  /// The stair's width and length typed in; it stays on its corner.
  Future<void> resizeStair(Stair stair) async {
    final at = resolveRect(base.axes, stair.region).rect;
    if (at == null) return;
    final w = await length(
        tr3('楼梯间的宽（米）', 'Баспалдақ орнының ені (м)',
            'Ширина места под лестницу (м)', 'Stair space width (m)',
            ky: 'Тепкич ордунун туурасы (м)', uz: 'Zinapoya joyining eni (m)'),
        at.right - at.left);
    if (w == null || !mounted) return;
    final d = await length(
        tr3('楼梯间的长（米）', 'Баспалдақ орнының ұзындығы (м)',
            'Длина места под лестницу (м)', 'Stair space length (m)',
            ky: 'Тепкич ордунун узундугу (м)',
            uz: 'Zinapoya joyining uzunligi (m)'),
        at.top - at.bottom);
    if (d == null || !mounted) return;
    startStairStamp(moving: stair, size: (w: w, d: d));
    setState(
        () => setStamp(at.left.toDouble(), at.bottom.toDouble(), reach: 0));
  }

  /// Puts the stamp's lower left corner near ([x], [y]): inside the house,
  /// on a wall line when one is close, else on the 100 mm grid.
  void setStamp(double x, double y, {double reach = 250}) {
    final s = roomStamp!;
    final fp = history.present.footprint;
    int place(double low, int length, int extent, List<ResolvedAxis> axes) {
      final v = low.round().clamp(0, math.max(0, extent - length));
      for (final a in axes) {
        if ((a.pos - v).abs() < reach) return a.pos;
      }
      for (final a in axes) {
        if ((a.pos - (v + length)).abs() < reach) return a.pos - length;
      }
      return ((v / 100).round() * 100).clamp(0, math.max(0, extent - length));
    }

    final left = place(x, s.w, fp.width, base.axes.v);
    final bottom = place(y, s.d, fp.depth, base.axes.h);
    spatialStart = Offset(left.toDouble(), bottom.toDouble());
    spatialEnd = Offset((left + s.w).toDouble(), (bottom + s.d).toDouble());
    spatialPreview = PlanRect(
        spatialStart!.dx, spatialStart!.dy, spatialEnd!.dx, spatialEnd!.dy);
    validateSpatialPreview();
    if (spatialError == null) placementHint = null;
  }

  /// Starts sliding a [type] room of [w] × [d] mm, first in the corner
  /// asked for, or the first corner where it fits.
  void startStamp(RoomType type, int w, int d, String corner) {
    final fp = history.present.footprint;
    setState(() {
      clearSelection();
      clearWallSelection();
      view3d = false;
      tool = EditorTool.box;
      brush = type;
      stampStair = false;
      movingStairId = null;
      roomStamp = (w: w, d: d);
      // At the corner asked for, or the nearest place to it that works;
      // never off to another corner. Where nothing near it works, it
      // stays in that corner and says why.
      final x0 = corner.endsWith('l') ? 0.0 : (fp.width - w).toDouble();
      final y0 = corner.startsWith('b') ? 0.0 : (fp.depth - d).toDouble();
      final sx = corner.endsWith('l') ? 1 : -1;
      final sy = corner.startsWith('b') ? 1 : -1;
      const steps = [0, 300, 600, 1200, 2000];
      final tries = [
        for (final i in steps)
          for (final j in steps) (i, j)
      ]..sort((a, b) => (a.$1 + a.$2).compareTo(b.$1 + b.$2));
      var found = false;
      for (final (i, j) in tries) {
        if (x0 + sx * i < 0 || x0 + sx * i + w > fp.width) continue;
        if (y0 + sy * j < 0 || y0 + sy * j + d > fp.depth) continue;
        setStamp(x0 + sx * i, y0 + sy * j);
        if (spatialError == null) {
          found = true;
          break;
        }
      }
      // Nothing near the corner: the nearest corner of a room it fits in,
      // so it lies where it can be put down instead of where it cannot.
      if (!found) {
        final rooms = [
          for (final g in base.roomGeometry)
            for (final r in g.clearRects)
              if (r.right - r.left >= w - stampWalls &&
                  r.top - r.bottom >= d - stampWalls)
                for (final (x, y) in [
                  (r.left, r.bottom),
                  (r.right - w, r.bottom),
                  (r.left, r.top - d),
                  (r.right - w, r.top - d)
                ])
                  (x.clamp(0, math.max(0, fp.width - w)).toDouble(),
                      y.clamp(0, math.max(0, fp.depth - d)).toDouble())
        ]..sort((a, b) => ((a.$1 - x0).abs() + (a.$2 - y0).abs())
            .compareTo((b.$1 - x0).abs() + (b.$2 - y0).abs()));
        for (final (x, y) in rooms) {
          setStamp(x, y);
          if (spatialError == null) {
            found = true;
            break;
          }
        }
      }
      if (!found) setStamp(x0, y0);
    });
    if (spatialPreview != null) reveal(spatialPreview!);
  }

  void cancelStamp() => setState(() {
        roomStamp = null;
        stampStair = false;
        movingStairId = null;
        spatialStart = null;
        spatialEnd = null;
        spatialPreview = null;
        spatialDocument = null;
        spatialBase = null;
        spatialError = null;
        placementHint = null;
        tool = EditorTool.browse;
      });

  /// Builds the room where the stamp lies and shows its card.
  void placeStamp() {
    final r = spatialPreview;
    if (r == null) return;
    if (spatialError != null) {
      notify(spatialError!);
      return;
    }
    final known = {for (final room in floor.rooms) room.id};
    final args = <String, dynamic>{
      'floorId': floor.id,
      'left': r.left.round(),
      'bottom': r.bottom.round(),
      'right': r.right.round(),
      'top': r.top.round(),
      'roomType': brush
    };
    if (stampStair) {
      final moving = movingStairId;
      final before = history.present;
      cancelStamp();
      action('PlaceStair',
          {...args, if (moving != null) 'stairId': moving}..remove('roomType'));
      if (history.present != before) {
        notify(
            moving != null
                ? tr3('楼梯已挪好', 'Баспалдақ жылжытылды', 'Лестница перенесена',
                    'Stairs moved',
                    ky: 'Тепкич жылдырылды', uz: 'Zinapoya surildi')
                : tr3('楼梯已放好', 'Баспалдақ қойылды', 'Лестница поставлена', 'Stairs placed', ky: 'Тепкич коюлду', uz: 'Zinapoya qoʻyildi'),
            undo: undo);
      }
      return;
    }
    cancelStamp();
    action('CarveRoom', args);
    final added =
        floor.rooms.where((room) => !known.contains(room.id)).firstOrNull;
    if (added == null) return;
    setState(() {
      selectedRoomId = added.id;
      panelCollapsed = phoneTools;
    });
    revealRoom(added.id);
  }

  Offset? downPoint;

  /// Screen point of a finger that is dragging a wall, door, room edge or
  /// piece of furniture: a magnifier shows what the finger covers.
  Offset? loupeAt;
  final planSheetKey = GlobalKey();
  int floorIndex = 0;
  RoomType brush = RoomType.living;
  bool erase = false;
  bool dirty = false;
  bool saving = false;
  _SaveStatus status = _SaveStatus.saved;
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
  Timer? timer;
  Future<void>? pendingSave;
  Floor get floor => history.present.floors[floorIndex];

  /// The current design state, extracted once per document so repeated
  /// previews during a drag reuse it (and its cached validation).
  UndoableDesignState get presentState {
    if (!identical(presentSource, history.present)) {
      presentSource = history.present;
      cachedPresentState = extractDesignState(history.present);
    }
    return cachedPresentState!;
  }

  HouseDocument? presentSource;
  UndoableDesignState? cachedPresentState;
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
    history = DesignHistory(widget.entry.document);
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
      _listPro(tab);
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
    floorIndex = floorIndex.clamp(0, history.present.floors.length - 1);
    derived = deriveHouse(history.present);
    base = derived.floors[floorIndex].base;
    if (_wallTrial?.floorId != floor.id) _wallTrial = null;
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
    flashTimer?.cancel();
    previewTimer?.cancel();
    costPlay?.cancel();
    canvasTransform.removeListener(onCanvasTransformChanged);
    canvasTransform.dispose();
    canvasZoomChanged.dispose();
    costDrag.dispose();
    pulse.dispose();
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> save() async {
    timer?.cancel();
    while (pendingSave != null) {
      await pendingSave;
    }
    if (!dirty) return;
    final operation = saveOnce();
    pendingSave = operation;
    try {
      await operation;
    } finally {
      if (identical(pendingSave, operation)) pendingSave = null;
    }
  }

  Future<void> saveOnce() async {
    final doc = history.present;
    var failed = false;
    if (mounted) setState(() => saving = true);
    try {
      final first = widget.store.neverSaved(widget.entry.id);
      await widget.store.saveProject(widget.entry.id, doc);
      if (first) Funnel.designFirstSaved();
      if (mounted) {
        setState(() {
          dirty = history.present != doc;
          status = dirty
              ? _SaveStatus.unsaved
              : widget.store.indexWarning != null
                  ? _SaveStatus.indexPending
                  : _SaveStatus.saved;
        });
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'editor.save');
      failed = true;
      if (mounted) {
        final firstFailure = status != _SaveStatus.failed;
        setState(() => status = _SaveStatus.failed);
        if (firstFailure) {
          notify(tr3('没能保存，请检查存储空间', 'Сақталмады, жадты тексеріңіз', 'Не удалось сохранить. Проверьте место', "Couldn't save. Check storage space", ky: 'Сакталган жок. Эстутумду текшериңиз', uz: 'Saqlanmadi. Xotirani tekshiring'));
        }
      }
    } finally {
      saving = false;
      if (failed && mounted) {
        timer = Timer(const Duration(seconds: 5), save);
      } else if (mounted && dirty && history.present != doc) {
        timer = Timer(const Duration(milliseconds: 1500), save);
      }
    }
  }

  void changed() {
    _wallTrial = null;
    focus = null;
    if (highlights.isNotEmpty) flash(const []);
    derive();
    showVoiceChange();
    dirty = true;
    status = _SaveStatus.unsaved;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 1500), save);
  }

  /// The door or window under [local], nearest first, with a screen-sized
  /// tolerance so it stays easy to grab at any zoom.
  OpeningPlacement? openingAt(Offset local, Size size) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final tolerance = 14 * mmPerPixel(painter, size);
    final hits = derived.floors[floorIndex].openings.where((p) {
      final along = p.axis.dir == AxisDir.H ? world.x : world.y;
      final cross = p.axis.dir == AxisDir.H ? world.y : world.x;
      return along >= p.start - tolerance &&
          along <= p.end + tolerance &&
          (cross - p.axis.pos).abs() <= tolerance;
    }).toList()
      ..sort((a, b) =>
          ((a.axis.dir == AxisDir.H ? world.y : world.x) - a.axis.pos)
              .abs()
              .compareTo(
                  ((b.axis.dir == AxisDir.H ? world.y : world.x) - b.axis.pos)
                      .abs()));
    return hits.firstOrNull;
  }

  /// Start moving a placed door or window from any wall tool.
  bool beginOpeningDrag(Offset local, Size size) {
    final hit = openingAt(local, size);
    if (hit == null) return false;
    draggingAxis = null;
    dragArguments = null;
    dragKind = null;
    dragged = false;
    dragAttempted = false;
    dragValid = false;
    dragCoordinatePainter = interactionPainter();
    draggingOpening = hit;
    return true;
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

  /// Back while the design cannot be saved: wait, keep a copy as a file,
  /// or leave without the last changes.
  Future<void> leaveUnsaved() async {
    final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                key: const Key('leave-unsaved'),
                title: Text(tr3('还没保存上', 'Әлі сақталмады', 'Ещё не сохранено',
                    "Not saved yet",
                    ky: 'Азырынча сакталган жок', uz: 'Hali saqlanmadi')),
                content: Text(tr3(
                    '手机存储写不进去。最近的改动还没存。',
                    'Телефон жадына жазылмай тұр. Соңғы өзгерістер сақталмады.',
                    'Память телефона не принимает запись. Последние изменения не сохранены.',
                    "The phone's storage won't take the save. The latest changes aren't kept.",
                    ky: 'Телефондун эстутумуна жазылбай жатат. Акыркы өзгөртүүлөр сакталган жок.',
                    uz: 'Telefon xotirasiga yozilmayapti. Oxirgi oʻzgarishlar saqlanmadi.')),
                actions: [
                  TextButton(
                      key: const Key('leave-unsaved-drop'),
                      onPressed: () => Navigator.pop(context, 'drop'),
                      child: Text(tr3('不保存离开', 'Сақтамай шығу',
                          'Выйти без сохранения', 'Leave without saving',
                          ky: 'Сактабай чыгуу', uz: 'Saqlamay chiqish'))),
                  TextButton(
                      key: const Key('leave-unsaved-export'),
                      onPressed: () => Navigator.pop(context, 'export'),
                      child: Text(tr3('导出文件', 'Файлды экспорттау',
                          'Экспорт файла', 'Export file',
                          ky: 'Файлды экспорттоо',
                          uz: 'Faylni eksport qilish'))),
                  FilledButton(
                      key: const Key('leave-unsaved-wait'),
                      onPressed: () => Navigator.pop(context),
                      child: Text(tr3('继续等', 'Күте тұру', 'Подождать',
                          'Keep waiting',
                          ky: 'Күтө туруу', uz: 'Kutib turish'))),
                ]));
    if (!mounted) return;
    switch (choice) {
      case 'export':
        await export();
      case 'drop':
        timer?.cancel();
        dirty = false;
        Navigator.pop(context);
    }
  }

  Future<void> export() async {
    try {
      await save();
      if (!mounted) return;
      final raw = encodeHouse(history.present);
      final filename = '${exportBaseName(history.present.meta.name)}.house';
      final file = XFile.fromData(utf8.encode(raw),
          mimeType: 'application/json', name: filename);
      if (kIsWeb) {
        await file.saveTo(filename);
      } else {
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
            files: [file],
            // On phones the name given to the file object is ignored.
            fileNameOverrides: [filename],
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size));
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'editor.export');
      notify(tr3(
          '暂时无法导出这个设计',
          'Жобаны қазір шығару мүмкін емес',
          'Сейчас не удаётся экспортировать проект',
          "Can't export the design right now",
          ky: 'Долбоорду азыр экспорттоо мүмкүн эмес',
          uz: 'Loyihani hozir eksport qilib boʻlmaydi'));
    }
  }

  void placeOpening(Map<String, dynamic> arguments, {Offset? at}) {
    final before = history.present;
    final ids = {for (final o in floor.openings) o.id};
    action('AddOpening', arguments);
    if (history.present == before) {
      if (at != null) showOpeningInTheWay(at);
      return;
    }
    // A window between two rooms is seldom meant: said at once, with the
    // door it more likely was.
    final added = floor.openings.where((o) => !ids.contains(o.id)).firstOrNull;
    final host = added is WindowOpening
        ? derived.floors[floorIndex].openings
            .where((p) => p.opening.id == added.id)
            .firstOrNull
            ?.host
        : null;
    if (added != null && host != null && host.kind != 'exterior') {
      notify(
          tr3('这扇窗在两间房之间', 'Бұл терезе екі бөлменің арасында',
              'Это окно между двумя комнатами', 'This window is between two rooms',
              ky: 'Бул терезе эки бөлмөнүн ортосунда',
              uz: 'Bu deraza ikki xona orasida'),
          undo: () => action('SetOpeningKind',
              {'openingId': added.id, 'kind': OpeningKind.door}),
          undoLabel: tr3('换成门', 'Есікке ауыстыру', 'Сделать дверью',
              'Make it a door',
              ky: 'Эшикке алмаштыруу', uz: 'Eshikka almashtirish'),
          duration: const Duration(seconds: 6));
      if (phone && planPanel == PlanPanel.opening) {
        Haptic.tick();
        return;
      }
    }
    // From the bar it stays in hand: a house has a dozen windows, and each
    // wall tapped gets one until 结束.
    if (phone && planPanel == PlanPanel.opening) {
      Haptic.tick();
      update(() => placementHint = tr3('接着点下一面墙', 'Келесі қабырғаны басыңыз',
          'Нажмите на следующую стену', 'Tap the next wall',
          ky: 'Кийинки дубалды басыңыз', uz: 'Keyingi devorga bosing'));
      return;
    }
    if (phone) tool = EditorTool.browse;
    // Select it at once: its card says how to change or delete it.
    if (added != null) selectOpening(added);
    notify(
        tr3(
            '已放置${openingNames[arguments['kind']]} · 可以直接拖动它调整位置',
            '${openingNames[arguments['kind']]} қойылды · оны сүйреп жылжытуға болады',
            'Добавлено: ${openingNames[arguments['kind']]} · можно перетащить, чтобы изменить положение',
            'Added: ${openingNames[arguments['kind']]} · drag to change its position',
            ky: 'Кошулду: ${openingNames[arguments['kind']]} · ордун өзгөртүү үчүн сүйрөңүз',
            uz: 'Qoʻshildi: ${openingNames[arguments['kind']]} · joyini oʻzgartirish uchun suring'),
        undo: undo);
  }

  /// A new door or window did not fit because one is already there (a
  /// kitchen's wall often has its window): pick that one and say what can
  /// be done with it, instead of only "overlaps".
  bool showOpeningInTheWay(Offset world) {
    final near = derived.floors[floorIndex].openings.where((p) {
      final along = p.axis.dir == AxisDir.H ? world.dx : world.dy;
      final cross = p.axis.dir == AxisDir.H ? world.dy : world.dx;
      return (cross - p.axis.pos).abs() < 400 &&
          along > p.start - 1500 &&
          along < p.end + 1500;
    }).toList()
      ..sort((a, b) {
        double gap(dynamic p) {
          final along = p.axis.dir == AxisDir.H ? world.dx : world.dy;
          return along < p.start
              ? p.start - along
              : along > p.end
                  ? along - p.end
                  : 0.0;
        }

        return gap(a).compareTo(gap(b));
      });
    final hit = near.firstOrNull;
    if (hit == null) return false;
    // Out of placing mode: the card of the one that is there takes over.
    update(resetInteraction);
    selectOpening(hit.opening);
    final name = openingNames[hit.opening.kind];
    notify(tr3('这里已经有一扇$name，已选中它', 'Мұнда $name бар, ол таңдалды', 'Здесь уже есть: $name. Выбрано', 'There is already a ${name?.toLowerCase()} here; it is selected', ky: 'Бул жерде $name бар, ал тандалды', uz: 'Bu yerda $name bor, u tanlandi'));
    return true;
  }

  /// A short message under the bar; [undo] adds an undo button, called
  /// [undoLabel] when that says better what it gives back.
  void notify(String message,
      {VoidCallback? undo, String? undoLabel, Duration? duration}) {
    if (!mounted) return;
    showToast(context, coreMessage(message),
        duration: duration,
        // Under the plan / 3D / cost switch on a phone, not over it.
        below: phone ? 44 : 0,
        actionLabel: undoLabel ??
            tr3('撤销', 'Болдырмау', 'Отменить', 'Undo',
                ky: 'Артка кайтаруу', uz: 'Bekor qilish'),
        action: undo);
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
      history.undo();
      changeNote = null;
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
      history.redo();
      changeNote = null;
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
    notify(tr3(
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
    final result = executeCommand(
        presentState,
        DesignCommand(kind, args),
        CommandContext(
            newId: () => const Uuid().v4(),
            now: () => DateTime.now().toUtc().toIso8601String()));
    if (result is Applied) {
      final before = derived;
      final was = history.present;
      final notes = phone && (tab == 'plan' || tab == 'cost');
      final cost = notes ? estimate.total : 0;
      setState(() {
        if (history
            .commit(composeDocument(history.present.meta, result.newState))) {
          changed();
          if (notes) noteChange(before, cost);
          steps.add((doc: history.present, kind: kind));
          if (steps.length > 200) steps.removeAt(0);
          undone.clear();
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
      final blocked = result is Rejected
          ? openingInTheWay(result.objectIds)
          : null;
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

  String houseSize(int w, int d) =>
      '${dec((w / 1000).toStringAsFixed(1))} × ${dec((d / 1000).toStringAsFixed(1))} $unitM';

  /// Sets the house's size from a dialog; a size far beyond a home's asks
  /// first.
  Future<void> resizeHouse(Map<String, dynamic> args) async {
    final fp = history.present.footprint;
    final w = (args['width'] as int?) ?? fp.width;
    final d = (args['depth'] as int?) ?? fp.depth;
    if (bigHouse(w, d) && !bigHouse(fp.width, fp.depth)) {
      final yes = await confirmDialog(
          context,
          tr3('房子要这么大吗？', 'Үй осынша үлкен бола ма?',
              'Дом будет таким большим?', 'Make the house this big?',
              ky: 'Үй ушунчалык чоң болобу?', uz: 'Uy shunchalik katta boʻladimi?'),
          body: tr3(
              '${houseSize(w, d)}，比一般的住宅大很多。',
              '${houseSize(w, d)}, әдеттегі үйден әлдеқайда үлкен.',
              '${houseSize(w, d)} — намного больше обычного дома.',
              '${houseSize(w, d)} is far bigger than a usual home.',
              ky: '${houseSize(w, d)}, кадимки үйдөн алда канча чоң.',
              uz: '${houseSize(w, d)}, oddiy uydan ancha katta.'),
          ok: tr3('就这么大', 'Осылай қалсын', 'Да, такой', 'Yes, this big',
              ky: 'Ушундай болсун', uz: 'Shunday boʻlsin'));
      if (!yes || !mounted) return;
    }
    bigAsked = true;
    action('SetFootprintSize', args);
    bigAsked = false;
  }

  /// After a drag made the house far bigger than a home, without asking:
  /// says how big, and offers the size it was.
  bool warnBig(HouseDocument before) {
    final fp = history.present.footprint;
    if (bigAsked ||
        !bigHouse(fp.width, fp.depth) ||
        bigHouse(before.footprint.width, before.footprint.depth)) {
      return false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      notify(
          tr3(
              '房子有 ${houseSize(fp.width, fp.depth)}，比一般的住宅大很多',
              'Үй ${houseSize(fp.width, fp.depth)}, әдеттегі үйден әлдеқайда үлкен',
              'Дом ${houseSize(fp.width, fp.depth)} — намного больше обычного',
              'The house is ${houseSize(fp.width, fp.depth)}, far bigger than a usual home',
              ky: 'Үй ${houseSize(fp.width, fp.depth)}, кадимки үйдөн алда канча чоң',
              uz: 'Uy ${houseSize(fp.width, fp.depth)}, oddiy uydan ancha katta'),
          undo: undo,
          duration: const Duration(seconds: 6));
    });
    return true;
  }

  /// After an edit that left furniture in a wall, under a stair or outside
  /// the house where it was not before: says how many, and offers to move
  /// them back into a room. Said after whatever the edit itself says.
  bool warnPressed(HouseDocument before) {
    final floorId = floor.id;
    if (!history.present.floors.any((f) => f.id == floorId) ||
        !before.floors.any((f) => f.id == floorId)) {
      return false;
    }
    final was = {for (final f in furniturePressed(before, floorId)) f.id};
    final now = [
      for (final f in furniturePressed(history.present, floorId))
        if (!was.contains(f.id)) f.id
    ];
    if (now.isEmpty) return false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final n = now.length;
      notify(
          tr3('有 $n 件家具被压住了', '$n жиһаз қысылып қалды',
              'Мебель оказалась в стене или под лестницей: $n',
              '$n ${n == 1 ? 'piece' : 'pieces'} of furniture caught in the way',
              ky: '$n эмерек кысылып калды', uz: '$n ta mebel qisilib qoldi'),
          undo: () => action('MoveFurnitureIn',
              {'floorId': floorId, 'furnitureIds': now}),
          undoLabel: tr3('挪进房间', 'Бөлмеге жылжыту', 'Передвинуть в комнату',
              'Move into the room',
              ky: 'Бөлмөгө жылдыруу', uz: 'Xonaga surish'),
          duration: const Duration(seconds: 6));
    });
    return true;
  }

  /// After a wall edit that shut a room off with no door into it: names the
  /// room (or says how many), right away, while the wall is still in mind.
  void warnNoDoor(HouseDocument before, DerivedHouse beforeDerived) {
    Set<String> shut(HouseDocument doc, DerivedHouse derived) => {
          for (final r in runChecks(doc, derived))
            if (r.ruleId == 'R04' && r.floorId == floor.id) ...r.objectIds
        };
    final was = shut(before, beforeDerived);
    final now = [
      for (final id in shut(history.present, derived))
        if (!was.contains(id)) id
    ];
    if (now.isEmpty) return;
    final rooms = {for (final r in floor.rooms) r.id: r};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final room = now.length == 1 ? rooms[now.single] : null;
      final name = room == null ? null : displayRoomName(room);
      final n = now.length;
      notify(
          name != null
              ? tr3('「$name」没有门了', '«$name» есіксіз қалды',
                  '«$name» осталась без двери', '“$name” has no door now',
                  ky: '«$name» эшиксиз калды', uz: '“$name” eshiksiz qoldi')
              : tr3('有 $n 间房没有门了', '$n бөлме есіксіз қалды',
                  'Комнат без двери: $n', '$n rooms have no door now',
                  ky: '$n бөлмө эшиксиз калды',
                  uz: '$n ta xona eshiksiz qoldi'),
          duration: const Duration(seconds: 5));
    });
  }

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
        final rooms = {for (final r in history.present.floors[i].rooms) r.id: r};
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
          tr3('会碰到$where，先挪开它或少改一点',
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

  Future<String?> ask(String label, String value,
          {bool number = false, String? Function(double value)? check}) =>
      promptText(context,
          title: label,
          initial: value,
          number: number,
          check: check,
          cancel: tr3('取消', 'Болдырмау', 'Отмена', 'Cancel',
              ky: 'Жокко чыгаруу', uz: 'Bekor qilish'),
          ok: tr3('确定', 'Жарайды', 'ОК', 'OK', ky: 'OK', uz: 'OK'));

  /// A length typed in metres; with [range] in millimetres, a figure
  /// outside it is refused in the field with the range.
  Future<int?> length(String label, int value, {(int, int)? range}) async {
    final result = await ask(
        tr3('$label（米）', '$label (м)', '$label (м)', '$label (m)',
            ky: '$label (м)', uz: '$label (m)'),
        (value / 1000).toStringAsFixed(2),
        number: true,
        check: range == null
            ? null
            : (v) => v * 1000 < range.$1 - 0.5 || v * 1000 > range.$2 + 0.5
                ? between(m2dp(range.$1), m2dp(range.$2), unitM)
                : null);
    final parsed = parseNumber(result ?? '');
    if (parsed == null) return null;
    return (parsed * 1000).round();
  }

  /// A floor on top of the house, by a button that says so: empty with
  /// the outer walls, or a copy of the floor under it.
  Future<void> addFloorAbove() async {
    final choice = await showMotionSheet<String>(
        context: context,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              ListTile(
                  contentPadding: tilePad,
                  key: const Key('add-floor-empty'),
                  leading: const Icon(YIcons.room),
                  title: Text(tr3(
                      '空的一层', 'Бос қабат', 'Пустой этаж', 'Empty floor',
                      ky: 'Бош кабат', uz: 'Boʻsh qavat')),
                  subtitle: Text(tr3(
                      '只带外墙，楼下的墙会淡淡地显示出来，照着画',
                      'Тек сыртқы қабырғалар; астыңғы қабаттың қабырғалары бозғылт көрінеді',
                      'Только наружные стены; стены нижнего этажа видны бледно, по ним удобно чертить',
                      'Outer walls only; the floor below shows faintly so you can trace it',
                      ky: 'Сырткы дубалдар гана; астыңкы кабат көмүскө көрүнөт, аны карап чийсеңиз болот',
                      uz: 'Faqat tashqi devorlar; pastki qavat xira koʻrinadi, uni chizib olishingiz mumkin')),
                  onTap: () => Navigator.pop(context, 'AddFloor')),
              ListTile(
                  contentPadding: tilePad,
                  key: const Key('add-floor-copy'),
                  leading: const Icon(YIcons.copy),
                  title: Text(tr3('照楼下复制一层', 'Астыңғы қабатты көшіру',
                      'Скопировать нижний этаж', 'Copy the floor below',
                      ky: 'Астыңкы кабатты көчүрүү',
                      uz: 'Pastki qavatdan nusxa olish')),
                  subtitle: Text(tr3(
                      '房间、墙和门窗照搬，外门变成窗，家具不带',
                      'Бөлмелер, қабырғалар, есік-терезелер көшеді; сыртқы есіктер терезе болады, жиһаз көшпейді',
                      'Комнаты, стены, окна и двери те же; наружные двери станут окнами, мебель не копируется',
                      'Same rooms, walls, windows and doors; outside doors become windows, furniture stays below',
                      ky: 'Бөлмөлөр, дубалдар, терезе-эшиктер көчөт; сырткы эшиктер терезе болот, эмерек көчпөйт',
                      uz: 'Xonalar, devorlar, eshik-derazalar koʻchadi; tashqi eshiklar derazaga aylanadi, mebel koʻchmaydi')),
                  onTap: () => Navigator.pop(context, 'CopyFloor')),
            ])));
    if (choice == null || !mounted) return;
    final before = history.present;
    action(choice, {'floorId': before.floors.last.id});
    if (history.present == before || !mounted) return;
    setState(() {
      cancelDrag();
      clearSelection();
      clearWallSelection();
      drawingOrigin = null;
      floorIndex = history.present.floors.length - 1;
      derive();
    });
    final added = tr3('已加上「${displayFloorName(floor.name)}」', '«${displayFloorName(floor.name)}» қосылды', 'Добавлен «${displayFloorName(floor.name)}»', 'Added “${displayFloorName(floor.name)}”', ky: '«${displayFloorName(floor.name)}» кошулду', uz: '“${displayFloorName(floor.name)}” qoʻshildi');
    // A copy says how many outside doors came up as windows.
    final below = before.floors.last.openings
        .where((o) => o is! WindowOpening)
        .length;
    final doors = choice == 'CopyFloor'
        ? below - floor.openings.where((o) => o is! WindowOpening).length
        : 0;
    notify(
        doors > 0
            ? '$added${tr3('，$doors 扇外门改成了窗', '; $doors сыртқы есік терезе болды', '; наружных дверей стало окнами: $doors', '; $doors outside ${doors == 1 ? 'door' : 'doors'} became ${doors == 1 ? 'a window' : 'windows'}', ky: '; $doors сырткы эшик терезе болду', uz: '; $doors ta tashqi eshik derazaga aylandi')}'
            : added,
        undo: undo);
  }

  /// Show the card of [opening]; it can also be dragged on the plan.
  void selectOpening(Opening opening) => setState(() {
        clearSelection();
        clearWallSelection();
        selectedOpeningId = opening.id;
        panelCollapsed = phoneTools;
      });

  Offset? drawingOrigin;
  Offset? drawingEnd;

  /// Floating sheet over the plan (wall menu, live status).
  Widget floatingSurface(Widget child) {
    final t = Tokens.of(context);
    return Material(
        color: t.panel,
        elevation: 2,
        clipBehavior: Clip.antiAlias,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: child);
  }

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

  /// The ring of the last snap, over the drawing at the joint. It paints
  /// once for a fifth of a second and then nothing; a new joint keys a new
  /// one.
  Widget? snapPulseMark() {
    final at = snapPulse.$1;
    if (at == null || view3d || canvasSize.isEmpty) return null;
    final point = MatrixUtils.transformPoint(canvasTransform.value,
        interactionPainter().point(at.dx, at.dy, canvasSize));
    const size = 56.0;
    return Positioned(
        left: point.dx - size / 2,
        top: point.dy - size / 2,
        child: SnapPulse(
            key: ValueKey(snapPulse.$2),
            color: Tokens.of(context).accent));
  }

  /// Hairlines through the free end of the wall being drawn, which the
  /// finger covers, and a tail of ink behind it. Always in the plan's
  /// stack, so the tail can dry after the finger lifts.
  Widget? inkTrailMark() {
    if (view3d || canvasSize.isEmpty) return null;
    final end = drawingOrigin == null ? null : drawingEnd;
    return Positioned.fill(
        child: InkTrail(
            point: end == null ? null : _onCanvas(end),
            color: Tokens.of(context).accent));
  }

  /// One item for a screen reader over each room of the plan, where it is
  /// drawn: its name and area, and a double tap selects it. Fingers pass
  /// through to the drawing.
  Widget? roomReaders() {
    if (view3d) return null;
    final basis = history.present.extras.areaBasis;
    final shapes = base.roomsById;
    // Moved with the drawing as it is panned and zoomed.
    return Positioned.fill(
        child: ListenableBuilder(
            listenable: canvasTransform,
            // Laid out after the drawing, so its size is known here.
            builder: (context, _) => LayoutBuilder(builder: (context, _) => canvasSize.isEmpty ? const SizedBox() : Stack(children: [
      for (final room in floor.rooms)
        if (shapes[room.id] case final g? when g.clearRects.isNotEmpty)
          () {
            final corners = [
              for (final r in g.clearRects) ...[
                _onCanvas(Offset(r.left, r.bottom)),
                _onCanvas(Offset(r.right, r.top)),
              ]
            ];
            final box = corners.skip(1).fold(
                Rect.fromPoints(corners.first, corners.first),
                (Rect b, p) => b.expandToInclude(Rect.fromPoints(p, p)));
            return Positioned.fromRect(
                rect: box,
                child: Semantics(
                    key: ValueKey('room-reader-${room.id}'),
                    container: true,
                    button: true,
                    selected: selectedRoomId == room.id,
                    label: '${displayRoomName(room)}, '
                        '${dec((g.area(basis) / 1e6).toStringAsFixed(1))} $unitM2',
                    onTap: () {
                      update(() {
                        clearSelection();
                        selectedRoomId = room.id;
                        panelCollapsed = phoneTools;
                      });
                      revealRoom(room.id);
                    },
                    child: const SizedBox.expand()));
          }(),
    ]))));
  }

  Offset _onCanvas(Offset world) => MatrixUtils.transformPoint(
      canvasTransform.value,
      interactionPainter().point(world.dx, world.dy, canvasSize));

  /// Rooms of the floor last drawn, to notice the stroke that makes one.
  String? _roomsFloor;
  Set<String> _rooms = const {};

  /// Where the last new room is (world mm), and how many there have been.
  (Offset?, int) roomImpact = (null, 0);

  /// One struck frame over the plan when a single edit closes a new room:
  /// the moment walls become a room is the one worth marking.
  Widget? roomImpactMark() {
    final ids = {for (final room in floor.rooms) room.id};
    if (_roomsFloor == floor.id && ids.length == _rooms.length + 1) {
      final fresh = ids.difference(_rooms);
      final rects = fresh.length == 1
          ? base.roomsById[fresh.first]?.clearRects
          : null;
      if (rects != null && rects.isNotEmpty) {
        final r = rects.reduce((a, b) => a.area >= b.area ? a : b);
        roomImpact = (
          Offset((r.left + r.right) / 2, (r.bottom + r.top) / 2),
          roomImpact.$2 + 1
        );
        Haptic.thud();
      }
    }
    _roomsFloor = floor.id;
    _rooms = ids;
    final at = roomImpact.$1;
    if (at == null || view3d || canvasSize.isEmpty) return null;
    final n = roomImpact.$2;
    return Positioned.fill(
        child: ImpactFrame(
            key: ValueKey(n),
            origin: _onCanvas(at),
            color: Tokens.of(context).ink,
            // Once only: coming back to the plan must not replay it.
            onDone: () {
              if (roomImpact.$2 == n) roomImpact = (null, n);
            }));
  }

  (Offset, Offset)? guideFor(WallEndSnap snap) {
    final v = snap.aligned;
    if (v == null) return null;
    final w = base.axes.v.last.pos.toDouble();
    final d = base.axes.h.last.pos.toDouble();
    // The end lies on an existing wall line across the drawing direction.
    return snap.horizontal
        ? (Offset(v, 0), Offset(v, d))
        : (Offset(0, v), Offset(w, v));
  }

  /// Wall whose nearby action menu is open, and the pressed point on it.
  WallSegment? menuWall;
  Offset? menuPoint;
  Size canvasSize = Size.zero;
  bool coachDismissed = false;

  void closeWallMenu() {
    menuWall = null;
    menuPoint = null;
  }

  void clearWallSelection() {
    closeWallMenu();
    selectedWall = null;
    selectedDrawnId = null;
    selectedDrawnAnchor = null;
    editStart = null;
    editEnd = null;
  }

  void selectWallForEdit(WallSegment wall, double x, double y,
      {bool keepTool = false}) {
    final along = wall.axis.dir == AxisDir.V ? y : x;
    final solid = floor.wallOverrides.whereType<SolidWall>().where((w) {
      final c = resolveAnchor(base.axes, w.anchor).chain!;
      return c.carrier.id == wall.axis.id &&
          c.startPos <= along &&
          c.endPos >= along;
    }).firstOrNull;
    final a = solid?.anchor ?? wall.ref.anchor;
    final c = resolveAnchor(base.axes, a).chain!;
    setState(() {
      cancelDrag();
      selectedWall = wall;
      selectedDrawnId = solid?.id;
      selectedDrawnAnchor = a;
      editStart = c.carrier.dir == AxisDir.V
          ? Offset(c.carrier.pos.toDouble(), c.startPos.toDouble())
          : Offset(c.startPos.toDouble(), c.carrier.pos.toDouble());
      editEnd = c.carrier.dir == AxisDir.V
          ? Offset(c.carrier.pos.toDouble(), c.endPos.toDouble())
          : Offset(c.endPos.toDouble(), c.carrier.pos.toDouble());
      if (!keepTool) {
        tool = EditorTool.editWall;
      }
      placementHint = tr3(
          '拖两端改长度 · 拖墙身移动',
          'Ұштарын сүйреп ұзындығын, денесін сүйреп орнын өзгертіңіз',
          'Перетащите концы, чтобы изменить длину, или саму стену, чтобы переместить',
          'Drag the ends to change the length, or the wall itself to move it',
          ky: 'Узундугун өзгөртүү үчүн учтарын, жылдыруу үчүн дубалдын өзүн сүйрөңүз',
          uz: 'Uzunlikni oʻzgartirish uchun uchlarini, surish uchun devorning oʻzini suring');
    });
  }

  Map<String, dynamic> wallEditArguments(Offset start, Offset end) => {
        'floorId': floor.id,
        if (selectedDrawnId != null) 'wallId': selectedDrawnId,
        if (selectedDrawnId == null) 'anchor': selectedDrawnAnchor,
        'x0': start.dx.round(),
        'y0': start.dy.round(),
        'x1': end.dx.round(),
        'y1': end.dy.round()
      };

  void beginWallEdit(Offset local, Size size) {
    wallGrip = null;
    editDown = null;
    lastWallSnap = null;
    bodySideways = null;
    if (editStart == null || editEnd == null) return;
    final painter = interactionPainter();
    final a = painter.point(editStart!.dx, editStart!.dy, size);
    final b = painter.point(editEnd!.dx, editEnd!.dy, size);
    final grips = wallGrips(a, b, zoom: canvasZoom);
    final handles = {
      if (grips.middle != null) WallGrip.middle: grips.middle!,
      WallGrip.start: grips.start,
      WallGrip.end: grips.end
    }.entries.toList()
      ..sort((x, y) =>
          (local - x.value).distance.compareTo((local - y.value).distance));
    if ((local - handles.first.value).distance * canvasZoom <= 24) {
      wallGrip = handles.first.key;
    } else if (distanceToSegment(local, a, b) * canvasZoom <= 18) {
      // The whole wall body moves the wall; easier than a small middle grip.
      wallGrip = WallGrip.middle;
    }
    final world = painter.worldPoint(local, size);
    editDown = Offset(world.x, world.y);
    alignGuide = null;
    editPreviewStart = null;
    editPreviewEnd = null;
    editCommand = null;
    editArgs = null;
    spatialError = null;
  }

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

  bool get previewIsCurrent =>
      pendingKind == null ||
      (pendingKind == previewedKind && mapEquals(pendingArgs, previewedArgs));

  void schedulePreview(String kind, Map<String, dynamic> args,
      {required String ok, required String failed}) {
    pendingKind = kind;
    pendingArgs = args;
    pendingText = (ok: ok, failed: failed);
    if (previewIsCurrent) return;
    final wait = previewCost.inMilliseconds < 24
        ? Duration.zero
        : Duration(milliseconds: math.max(100, previewCost.inMilliseconds * 2));
    final elapsed = previewClock.isRunning ? previewClock.elapsed : wait;
    if (elapsed >= wait) {
      runPreview();
    } else {
      previewTimer ??= Timer(wait - elapsed, () {
        previewTimer = null;
        if (!mounted || pendingKind == null || previewIsCurrent) return;
        setState(runPreview);
      });
    }
  }

  void runPreview() {
    final kind = pendingKind;
    final args = pendingArgs;
    final text = pendingText;
    if (kind == null || args == null || text == null) return;
    final watch = Stopwatch()..start();
    final result = executeCommand(presentState, DesignCommand(kind, args),
        CommandContext(newId: () => const Uuid().v4(), now: () => 'unused'));
    if (result is Applied) {
      spatialDocument = composeDocument(history.present.meta, result.newState);
      spatialBase = deriveFloorBase(spatialDocument!, floor.id);
      spatialError = null;
      placementHint = text.ok;
    } else {
      spatialDocument = null;
      spatialBase = null;
      spatialError = result is Rejected ? result.message : text.failed;
      placementHint = spatialError;
    }
    previewCost = watch.elapsed;
    previewClock
      ..reset()
      ..start();
    previewedKind = kind;
    previewedArgs = args;
  }

  /// Release must judge the final position, not a throttled older one.
  void settlePreview() {
    previewTimer?.cancel();
    previewTimer = null;
    if (!previewIsCurrent) runPreview();
  }

  void resetPreview() {
    previewTimer?.cancel();
    previewTimer = null;
    pendingKind = null;
    pendingArgs = null;
    pendingText = null;
    previewedKind = null;
    previewedArgs = null;
  }

  void refreshWallSelection(Offset start, Offset end) {
    final vertical = start.dx == end.dx;
    final along0 = vertical ? start.dy : start.dx;
    final along1 = vertical ? end.dy : end.dx;
    final solid = floor.wallOverrides.whereType<SolidWall>().where((w) {
      final c = resolveAnchor(base.axes, w.anchor).chain!;
      return c.carrier.dir == (vertical ? AxisDir.V : AxisDir.H) &&
          c.carrier.pos == (vertical ? start.dx : start.dy) &&
          c.startPos == math.min(along0, along1) &&
          c.endPos == math.max(along0, along1);
    }).firstOrNull;
    if (solid == null) {
      clearWallSelection();
      if (tool == EditorTool.editWall) {
        tool = EditorTool.browse;
      }
      return;
    }
    selectedDrawnId = solid.id;
    selectedDrawnAnchor = solid.anchor;
    editStart = start;
    editEnd = end;
    selectedWall = base.allWallSegments
            .where((w) =>
                w.axis.dir == (vertical ? AxisDir.V : AxisDir.H) &&
                w.axis.pos == (vertical ? start.dx : start.dy) &&
                w.start.pos >= math.min(along0, along1) &&
                w.end.pos <= math.max(along0, along1))
            .firstOrNull ??
        selectedWall;
  }

  void finishWallEdit() {
    settlePreview();
    final start = editPreviewStart;
    final end = editPreviewEnd;
    final error = spatialError;
    final kind = editCommand;
    final args = editArgs;
    cancelDrag();
    spatialError = null;
    if (start != null &&
        end != null &&
        error == null &&
        kind != null &&
        args != null) {
      final before = history.present;
      action(kind, args);
      if (history.present != before) refreshWallSelection(start, end);
    }
    if (error != null) notify(error);
    placementHint = tr3(
        '拖两端改长度 · 拖墙身移动',
        'Ұштарын сүйреп ұзындығын, денесін сүйреп орнын өзгертіңіз',
        'Перетащите концы, чтобы изменить длину, или саму стену, чтобы переместить',
        'Drag the ends to change the length, or the wall itself to move it',
        ky: 'Узундугун өзгөртүү үчүн учтарын, жылдыруу үчүн дубалдын өзүн сүйрөңүз',
        uz: 'Uzunlikni oʻzgartirish uchun uchlarini, surish uchun devorning oʻzini suring');
    setState(() {});
  }

  /// Whether the given end of the selected wall touches another wall.
  bool selectedEndJoins(Offset end) {
    if (editStart == null || editEnd == null) return false;
    final vertical = editStart!.dx == editEnd!.dx;
    final carrier = vertical ? editStart!.dx : editStart!.dy;
    return endJoinsWall(base, end,
        horizontal: !vertical,
        ignore: (w) =>
            w.axis.dir == (vertical ? AxisDir.V : AxisDir.H) &&
            w.axis.pos == carrier);
  }

  Future<void> preciseWallLength() async {
    if (editStart == null || editEnd == null) return;
    // Start at the left or bottom end, as the dialog names them.
    final ordered = editStart!.dx + editStart!.dy <= editEnd!.dx + editEnd!.dy;
    final start = ordered ? editStart! : editEnd!;
    final end = ordered ? editEnd! : editStart!;
    final vertical = start.dx == end.dx;
    // Offer to keep the end that is joined to another wall and move the
    // free one; the user can pick the other end.
    final choice = await showDialog<WallResizeChoice>(
        context: context,
        builder: (_) => WallResizeDialog(
            initial: (end - start).distance.round(),
            vertical: vertical,
            keepEnd: selectedEndJoins(end) && !selectedEndJoins(start)));
    if (choice == null || !mounted) return;
    final value = choice.length;
    final keepEnd = choice.keepEnd;
    final direction = vertical ? const Offset(0, 1) : const Offset(1, 0);
    final from = keepEnd ? end - direction * value.toDouble() : start;
    final to = keepEnd ? end : start + direction * value.toDouble();
    final before = history.present;
    action('UpdateDrawnWall', wallEditArguments(from, to));
    if (history.present != before) {
      setState(() => refreshWallSelection(from, to));
      notify(tr3(
          '墙长已改为 ${(value / 1000).toStringAsFixed(2)} 米',
          'Қабырға ұзындығы ${m2dp(value)} м болды',
          'Длина стены теперь ${m2dp(value)} м',
          'Wall length is now ${m2dp(value)} m',
          ky: 'Дубалдын узундугу эми ${m2dp(value)} м',
          uz: 'Devor uzunligi endi ${m2dp(value)} m'));
    }
  }

  Future<void> preciseWallPosition() async {
    if (editStart == null || editEnd == null) return;
    final vertical = editStart!.dx == editEnd!.dx;
    final value = await length(
        vertical
            ? tr3(
                '墙到左侧外墙的距离',
                'Сол сыртқы қабырғаға дейінгі қашықтық',
                'Расстояние до левой наружной стены',
                'Distance to the left outer wall',
                ky: 'Сол сырткы дубалга чейинки аралык',
                uz: 'Chap tashqi devorgacha masofa')
            : tr3(
                '墙到下侧外墙的距离',
                'Төменгі сыртқы қабырғаға дейінгі қашықтық',
                'Расстояние до нижней наружной стены',
                'Distance to the bottom outer wall',
                ky: 'Ылдыйкы сырткы дубалга чейинки аралык',
                uz: 'Pastki tashqi devorgacha masofa'),
        (vertical ? editStart!.dx : editStart!.dy).round());
    if (value == null || !mounted) return;
    final start = vertical
        ? Offset(value.toDouble(), editStart!.dy)
        : Offset(editStart!.dx, value.toDouble());
    final end = vertical
        ? Offset(value.toDouble(), editEnd!.dy)
        : Offset(editEnd!.dx, value.toDouble());
    final before = history.present;
    action('MoveDrawnWall', {
      'floorId': floor.id,
      if (selectedDrawnId != null) 'wallId': selectedDrawnId,
      if (selectedDrawnId == null) 'anchor': selectedDrawnAnchor,
      'pos': value
    });
    if (history.present != before) {
      setState(() => refreshWallSelection(start, end));
    }
  }

  Offset? drawingBefore;
  bool placingWallStart = false;
  bool drawingStrokeActive = false;
  bool wallFromAdjust = false;
  Timer? wallHoldTimer;
  Offset? wallHoldScreen;
  double get canvasZoom => canvasTransform.value.getMaxScaleOnAxis();

  /// Plan millimetres that one screen pixel covers at the current zoom,
  /// for [painter]'s fit of the plan. Every pick and snap radius is written
  /// in screen pixels and multiplied by this, so it stays one finger wide
  /// whether the plan is zoomed in or out.
  double mmPerPixel(FloorPlanPainter painter, Size size) =>
      1 / (painter.scale(size) * canvasZoom);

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

  List<Offset> visibleWallAttachments(Size size) {
    final seed = tool == EditorTool.drawWall ? drawingOrigin : null;
    final memo = attachmentMemo;
    if (memo != null &&
        identical(memo.$1, base) &&
        memo.$2 == canvasZoom &&
        memo.$3 == size &&
        memo.$4 == seed &&
        memo.$5 == editStart &&
        memo.$6 == editEnd) {
      return memo.$7;
    }
    final result = computeWallAttachments(size);
    attachmentMemo = (base, canvasZoom, size, seed, editStart, editEnd, result);
    return result;
  }

  List<Offset> computeWallAttachments(Size size) {
    final painter = interactionPainter();
    final result = <Offset>[];
    // The active start point and the selected wall's grips own their spots.
    final reserved = [
      if (tool == EditorTool.drawWall && drawingOrigin != null)
        painter.point(drawingOrigin!.dx, drawingOrigin!.dy, size)
    ];
    bool onSelected(Offset p) {
      if (editStart == null || editEnd == null) return false;
      final vertical = editStart!.dx == editEnd!.dx;
      final along = vertical ? p.dy : p.dx;
      return (vertical ? p.dx == editStart!.dx : p.dy == editStart!.dy) &&
          along >=
              math.min(vertical ? editStart!.dy : editStart!.dx,
                  vertical ? editEnd!.dy : editEnd!.dx) &&
          along <=
              math.max(vertical ? editStart!.dy : editStart!.dx,
                  vertical ? editEnd!.dy : editEnd!.dx);
    }

    for (final p
        in wallAttachmentPoints(base, derived.floors[floorIndex].openings)) {
      if (onSelected(p)) continue;
      final local = painter.point(p.dx, p.dy, size);
      if (reserved.any((q) => (local - q).distance * canvasZoom < 34)) continue;
      if (result.every((q) =>
          (local - painter.point(q.dx, q.dy, size)).distance * canvasZoom >=
          52)) {
        result.add(p);
      }
    }
    return result;
  }

  /// The start point or plus under [local] within a finger-sized radius.
  Offset? attachmentAt(Offset local, Size size) {
    final painter = interactionPainter();
    final candidates = [
      if (tool == EditorTool.drawWall && drawingOrigin != null) drawingOrigin!,
      ...visibleWallAttachments(size)
    ]..sort((a, b) => (painter.point(a.dx, a.dy, size) - local)
        .distance
        .compareTo((painter.point(b.dx, b.dy, size) - local).distance));
    if (candidates.isEmpty) return null;
    final first = candidates.first;
    return (painter.point(first.dx, first.dy, size) - local).distance *
                canvasZoom <=
            24
        ? first
        : null;
  }

  WallSegment? wallAtPoint(Offset local, Size size, {double radius = 18}) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    return nearestWall(
        base, Offset(world.x, world.y), radius * mmPerPixel(painter, size));
  }

  Offset attachmentOnWall(WallSegment wall, Offset local, Size size) {
    final world = interactionPainter().worldPoint(local, size);
    final horizontal = wall.axis.dir == AxisDir.H;
    final along = ((horizontal ? world.x : world.y) / 100).round() * 100.0;
    return horizontal
        ? Offset(along.clamp(wall.start.pos, wall.end.pos).toDouble(),
            wall.axis.pos.toDouble())
        : Offset(wall.axis.pos.toDouble(),
            along.clamp(wall.start.pos, wall.end.pos).toDouble());
  }

  void scheduleWallHold(Offset local, Offset screen, Size size) {
    wallHoldTimer?.cancel();
    wallHoldScreen = screen;
    if (!(browse ||
        tool == EditorTool.drawWall ||
        tool == EditorTool.editWall ||
        tool == EditorTool.selectWall)) {
      return;
    }
    // Pressing a plus before dragging is common; it must not open a menu.
    if ((tool == EditorTool.drawWall || tool == EditorTool.selectWall) &&
        attachmentAt(local, size) != null) {
      return;
    }
    final wall = wallAtPoint(local, size);
    if (wall == null) return;
    wallHoldTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted ||
          pointers.length != 1 ||
          cancelledStroke ||
          furnitureGrip != null) {
        return;
      }
      final point = attachmentOnWall(wall, local, size);
      setState(() {
        cancelDrag();
        wallGesture = WallGesture.held;
        showWallContext(wall, point);
      });
    });
  }

  /// Select [wall] and open its nearby action menu. Inner walls also get
  /// grips; outer walls belong to the footprint and only offer actions.
  void showWallContext(WallSegment wall, Offset point) {
    final inner = wall.axis.kind != 'boundary';
    if (inner) {
      selectWallForEdit(wall, point.dx, point.dy,
          keepTool: tool == EditorTool.drawWall);
    } else {
      clearWallSelection();
    }
    menuWall = wall;
    menuPoint = point;
    panelCollapsed = phoneTools;
    // Selecting ends "continue from the last wall"; the menu can restart it.
    drawingOrigin = null;
    Haptic.tick();
  }

  /// Takes away a stretch of outer wall: asked first, since that side of
  /// the house is then open to the weather, and given back from the
  /// message after.
  /// Deletes a door or window, and offers it back. The way in asks first:
  /// without it the house has no door to the street.
  Future<void> deleteOpening(Opening o) async {
    if (o.id == history.present.mainEntranceOpeningId) {
      final yes = await confirmDialog(
          context,
          tr3('删掉入户门？', 'Кіреберіс есігі жойылсын ба?',
              'Удалить входную дверь?', 'Delete the front door?',
              ky: 'Кире бериш эшиги өчүрүлсүнбү?',
              uz: 'Kirish eshigi oʻchirilsinmi?'),
          body: tr3('房子就没有入口了。', 'Үйге кіретін есік қалмайды.',
              'В доме не останется входа.', 'The house will have no way in.',
              ky: 'Үйгө кире турган эшик калбайт.',
              uz: 'Uyga kiradigan eshik qolmaydi.'),
          ok: tr3('删除', 'Жою', 'Удалить', 'Delete',
              ky: 'Өчүрүү', uz: 'Oʻchirish'),
          danger: true);
      if (!yes || !mounted) return;
    }
    final before = history.present;
    update(clearSelection);
    action('DeleteOpening', {'openingId': o.id});
    if (history.present == before) return;
    notify(
        tr3('已删除${openingKindName(o)}', '${openingKindName(o)} жойылды',
            'Удалено: ${openingKindName(o)}', 'Deleted: ${openingKindName(o)}',
            ky: 'Өчүрүлдү: ${openingKindName(o)}',
            uz: 'Oʻchirildi: ${openingKindName(o)}'),
        undo: undo);
  }

  Future<void> openOuterWall(WallSegment wall) async {
    // An outer wall taken away leaves that side of the house open to
    // the weather: asked first, and given back from the message after.
    final yes = await confirmDialog(
        context,
        tr3('去掉这段外墙？', 'Сыртқы қабырғаның бұл бөлігі алынсын ба?',
            'Убрать этот участок наружной стены?',
            'Remove this part of the outer wall?',
            ky: 'Сырткы дубалдын бул бөлүгү алынсынбы?',
            uz: 'Tashqi devorning bu qismi olib tashlansinmi?'),
        body: tr3('房子这一面会敞开。', 'Үйдің бұл жағы ашық қалады.',
            'Эта сторона дома останется открытой.',
            'This side of the house will be open.',
            ky: 'Үйдүн бул тарабы ачык калат.',
            uz: 'Uyning bu tomoni ochiq qoladi.'),
        ok: tr3('去掉', 'Алу', 'Убрать', 'Remove',
            ky: 'Алуу', uz: 'Olib tashlash'),
        danger: true);
    if (!yes || !mounted) return;
    final anchor = wall.ref.anchor;
    final done = action('SetWallOverride',
        {'floorId': floor.id, 'anchor': anchor, 'type': 'open'});
    if (done is Applied) {
      notify(
          tr3('已去掉这段外墙', 'Сыртқы қабырға алынды',
              'Участок наружной стены убран', 'The outer wall is removed',
              ky: 'Сырткы дубал алынды', uz: 'Tashqi devor olib tashlandi'),
          undo: undo,
          undoLabel: tr3('恢复原样', 'Бастапқы қалпы', 'Вернуть как было',
              'Restore',
              ky: 'Баштапкы абалы', uz: 'Asl holiga qaytarish'));
    }
  }

  Future<void> wallMenuAction(String choice) async {
    final wall = menuWall ?? barWall;
    if (wall == null) return;
    final point = pointOnWall(wall);
    // The bar's card stays with its wall while a size is typed; an inner
    // wall is found again by its ends, an outer one by where it runs.
    if (!phone || wall.axis.kind != 'boundary') setState(closeWallMenu);
    void again() {
      if (!mounted || !identical(menuWall, wall)) return;
      update(() => menuWall =
          base.wallSegments.where((w) => w.ref == wall.ref).firstOrNull);
    }

    if (choice == 'add') {
      setState(() {
        clearWallSelection();
        startWallDrawing();
        drawingOrigin = point;
        placementHint = tr3(
            '按住大 ＋ 拖出新墙',
            'Үлкен ＋ белгісін ұстап, жаңа қабырға тартыңыз',
            'Удерживайте большой ＋ и протяните новую стену',
            'Hold the big ＋ and drag out a new wall',
            ky: 'Чоң ＋ белгисин басып кармап, жаңы дубалды сүйрөп чыгарыңыз',
            uz: 'Katta ＋ ni bosib turing va yangi devorni sudrab chiqaring');
      });
      return;
    }
    if (choice == 'area' || choice == 'target-area') {
      return chooseWallTarget(wall);
    }
    if (choice == 'footprint') {
      await footprintOptions();
      return again();
    }
    if (choice == 'open' && wall.axis.kind == 'boundary') {
      await openOuterWall(wall);
      return again();
    }
    if (choice == 'open' || choice == 'default') {
      action('SetWallOverride',
          {'floorId': floor.id, 'anchor': wall.ref.anchor, 'type': choice});
      return again();
    }
    if (choice == 'outerThickness') {
      final value = await showDialog<int>(
          context: context,
          builder: (_) => WallThicknessDialog(initial: wall.thickness.round()));
      if (value != null && mounted) {
        action('SetWallOverride', {
          'floorId': floor.id,
          'anchor': wall.ref.anchor,
          'type': 'thickness',
          'value': value
        });
      }
      return again();
    }
    if (choice == 'length') await preciseWallLength();
    if (choice == 'move') await preciseWallPosition();
    if (choice == 'thickness') await wallSettings(directThickness: true);
    if (choice == 'height') {
      await chooseWallHeight();
      final (from, to) = (editStart, editEnd);
      if (mounted && from != null && to != null) {
        update(() => refreshWallSelection(from, to));
      }
    }
    if (choice == 'delete') await deleteSelectedWall();
  }

  /// A tap in the wall tool: select a wall and show its menu, open a door
  /// or window, or clear the selection. The start point never moves here.
  void wallToolTap(Offset local, Size size) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final tolerance = 14 * mmPerPixel(painter, size);
    final opening = derived.floors[floorIndex].openings.where((p) {
      final along = p.axis.dir == AxisDir.H ? world.x : world.y;
      final cross = p.axis.dir == AxisDir.H ? world.y : world.x;
      return along >= p.start - tolerance &&
          along <= p.end + tolerance &&
          (cross - p.axis.pos).abs() <= tolerance;
    }).firstOrNull;
    if (opening != null) {
      setState(clearWallSelection);
      selectOpening(opening.opening);
      return;
    }
    final wall = wallAtPoint(local, size, radius: 16);
    setState(() {
      if (wall == null) {
        clearWallSelection();
        placementHint = null;
      } else {
        showWallContext(wall, attachmentOnWall(wall, local, size));
      }
    });
  }

  /// The figure of the dimension chain being typed over.
  DimensionSpan? editingDimension;

  /// The plan rectangle around the cells of the room with [roomId].
  PlanRect? roomBox(String roomId) {
    final cells = [
      for (final e in base.owners.entries)
        if (e.value == roomId) e.key
    ];
    if (cells.isEmpty) return null;
    final v = base.axes.v;
    final h = base.axes.h;
    var box = PlanRect(
        v[cells.first.i].pos.toDouble(),
        h[cells.first.j].pos.toDouble(),
        v[cells.first.i + 1].pos.toDouble(),
        h[cells.first.j + 1].pos.toDouble());
    for (final c in cells.skip(1)) {
      box = PlanRect(
          math.min(box.left, v[c.i].pos.toDouble()),
          math.min(box.bottom, h[c.j].pos.toDouble()),
          math.max(box.right, v[c.i + 1].pos.toDouble()),
          math.max(box.top, h[c.j + 1].pos.toDouble()));
    }
    return box;
  }

  /// Height the folded selection card takes from the bottom of the plan.
  static const foldedCardHeight = 132.0;

  /// Slides the plan, without zooming, until [box] shows above the folded
  /// selection card. A selection the card would cover is no selection.
  void reveal(PlanRect box) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || canvasSize.isEmpty || !phoneTools) return;
      final m = canvasTransform.value;
      final r = MatrixUtils.transformRect(
          m, interactionPainter().rectangle(box, canvasSize));
      final view = Rect.fromLTRB(
          12, 12, canvasSize.width - 12, canvasSize.height - foldedCardHeight);
      if (view.height < 80) return;
      double shift(double lo, double hi, double viewLo, double viewHi) {
        if (hi - lo > viewHi - viewLo) {
          return (viewLo + viewHi) / 2 - (lo + hi) / 2;
        }
        if (lo < viewLo) return viewLo - lo;
        if (hi > viewHi) return viewHi - hi;
        return 0;
      }

      final dx = shift(r.left, r.right, view.left, view.right);
      final dy = shift(r.top, r.bottom, view.top, view.bottom);
      if (dx == 0 && dy == 0) return;
      canvasTransform.value = Matrix4.translationValues(dx, dy, 0)..multiply(m);
    });
  }

  void revealRoom(String roomId) {
    final box = roomBox(roomId);
    if (box != null) reveal(box);
  }

  /// Move the canvas with one finger when a gesture started on nothing
  /// editable. Keeps part of the house on screen so it cannot get lost.
  /// Where a mouse dragging the plan with its middle or right button was
  /// last; null when none is.
  Offset? mousePan;

  void panCanvas(Offset delta) {
    final next = Matrix4.translationValues(delta.dx, delta.dy, 0)
      ..multiply(canvasTransform.value);
    final painter = interactionPainter();
    final house = Rect.fromPoints(
        MatrixUtils.transformPoint(next, painter.point(0, 0, canvasSize)),
        MatrixUtils.transformPoint(
            next,
            painter.point(base.axes.v.last.pos.toDouble(),
                base.axes.h.last.pos.toDouble(), canvasSize)));
    if (!house.overlaps((Offset.zero & canvasSize).deflate(60))) return;
    canvasTransform.value = next;
  }

  Offset wallPoint(Offset local, Size size) {
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final tolerance = 14 * mmPerPixel(painter, size);
    double snap(double value, List<ResolvedAxis> axes) {
      ResolvedAxis? best;
      var distance = tolerance;
      for (final axis in axes) {
        if ((axis.pos - value).abs() < distance) {
          best = axis;
          distance = (axis.pos - value).abs();
        }
      }
      return best?.pos.toDouble() ?? (value / 100).round() * 100.0;
    }

    return Offset(snap(world.x, base.axes.v), snap(world.y, base.axes.h));
  }

  /// Decide what a single finger does in the wall tool: grips and body of
  /// the selected wall edit it, a plus draws, anything else is a tap or pan.
  void beginWallTool(Offset local, Size size) {
    if (editStart != null && editEnd != null) {
      beginWallEdit(local, size);
      // The selected wall wins, even where a door sits on it.
      if (wallGrip != null) {
        wallGesture = WallGesture.edit;
        closeWallMenu();
        return;
      }
      wallGrip = null;
    }
    if (beginOpeningDrag(local, size)) {
      wallGesture = WallGesture.opening;
      clearWallSelection();
      return;
    }
    if (attachmentAt(local, size) != null || placingWallStart) {
      clearWallSelection();
      wallGesture = WallGesture.draw;
      beginWallStroke(local, size);
      return;
    }
    // Anywhere on a wall's line, not only on a plus: a drag pulls a new
    // wall out of it, a tap still selects it.
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final wall = nearestWall(
        base, Offset(world.x, world.y), 18 * mmPerPixel(painter, size));
    if (wall != null && wall.kind != 'low') {
      pressedWall = wall;
      wallGesture = WallGesture.fromWall;
      return;
    }
    wallGesture = WallGesture.tap;
  }

  /// The wall a press in the wall tool landed on, until the finger moves.
  WallSegment? pressedWall;

  /// Starts a new wall out of [wall] at the point of it nearest [local],
  /// as a stroke from a plus there would. False where no wall can start
  /// (too near an end, or on a door or window): the drag then pans.
  bool pullWallFrom(WallSegment wall, Offset local, Size size) {
    final world = interactionPainter().worldPoint(local, size);
    final vertical = wall.axis.dir == AxisDir.V;
    final lo = wall.start.pos + 300.0;
    final hi = wall.end.pos - 300.0;
    if (hi <= lo) return false;
    final along =
        (((vertical ? world.y : world.x) / 100).round() * 100.0).clamp(lo, hi);
    final foot = vertical
        ? Offset(wall.axis.pos.toDouble(), along)
        : Offset(along, wall.axis.pos.toDouble());
    if (!canExtendWallFrom(base, derived.floors[floorIndex].openings, foot)) {
      return false;
    }
    clearWallSelection();
    beginWallStroke(local, size);
    strokeFromAttachment = true;
    drawingOrigin = foot;
    slideHost = wall;
    return true;
  }

  /// A tap on the already selected wall shows its menu again.
  void reopenWallMenu(Offset local, Size size) {
    if (editStart == null || editEnd == null || selectedWall == null) return;
    final world = interactionPainter().worldPoint(local, size);
    final vertical = editStart!.dx == editEnd!.dx;
    final lo = math.min(vertical ? editStart!.dy : editStart!.dx,
        vertical ? editEnd!.dy : editEnd!.dx);
    final hi = math.max(vertical ? editStart!.dy : editStart!.dx,
        vertical ? editEnd!.dy : editEnd!.dx);
    final along = ((vertical ? world.y : world.x) / 100).round() * 100.0;
    final at = along.clamp(lo, hi);
    menuWall = selectedWall;
    menuPoint =
        vertical ? Offset(editStart!.dx, at) : Offset(at, editStart!.dy);
  }

  /// Whether the active stroke started on a plus (rather than a free start).
  bool strokeFromAttachment = false;

  /// The loose end of the wall just drawn and the way it was heading,
  /// kept while that end is still where the next wall would start.
  ({Offset at, Offset heading})? looseEnd;

  /// Where the wall just drawn would meet the next wall if it ran on,
  /// for the "接到对面" button; null once its end is no longer loose.
  Offset? get reachAcrossPoint {
    final loose = looseEnd;
    final origin = drawingOrigin;
    if (tool != EditorTool.drawWall ||
        drawingStrokeActive ||
        loose == null ||
        origin == null ||
        loose.at != origin) {
      return null;
    }
    return wallAhead(base, loose.at, loose.heading);
  }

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

  void slideFoot(double x, double y) {
    final host = slideHost;
    if (host == null) return;
    final vertical = host.axis.dir == AxisDir.V;
    final lo = host.start.pos + 300.0;
    final hi = host.end.pos - 300.0;
    if (hi <= lo) return;
    // Once the finger has left the wall the foot stays where it was put,
    // so a hand that drifts while drawing does not drag the wall along.
    if (((vertical ? x : y) - host.axis.pos).abs() > 500) {
      slideHost = null;
      return;
    }
    final along = (((vertical ? y : x) / 100).round() * 100.0).clamp(lo, hi);
    final p = vertical
        ? Offset(host.axis.pos.toDouble(), along)
        : Offset(along, host.axis.pos.toDouble());
    if (!canExtendWallFrom(base, derived.floors[floorIndex].openings, p)) {
      return;
    }
    drawingOrigin = p;
    final (a, b) = clearAlong(host, along);
    slideNote = vertical
        ? tr3(
            '下边 ${m2dp(a)} 米 · 上边 ${m2dp(b)} 米',
            'Төменде ${m2dp(a)} м · жоғарыда ${m2dp(b)} м',
            'Снизу ${m2dp(a)} м · сверху ${m2dp(b)} м',
            'Bottom ${m2dp(a)} m · top ${m2dp(b)} m',
            ky: 'Ылдыйда ${m2dp(a)} м · өйдөдө ${m2dp(b)} м',
            uz: 'Pastda ${m2dp(a)} m · tepada ${m2dp(b)} m')
        : tr3(
            '左边 ${m2dp(a)} 米 · 右边 ${m2dp(b)} 米',
            'Сол жақта ${m2dp(a)} м · оң жақта ${m2dp(b)} м',
            'Слева ${m2dp(a)} м · справа ${m2dp(b)} м',
            'Left ${m2dp(a)} m · right ${m2dp(b)} m',
            ky: 'Солдо ${m2dp(a)} м · оңдо ${m2dp(b)} м',
            uz: 'Chapda ${m2dp(a)} m · oʻngda ${m2dp(b)} m');
  }

  void beginWallStroke(Offset local, Size size) {
    drawingStrokeActive = true;
    lastWallSnap = null;
    drawingBefore = drawingOrigin;
    final hit = attachmentAt(local, size);
    strokeFromAttachment = hit != null;
    slideHost = null;
    if (hit != null) {
      drawingOrigin = hit;
      // Pulled from the middle of a wall, the new wall's foot follows the
      // finger along that wall until it is pulled into the room.
      slideHost = base.wallSegments.where((w) {
        final vertical = w.axis.dir == AxisDir.V;
        final along = vertical ? hit.dy : hit.dx;
        final cross = vertical ? hit.dx : hit.dy;
        return cross == w.axis.pos && along > w.start.pos && along < w.end.pos;
      }).firstOrNull;
    } else if (placingWallStart) {
      drawingOrigin = wallPoint(local, size);
      placingWallStart = false;
    }
    drawingEnd = null;
    drawConnected = false;
    alignGuide = null;
    spatialError = null;
    spatialDocument = null;
    spatialBase = null;
  }

  Map<String, dynamic> get drawingArguments => {
        'floorId': floor.id,
        'x0': drawingOrigin!.dx.round(),
        'y0': drawingOrigin!.dy.round(),
        'x1': drawingEnd!.dx.round(),
        'y1': drawingEnd!.dy.round()
      };

  void previewWallStroke(Offset local, Size size) {
    if (drawingOrigin == null) return;
    if (drawingEnd == null &&
        downPoint != null &&
        (local - downPoint!).distance * canvasZoom < 8) {
      return;
    }
    final painter = interactionPainter();
    final world = painter.worldPoint(local, size);
    final pixel = mmPerPixel(painter, size);
    slideNote = null;
    slideFoot(world.x, world.y);
    final snap = lastWallSnap = snapWallEnd(
        base, drawingOrigin!, Offset(world.x, world.y),
        connectRadius: 22 * pixel,
        alignRadius: 14 * pixel,
        previous: lastWallSnap);
    if (snap.end != drawingEnd && snap.connected && !drawConnected) {
      Haptic.tick();
      // Seen as well as felt: a ring leaves the joint.
      snapPulse = (snap.end, snapPulse.$2 + 1);
    }
    drawingEnd = snap.end;
    drawConnected = snap.connected;
    final guided = alignGuide != null;
    alignGuide = guideFor(snap);
    // Lining up with another wall is felt as the guide appears (a joint
    // has its own tick above); never per grid step.
    if (alignGuide != null && !guided && !snap.connected) Haptic.tick();
    if ((drawingEnd! - drawingOrigin!).distance < 300) {
      resetPreview();
      spatialDocument = null;
      spatialBase = null;
      spatialError = null;
      // Still on the wall: say where the new wall would stand.
      if (slideNote != null) {
        placementHint = tr3('$slideNote · 往里拖出墙', '$slideNote · ішке тартыңыз',
            '$slideNote · тяните внутрь', '$slideNote · drag inward',
            ky: '$slideNote · ичкери сүйрөңүз',
            uz: '$slideNote · ichkariga suring');
      }
      return;
    }
    final ok = tr3(
        '松手建墙，末端可以继续拖',
        'Жіберсеңіз қабырға салынады, ұшынан жалғастыруға болады',
        'Отпустите, чтобы построить стену; от её конца можно продолжить',
        'Release to build the wall; you can continue from its end',
        ky: 'Дубалды куруу үчүн коё бериңиз; анын учунан уланта аласыз',
        uz: 'Devorni qurish uchun qoʻyib yuboring; uning uchidan davom ettirishingiz mumkin');
    schedulePreview('AddDrawnWall', drawingArguments,
        ok: slideNote == null
            ? ok
            : '$slideNote · ${tr3('松手建墙', 'жіберіңіз', 'отпустите', 'release', ky: 'коё бериңиз', uz: 'qoʻyib yuboring')}',
        failed: tr3('此处无法建墙', 'Мұнда қабырға салу мүмкін емес',
            'Здесь нельзя построить стену', "Can't build a wall here",
            ky: 'Бул жерге дубал куруу мүмкүн эмес',
            uz: 'Bu yerga devor qurib boʻlmaydi'));
  }

  Future<void> addWallByLength() async {
    if (drawingOrigin == null) return;
    final value = await showDialog<WallLengthChoice>(
        context: context, builder: (_) => const WallLengthDialog());
    if (value == null || !mounted || drawingOrigin == null) return;
    final origin = drawingOrigin!;
    final delta = switch (value.direction) {
      'up' => Offset(0, value.length.toDouble()),
      'down' => Offset(0, -value.length.toDouble()),
      'left' => Offset(-value.length.toDouble(), 0),
      _ => Offset(value.length.toDouble(), 0)
    };
    final end = origin + delta;
    final before = history.present;
    action('AddDrawnWall', {
      'floorId': floor.id,
      'x0': origin.dx.round(),
      'y0': origin.dy.round(),
      'x1': end.dx.round(),
      'y1': end.dy.round()
    });
    if (history.present != before) setState(() => drawingOrigin = end);
  }

  String meters(num value) => m2dp(value);

  String get dragOntoWallHint => tr3(
      '拖到墙上，门窗会自动贴合',
      'Қабырғаға апарыңыз, есік-терезе өзі орнығады',
      'Перетащите на стену — окно или дверь встанет на место',
      'Drag onto a wall and the window or door snaps into place',
      ky: 'Дубалга сүйрөп келиңиз, терезе же эшик өз ордуна түшөт',
      uz: 'Devorga sudrab keling, deraza yoki eshik oʻz joyiga tushadi');

  bool get floorHasInnerWalls =>
      base.wallSegments.any((w) => w.axis.kind != 'boundary');

  bool get showWallCoach =>
      tool == EditorTool.drawWall &&
      !coachDismissed &&
      !drawingStrokeActive &&
      drawingOrigin == null &&
      menuWall == null &&
      !floorHasInnerWalls;

  bool get showStartCoach =>
      tool == EditorTool.browse &&
      !view3d &&
      !coachDismissed &&
      !floorHasInnerWalls &&
      floor.openings.isEmpty;

  String? get coachText => showWallCoach
      ? tr3(
          '按住橙色 ＋ 往里拖，松手就建好一面墙',
          'Сары ＋ белгісін ішке қарай тартыңыз, жіберсеңіз қабырға салынады',
          'Удерживайте оранжевый ＋ и тяните внутрь: отпустите, и стена построена',
          'Hold the orange ＋ and drag inward: release and the wall is built',
          ky:
              'Кызгылт сары ＋ белгисин кармап, ичкери сүйрөңүз: коё берсеңиз, дубал курулат',
          uz:
              'Toʻq sariq ＋ ni bosib turib ichkariga suring: qoʻyib yuborsangiz, devor quriladi')
      : showStartCoach
          ? (() {
              // The button by the name it has on screen: on a phone with a
              // room already, the bar calls it plain 房间.
              final button = phone && !emptyFloor
                  ? planPanelName(PlanPanel.room)
                  : tr3('加房间', 'Бөлме қосу', 'Добавить комнату',
                      'Add a room',
                      ky: 'Бөлмө кошуу', uz: 'Xona qoʻshish');
              return tr3(
                  '点下面的「$button」，一间一间放进去',
                  'Төмендегі «$button» батырмасымен бөлмелерді бір-бірлеп қойыңыз',
                  'Нажмите внизу «$button» и ставьте комнаты по одной',
                  'Tap “$button” below and put the rooms in one by one',
                  ky: 'Төмөндөгү «$button» баскычы менен бөлмөлөрдү бир-бирден коюңуз',
                  uz: 'Pastdagi “$button” ni bosib, xonalarni birma-bir qoʻying');
            })()
          : null;

  /// Dashed arrow from one outer plus into the house for the first wall.
  (Offset, Offset)? coachArrow(Size size) {
    if (!showWallCoach) return null;
    final points = visibleWallAttachments(size);
    if (points.isEmpty) return null;
    final width = base.axes.v.last.pos.toDouble();
    final depth = base.axes.h.last.pos.toDouble();
    final p = points.reduce((a, b) => b.dy > a.dy ? b : a);
    final inward = p.dy == depth
        ? const Offset(0, -1)
        : p.dy == 0
            ? const Offset(0, 1)
            : p.dx == 0
                ? const Offset(1, 0)
                : const Offset(-1, 0);
    final reach = math.min(3000.0, (inward.dx == 0 ? depth : width) * 0.35);
    return (p, p + inward * reach);
  }

  /// In-canvas label for the wall being drawn, resized or moved.
  /// What walls take from a room slid into a corner: the whole outer
  /// wall on one side, half an inner wall on the other.
  int get stampWalls =>
      history.present.defaults.outerWallThickness +
      history.present.defaults.innerWallThickness ~/ 2;

  String? get wallDraftLabel {
    if (roomStamp case final s? when !stampStair && spatialPreview != null) {
      String m(int v) => dec((v / 1000).toStringAsFixed(2));
      return '${tr3('净', 'таза', 'в свету', 'clear', ky: 'таза', uz: 'sof')} '
          '${m(s.w - stampWalls)} × ${m(s.d - stampWalls)} $unitM';
    }
    if (tool == EditorTool.drawWall &&
        drawingEnd != null &&
        drawingOrigin != null) {
      return '${meters((drawingEnd! - drawingOrigin!).distance)} $unitM';
    }
    if (wallGrip == null ||
        editPreviewStart == null ||
        editPreviewEnd == null) {
      return null;
    }
    if (editCommand == 'MoveDrawnWall' ||
        (wallGrip == WallGrip.middle && editStart != null)) {
      return tr3(
          '移动 ${meters((editPreviewStart! - editStart!).distance)} 米',
          'Жылжыту ${meters((editPreviewStart! - editStart!).distance)} м',
          'Сдвиг на ${meters((editPreviewStart! - editStart!).distance)} м',
          'Moved ${meters((editPreviewStart! - editStart!).distance)} m',
          ky: '${meters((editPreviewStart! - editStart!).distance)} м жылдырылды',
          uz: '${meters((editPreviewStart! - editStart!).distance)} m surildi');
    }
    return '${meters((editPreviewEnd! - editPreviewStart!).distance)} $unitM';
  }

  /// Live state while drawing or editing a wall: what will happen on release.
  ({String text, IconData icon, Color color})? get liveStatus {
    const good = Color(0xff286b50);
    const warn = Color(0xff8a5a00);
    const bad = Color(0xffa14539);
    const info = Color(0xff4a5548);
    if (tool == EditorTool.drawWall &&
        drawingStrokeActive &&
        drawingOrigin != null &&
        drawingEnd != null) {
      final length = (drawingEnd! - drawingOrigin!).distance;
      if (length < 300) {
        return (
          text: tr3(
              '继续拖动 · 墙至少 0.30 米',
              'Тарта беріңіз · қабырға кемінде 0,30 м',
              'Тяните дальше · стена не короче 0,30 м',
              'Keep dragging · walls are at least 0.30 m',
              ky: 'Сүйрөй бериңиз · дубалдар кеминде 0,30 м',
              uz: 'Surishda davom eting · devorlar kamida 0,30 m'),
          icon: YIcons.ruler,
          color: info
        );
      }
      if (spatialError != null) {
        return (text: spatialError!, icon: YIcons.block, color: bad);
      }
      final direction = drawingEnd!.dy == drawingOrigin!.dy
          ? tr3('横墙', 'Көлденең қабырға', 'Горизонтальная стена',
              'Horizontal wall', ky: 'Туурасынан дубал', uz: 'Gorizontal devor')
          : tr3('竖墙', 'Тік қабырға', 'Вертикальная стена', 'Vertical wall',
              ky: 'Тикесинен дубал', uz: 'Vertikal devor');
      return drawConnected
          ? (
              text: tr3(
                  '$direction ${meters(length)} 米 · 已连到墙',
                  '$direction ${meters(length)} м · қабырғаға жалғанды',
                  '$direction ${meters(length)} м · соединена со стеной',
                  '$direction ${meters(length)} m · joined to a wall',
                  ky: '$direction ${meters(length)} м · дубалга туташкан',
                  uz: '$direction ${meters(length)} m · devorga ulangan'),
              icon: YIcons.link,
              color: good
            )
          : (
              text: tr3(
                  '$direction ${meters(length)} 米 · 末端没连墙',
                  '$direction ${meters(length)} м · ұшы жалғанбаған',
                  '$direction ${meters(length)} м · конец не соединён',
                  '$direction ${meters(length)} m · end not joined',
                  ky: '$direction ${meters(length)} м · учу туташкан эмес',
                  uz: '$direction ${meters(length)} m · uchi ulanmagan'),
              icon: YIcons.linkOff,
              color: warn
            );
    }
    if (draggingAxis?.kind == 'boundary' && dragAttempted) {
      final width = dragArguments?['width'] as int?;
      final depth = dragArguments?['depth'] as int?;
      return dragValid && (width != null || depth != null)
          ? (
              text: width != null
                  ? tr3(
                      '房屋宽 ${meters(width)} 米 · 所有楼层一起改',
                      'Үй ені ${meters(width)} м · барлық қабат бірге өзгереді',
                      'Ширина дома ${meters(width)} м · меняются все этажи',
                      'House width ${meters(width)} m · all floors change',
                      ky:
                          'Үйдүн туурасы ${meters(width)} м · бардык кабаттар өзгөрөт',
                      uz:
                          'Uy eni ${meters(width)} m · barcha qavatlar oʻzgaradi')
                  : tr3(
                      '房屋长 ${meters(depth!)} 米 · 所有楼层一起改',
                      'Үй ұзындығы ${meters(depth)} м · барлық қабат бірге өзгереді',
                      'Длина дома ${meters(depth)} м · меняются все этажи',
                      'House length ${meters(depth)} m · all floors change',
                      ky: 'Үйдүн узундугу ${meters(depth)} м · бардык кабаттар өзгөрөт',
                      uz: 'Uy uzunligi ${meters(depth)} m · barcha qavatlar oʻzgaradi'),
              icon: YIcons.expand,
              color: good
            )
          : (
              text: placementHint ??
                  tr3(
                      '这个尺寸放不下已有的墙或房间',
                      'Бұл өлшемге бар қабырға не бөлме сыймайды',
                      'В этот размер не помещаются существующие стены или комнаты',
                      "Existing walls or rooms don't fit this size",
                      ky: 'Бар дубалдар же бөлмөлөр бул өлчөмгө батпайт',
                      uz: 'Mavjud devorlar yoki xonalar bu oʻlchamga sigʻmaydi'),
              icon: YIcons.block,
              color: bad
            );
    }
    if (draggingOpening != null && dragAttempted) {
      final name = openingName(draggingOpening!.opening);
      return dragValid
          ? (
              text: tr3(
                  '松手把$name放在这里',
                  '$name осында қою үшін жіберіңіз',
                  'Отпустите, чтобы поставить здесь: $name',
                  'Release to place here: $name',
                  ky: 'Бул жерге коюу үчүн коё бериңиз: $name',
                  uz: 'Bu yerga qoʻyish uchun qoʻyib yuboring: $name'),
              icon: YIcons.checkCircle,
              color: good
            )
          : (
              text: placementHint ??
                  tr3('这里放不下$name', '$name мұнда сыймайды',
                      'Здесь не помещается: $name', "Doesn't fit here: $name",
                      ky: 'Бул жерге батпайт: $name',
                      uz: 'Bu yerga sigʻmaydi: $name'),
              icon: YIcons.block,
              color: bad
            );
    }
    if (draggingNewOpening != null) {
      return openingDrop != null
          ? (
              text: tr3(
                  '已贴合墙面，松手放下${openingNames[draggingNewOpening]}',
                  'Қабырғаға орнықты, ${openingNames[draggingNewOpening]} қою үшін жіберіңіз',
                  'Привязано к стене, отпустите, чтобы поставить: ${openingNames[draggingNewOpening]}',
                  'Snapped to the wall, release to place: ${openingNames[draggingNewOpening]}',
                  ky: 'Дубалга жабышты, коюу үчүн коё бериңиз: ${openingNames[draggingNewOpening]}',
                  uz: 'Devorga yopishdi, qoʻyish uchun qoʻyib yuboring: ${openingNames[draggingNewOpening]}'),
              icon: YIcons.checkCircle,
              color: good
            )
          : (
              text: placementHint ??
                  tr3(
                      '拖到墙上，门窗会自动贴合',
                      'Қабырғаға апарыңыз, есік-терезе өзі орнығады',
                      'Перетащите на стену — окно или дверь встанет на место',
                      'Drag onto a wall and the window or door snaps into place',
                      ky: 'Дубалга сүйрөп келиңиз, терезе же эшик өз ордуна түшөт',
                      uz: 'Devorga sudrab keling, deraza yoki eshik oʻz joyiga tushadi'),
              icon: YIcons.tap,
              color: warn
            );
    }
    if (wallGrip != null && editPreviewStart != null) {
      if (spatialError != null) {
        return (text: spatialError!, icon: YIcons.block, color: bad);
      }
      if (editCommand == 'MoveDrawnWall') {
        return (
          text: tr3(
              '${wallDraftLabel!} · 相连的墙会跟着伸缩',
              '${wallDraftLabel!} · жалғас қабырғалар бірге созылады',
              '${wallDraftLabel!} · соединённые стены изменятся вместе',
              '${wallDraftLabel!} · joined walls change together',
              ky: '${wallDraftLabel!} · туташкан дубалдар бирге өзгөрөт',
              uz: '${wallDraftLabel!} · ulangan devorlar birga oʻzgaradi'),
          icon: YIcons.move,
          color: good
        );
      }
      if (wallGrip == WallGrip.middle) {
        return (text: wallDraftLabel!, icon: YIcons.move, color: good);
      }
      return drawConnected
          ? (
              text: tr3(
                  '墙长 ${wallDraftLabel!} · 已连到墙',
                  'Қабырға ${wallDraftLabel!} · қабырғаға жалғанды',
                  'Стена ${wallDraftLabel!} · соединена со стеной',
                  'Wall ${wallDraftLabel!} · joined to a wall',
                  ky: 'Дубал ${wallDraftLabel!} · дубалга туташкан',
                  uz: 'Devor ${wallDraftLabel!} · devorga ulangan'),
              icon: YIcons.link,
              color: good
            )
          : (
              text: tr3(
                  '墙长 ${wallDraftLabel!} · 这一端没连墙',
                  'Қабырға ${wallDraftLabel!} · бұл ұшы жалғанбаған',
                  'Стена ${wallDraftLabel!} · этот конец не соединён',
                  "Wall ${wallDraftLabel!} · this end isn't joined",
                  ky: 'Дубал ${wallDraftLabel!} · бул учу туташкан эмес',
                  uz: 'Devor ${wallDraftLabel!} · bu uchi ulanmagan'),
              icon: YIcons.linkOff,
              color: warn
            );
    }
    return null;
  }

  Widget statusChip() {
    final status = liveStatus;
    Widget card(Widget child) => Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: floatingSurface(Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: child))));
    if (status != null) {
      return IgnorePointer(
          child: Semantics(
              liveRegion: true,
              child: card(Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(status.icon, size: 20, color: status.color),
                const SizedBox(width: 8),
                Flexible(
                    child: Text(coreMessage(status.text),
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: status.color)))
              ]))));
    }
    return const SizedBox.shrink();
  }

  /// Where floating status and menus may start inside the plan sheet.
  double get overlayTop => 52;

  String get interactionHint =>
      (placementHint == null ? null : coreMessage(placementHint!)) ??
      (phone && tool == EditorTool.drawWall
          ? tr3('按住 ＋ 拖出新墙', '＋ ұстап қабырға тартыңыз',
              'Зажмите ＋ и вытяните стену', 'Hold ＋ and drag out a wall',
              ky: '＋ кармап дубал сүйрөңүз', uz: '＋ ni bosib devor chizing')
          : tool == EditorTool.drawWall
          ? tr3(
              '按住 ＋ 拖出新墙 · 点墙修改 · 拖空白处移动画布',
              '＋ белгісін ұстап қабырға тартыңыз · қабырғаны басып өзгертіңіз · бос жерді сүйреп жылжытыңыз',
              'Зажмите ＋ и вытяните стену · нажмите на стену, чтобы изменить · тяните пустое место, чтобы сдвинуть чертёж',
              'Hold ＋ and drag out a wall · tap a wall to edit · drag empty space to pan the drawing',
              ky:
                  '＋ белгисин кармап дубал сүйрөңүз · түзөтүү үчүн дубалды басыңыз · чиймени жылдыруу үчүн бош жерди сүйрөңүз',
              uz:
                  '＋ ni bosib turib devor chizing · tahrirlash uchun devorga bosing · chizmani surish uchun boʻsh joyni suring')
          : tool == EditorTool.selectWall
              ? tr3(
                  '点墙修改 · 拖 ＋ 接墙 · 拖空白处移动画布',
                  'Қабырғаны басып өзгертіңіз · ＋ белгісінен жалғаңыз · бос жерді сүйреп жылжытыңыз',
                  'Нажмите на стену, чтобы изменить · тяните ＋, чтобы пристроить стену · тяните пустое место, чтобы сдвинуть чертёж',
                  'Tap a wall to edit · drag ＋ to add a wall · drag empty space to pan the drawing',
                  ky:
                      'Түзөтүү үчүн дубалды басыңыз · дубал кошуу үчүн ＋ белгисин сүйрөңүз · чиймени жылдыруу үчүн бош жерди сүйрөңүз',
                  uz:
                      'Tahrirlash uchun devorga bosing · devor qoʻshish uchun ＋ ni suring · chizmani surish uchun boʻsh joyni suring')
              : tool == EditorTool.editWall
                  ? tr3(
                      '拖两端改长度 · 拖墙身移动',
                      'Ұштарын сүйреп ұзындығын, денесін сүйреп орнын өзгертіңіз',
                      'Перетащите концы, чтобы изменить длину, или саму стену, чтобы переместить',
                      'Drag the ends to change the length, or the wall itself to move it',
                      ky:
                          'Узундугун өзгөртүү үчүн учтарын, жылдыруу үчүн дубалдын өзүн сүйрөңүз',
                      uz:
                          'Uzunlikni oʻzgartirish uchun uchlarini, surish uchun devorning oʻzini suring')
                  : stairStamping
                      ? tr3(
                          '拖动楼梯到想要的位置，一般靠墙角放',
                          'Баспалдақты керек жерге сүйреңіз, әдетте бұрышқа қойылады',
                          'Перетащите лестницу на место, обычно её ставят в угол',
                          'Drag the stairs into place; they usually go in a corner',
                          ky: 'Тепкичти ордуна сүйрөңүз; адатта ал бурчта болот',
                          uz: 'Zinapoyani joyiga suring; odatda u burchakda boʻladi')
                      : stamping
                          ? tr3('拖动房间到想要的位置，靠近墙会自动贴上', 'Бөлмені керек жерге сүйреңіз, қабырғаға жақындаса өзі жабысады', 'Перетащите комнату на место: у стены она прилипнет сама', 'Drag the room into place: it snaps to walls by itself', ky: 'Бөлмөнү ордуна сүйрөңүз: ал дубалдарга өзү жабышат', uz: 'Xonani joyiga suring: u devorlarga oʻzi yopishadi')
                          : spatialTool
                              ? (tool == EditorTool.split ? tr3('拉一条横线或竖线，松手分房', 'Көлденең не тік сызық тартып, жіберсеңіз бөлінеді', 'Проведите горизонтальную или вертикальную линию и отпустите — комната разделится', 'Draw a horizontal or vertical line and release to split the room', ky: 'Туурасынан же тикесинен сызык чийип, бөлмөнү бөлүү үчүн коё бериңиз', uz: 'Gorizontal yoki vertikal chiziq torting va xonani boʻlish uchun qoʻyib yuboring') : tr3('从一角拖到另一角，松手创建房间', 'Бір бұрыштан екіншісіне тартып жіберсеңіз, бөлме жасалады', 'Протяните от одного угла к другому и отпустите — комната будет создана', 'Drag from one corner to the other and release to create the room', ky: 'Бир бурчтан экинчисине чейин сүйрөп, бөлмө түзүү үчүн коё бериңиз', uz: 'Bir burchakdan ikkinchisigacha suring va xona yaratish uchun qoʻyib yuboring'))
                              : tool == EditorTool.resize
                                  ? tr3('拖右边或上边的圆形手柄改长宽 · 所有楼层一起改', 'Оң не жоғарғы дөңгелек тұтқаны сүйреп өлшемін өзгертіңіз · барлық қабат бірге өзгереді', 'Тяните круглую ручку справа или сверху, чтобы изменить размер · меняются все этажи', 'Drag the round handle on the right or top to resize · all floors change', ky: 'Өлчөмүн өзгөртүү үчүн оңдогу же үстүдөгү тегерек туткаянды сүйрөңүз · бардык кабаттар өзгөрөт', uz: 'Oʻlchamni oʻzgartirish uchun oʻngdagi yoki tepadagi yumaloq tutqichni suring · barcha qavatlar oʻzgaradi')
                                  : tr3('拖动画布 · 点选对象调整 · 双指缩放', 'Сызбаны сүйреп жылжытыңыз · нысанды басып өзгертіңіз · екі саусақпен үлкейтіңіз', 'Тяните, чтобы сдвинуть чертёж · нажмите на объект, чтобы изменить · масштаб двумя пальцами', 'Drag to pan the drawing · tap an item to edit · pinch to zoom', ky: 'Чиймени жылдыруу үчүн сүйрөңүз · түзөтүү үчүн нерсени басыңыз · чоңойтуу үчүн эки манжа менен кыпчыңыз', uz: 'Chizmani surish uchun suring · tahrirlash uchun elementga bosing · kattalashtirish uchun ikki barmoq bilan qisib-oching'));

  MouseCursor canvasCursor = MouseCursor.defer;

  /// What the mouse pointer would do here, shown before pressing.
  MouseCursor hoverCursor(Offset local, Size size) {
    if (view3d) return MouseCursor.defer;
    final wallTools =
        tool == EditorTool.drawWall || tool == EditorTool.editWall;
    if (wallTools && editStart != null && editEnd != null) {
      final painter = interactionPainter();
      final a = painter.point(editStart!.dx, editStart!.dy, size);
      final b = painter.point(editEnd!.dx, editEnd!.dy, size);
      final grips = wallGrips(a, b, zoom: canvasZoom);
      final vertical = editStart!.dx == editEnd!.dx;
      for (final end in [grips.start, grips.end]) {
        if ((local - end).distance * canvasZoom <= 24) {
          return vertical
              ? SystemMouseCursors.resizeUpDown
              : SystemMouseCursors.resizeLeftRight;
        }
      }
      if (distanceToSegment(local, a, b) * canvasZoom <= 18) {
        return SystemMouseCursors.move;
      }
    }
    if (tool == EditorTool.resize) {
      final painter = interactionPainter();
      final width = base.axes.v.last.pos.toDouble();
      final depth = base.axes.h.last.pos.toDouble();
      if ((local - painter.point(width, depth / 2, size)).distance *
              canvasZoom <=
          28) {
        return SystemMouseCursors.resizeLeftRight;
      }
      if ((local - painter.point(width / 2, depth, size)).distance *
              canvasZoom <=
          28) {
        return SystemMouseCursors.resizeUpDown;
      }
    }
    if ((tool == EditorTool.drawWall || tool == EditorTool.selectWall) &&
        attachmentAt(local, size) != null) {
      return SystemMouseCursors.click;
    }
    if (openingAt(local, size) != null) return SystemMouseCursors.grab;
    if ((browse || wallTools || tool == EditorTool.selectWall) &&
        wallAtPoint(local, size, radius: 16) != null) {
      return SystemMouseCursors.click;
    }
    return browse || wallTools || tool == EditorTool.selectWall
        ? SystemMouseCursors.grab
        : MouseCursor.defer;
  }

  /// Saved state at a glance: icon plus a word, red when saving failed.
  Widget saveIndicator() {
    final failed = status == _SaveStatus.failed;
    final color = failed ? Theme.of(context).colorScheme.error : null;
    return Semantics(
        liveRegion: true,
        label: status.label,
        child: ExcludeSemantics(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(
              failed
                  ? YIcons.alert
                  : saving
                      ? YIcons.refresh
                      : dirty
                          ? YIcons.edit
                          : YIcons.checkCircle,
              size: 14,
              color: color),
          const SizedBox(width: 2),
          Flexible(
              child: Text(
                  saving
                      ? tr3('保存中', 'Сақталуда', 'Сохранение', 'Saving',
                          ky: 'Сакталууда', uz: 'Saqlanmoqda')
                      : switch (status) {
                          _SaveStatus.saved => tr3(
                              '已保存', 'Сақталды', 'Сохранено', 'Saved',
                              ky: 'Сакталды', uz: 'Saqlandi'),
                          _SaveStatus.indexPending => tr3('已保存', 'Сақталды', 'Сохранено', 'Saved', ky: 'Сакталды', uz: 'Saqlandi'),
                          _SaveStatus.unsaved => tr3(
                              '未保存', 'Сақталмаған', 'Не сохранено', 'Not saved',
                              ky: 'Сакталган жок', uz: 'Saqlanmagan'),
                          _SaveStatus.failed => tr3('保存失败', 'Сақталмады',
                              'Ошибка сохранения', 'Save failed',
                              ky: 'Сактоо ишке ашкан жок',
                              uz: 'Saqlab boʻlmadi'),
                        },
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: color))),
        ])));
  }

  /// Esc steps back one level: an unfinished gesture, then the selection
  /// or menu, then the tool.
  void escape() {
    setState(() {
      final busy = drawingStrokeActive ||
          wallGrip != null ||
          dragAttempted ||
          spatialStart != null ||
          furnitureGrip != null ||
          utilityDown != null ||
          draggingOpening != null;
      final selected = menuWall != null ||
          editStart != null ||
          selectedRoomId != null ||
          selectedOpeningId != null ||
          selectedFurnitureId != null ||
          selectedUtilityId != null;
      if (busy) {
        cancelDrag();
      } else if (selected) {
        clearSelection();
        clearWallSelection();
        if (tool == EditorTool.editWall) tool = EditorTool.browse;
      } else {
        resetInteraction();
      }
      placementHint = null;
    });
  }

  @override
  Widget build(BuildContext context) => PerfMeter(child: buildPage(context));

  Widget buildPage(BuildContext context) {
    watchLang(context);
    // The professional switch changes which pages are listed.
    ref.watch(settingsProvider.select((s) => s.pro));
    final t = Tokens.of(context);
    safeInsets = MediaQuery.paddingOf(context);
    final spatial = costView && tab == 'ext';
    final walkedIn = tab == 'walk' && (phone || compact);
    return PopScope(
        // On a phone the other pages open over the drawing; back returns
        // to it before it leaves the design.
        canPop: !spatial && !dirty && !phonePage && !walkedIn,
        onPopInvokedWithResult: (didPop, result) async {
          if (!didPop && spatial) {
            backFromCost();
            return;
          }
          // In from the 3D view, so back is out to it.
          if (!didPop && walkedIn) {
            showTab('ext');
            return;
          }
          if (!didPop && phonePage && tab == 'cost' && costOpen != null) {
            openCost(null);
            return;
          }
          if (!didPop && phonePage) {
            showTab('plan');
            return;
          }
          if (!didPop) {
            await save();
            if (!context.mounted) return;
            if (!dirty) {
              Navigator.pop(context);
            } else if (status == _SaveStatus.failed) {
              // Storage refuses the save: say so and let the person
              // choose, rather than a back that does nothing.
              await leaveUnsaved();
            }
          }
        },
        child: CallbackShortcuts(
            bindings: {
              for (final meta in [false, true]) ...{
                SingleActivator(LogicalKeyboardKey.keyZ,
                    control: !meta, meta: meta): undo,
                SingleActivator(LogicalKeyboardKey.keyZ,
                    control: !meta, meta: meta, shift: true): redo,
              },
              const SingleActivator(LogicalKeyboardKey.keyY, control: true):
                  redo,
              const SingleActivator(LogicalKeyboardKey.escape): spatial ? backFromCost : escape,
              const SingleActivator(LogicalKeyboardKey.delete): deleteSelection,
              const SingleActivator(LogicalKeyboardKey.backspace):
                  deleteSelection,
            },
            child: Focus(
                autofocus: true,
                child: Scaffold(
                    backgroundColor: t.bg,
                    bottomNavigationBar:
                        _wallTrial == null ? null : wallTrialBar(_wallTrial!),
                    body: SafeArea(
                        child: LayoutBuilder(builder: (context, constraints) {
                      // Short screens (landscape phones) merge the header
                      // into the tab bar and put tools beside the plan.
                      compact = constraints.maxHeight < 640 &&
                          constraints.maxWidth > constraints.maxHeight;
                      final wide = !compact && constraints.maxWidth >= 1000;
                      phone = !compact && !wide;
                      if (spatial) {
                        return Stack(fit: StackFit.expand, children: [
                          Offstage(offstage: budgetDetailsOpen,
                              child: TickerMode(enabled: !budgetDetailsOpen, child: sceneTab(wide))),
                          if (budgetDetailsOpen)
                            Material(color: t.bg, child: Column(children: [
                              Row(children: [
                                BackButton(key: const Key('budget-back-to-model'), onPressed: backFromCost),
                                Expanded(child: Text(budgetDetailsLabel, style: Theme.of(context).textTheme.titleMedium)),
                                const VoiceSlot(),
                              ]),
                              Expanded(child: costTab(wide)),
                            ])),
                        ]);
                      }
                      if (phone) return phoneBody();
                      return Center(
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1440),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (compact)
                                      compactBar()
                                    else ...[
                                      editorHeader(wide),
                                      groupedTabs(),
                                    ],
                                    Expanded(child: tabBody(wide)),
                                  ])));
                    }))))));
  }
}
