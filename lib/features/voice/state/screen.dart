import 'package:flutter/widgets.dart';

import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/model/form.dart';
import 'package:yusal/features/voice/model/names.dart';

/// A page's contract with the voice layer: what it is, what it shows and
/// what can be done on it. Pages keep their state privately, so each one
/// says this itself.
///
/// ```dart
/// class _DemandDetailState extends State<DemandDetailPage>
///     with VoiceScreen {
///   @override
///   String get screenId => 'demand.detail';
/// }
/// ```
mixin VoiceScreen<T extends StatefulWidget> on State<T> {
  /// Stable dotted name: "demand.detail".
  String get screenId;

  /// What is on screen right now that an action can act on.
  List<Entity> get entities => const [];

  /// Ids of the actions that belong to this page.
  List<String> get actions => const [];

  /// Whether the assistant's orb shows on this page. Off where it would
  /// only be in the way, as beside a conversation's own input.
  bool get showsAssistant => true;

  /// One line for the language model about what the page shows.
  String get summary => '';

  /// What the page holds in detail, as a few lines of text for the
  /// language model. Sent with every step, so keep it short.
  String get scene => '';

  /// What is open and in hand beyond [scene]: the page, a picked wall, the
  /// part or stage whose cost is open.
  Map<String, Object?> get inHand => const {};

  /// The inputs showing that voice can fill.
  List<VoiceField> get fields => const [];

  /// Sends what the page has filled in, as its main button does. Null
  /// when the page has nothing to send.
  Future<void> Function()? get voiceSubmit => null;

  @override
  void initState() {
    super.initState();
    VoiceScreens._mounted.add(this);
  }

  @override
  void dispose() {
    VoiceScreens._mounted.remove(this);
    super.dispose();
  }
}

/// The pages that are alive and have a contract.
abstract final class VoiceScreens {
  static final _mounted = <VoiceScreen>[];

  /// The names pages give what they show. One list for as long as the app
  /// runs, so a page opened again gives the names it gave before.
  static VoiceNames names = VoiceNames();

  static Iterable<VoiceScreen> get mounted => _mounted;

  /// The page the user is looking at: the newest one whose route is on
  /// top. Null while a page or dialog without a contract covers it, so
  /// voice never acts on something hidden.
  static VoiceScreen? get current {
    for (final s in _mounted.reversed) {
      if (ModalRoute.of(s.context)?.isCurrent ?? true) return s;
    }
    return null;
  }

  /// What an action may read right now: the current page and what it
  /// shows. [told], [seen] and [ids] are what the language model knows of it.
  static ActionContext context(VoiceRepositories repos,
      {required bool loggedIn, Set<String>? told, List<Entity>? seen, Set<String>? ids}) {
    final screen = current;
    return ActionContext(
        repos: repos,
        loggedIn: loggedIn,
        entities: screen?.entities ?? const [],
        told: told,
        seen: seen,
        ids: ids,
        page: screen?.context);
  }
}

/// What the editor lets the assistant do with materials and builders.
abstract interface class HouseDesk {
  /// What each material that can be chosen would change the budget by; of
  /// [part] of the house, or all. Opens the cost there.
  Map<String, Object?> options(String? part);

  /// Builds [group] from [material]: what it was, and the budget before and
  /// after. Null when the estimate has no such material.
  ({CommandResult result, String was, int before, int after})? choose(
      String group, String material);

  /// Each opens what the user finishes by hand.
  void openRegions();
  void openBuilderLinks();
  void openExport();
}

/// Implemented by the design editor so design actions can reach it.
abstract interface class DesignHost {
  /// The floor being edited.
  String get currentFloorId;

  HouseDocument get document;

  HouseDesk get desk;

  /// Geometry of the floor being edited.
  FloorBase get floorBase;

  /// Runs a design command without showing its failure: the caller
  /// reports it.
  CommandResult runDesign(String kind, Map<String, dynamic> args);

  /// False when there is nothing to undo.
  bool undoDesign();

  /// False when there is nothing to redo.
  bool redoDesign();

  /// Between these, every change undoes as one step.
  void beginUndoGroup();
  void endUndoGroup();

  /// Between these, inside a group, a change is the user's own: it undoes
  /// by itself.
  void pauseUndoGroup();
  void resumeUndoGroup();

  /// Puts [doc]'s design in place of the current one, as one undoable
  /// change. The design keeps its name and file.
  void replaceDesign(HouseDocument doc);

  /// Writes unsaved changes now, before the editor is closed.
  Future<void> saveNow();

  /// Selects the room, opening or piece of furniture with [id] on the
  /// floor being edited, as a tap on it would. False when it is not there.
  bool select(String id);

  /// Shows the floor with [floorId]. False when there is none.
  bool showFloor(String floorId);
  void showTab(String value);

  /// Opens the 3D cost view on a part of the house (the whole house when
  /// null) and returns what it comes to.
  Map<String, Object?> showCost(String? part);

  /// Opens the cost view and returns where the house could be built for
  /// less: each way with what it saves and what speaks against it.
  Map<String, Object?> showSavings();

  /// Opens the house as it is built and returns how far [funds] builds
  /// it; the money kept with the design when null.
  Map<String, Object?> showFunds(num? funds);
  void showRoomWalk(String roomId);
  void showSharedWall(WallSegment wall);
  ActionResult previewWallMove(String grow, String shrink, int? distance,
      {double? minRemainingArea, double? targetArea});
  ActionResult finishWallPreview(String token, {required bool apply});
}
