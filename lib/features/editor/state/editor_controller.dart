import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/history/design_history.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/service/storage/project_store.dart';

/// The open design's state on disk. An edit makes it unsaved; a save
/// leaves it saved (or saved with the project index still to repair), or
/// unsaved again when it changed meanwhile, or failed, which retries every
/// five seconds until a save works.
enum SaveStatus {
  saved('已保存'),
  indexPending('已保存，索引待恢复'),
  unsaved('未保存'),
  failed('保存失败');

  const SaveStatus(this.label);

  /// What screen readers are told, as before.
  final String label;
}

/// The design open in the editor: the house and its undo history, the floor
/// being edited, what is picked on it, and whether it is saved.
///
/// Every change to the house goes through [commit], [commitState], [undo],
/// [redo] or [rename] (`test/architecture_test.dart` holds the rest of the
/// app to reading [history]); [run] works a command out without changing
/// anything. The screen calls these
/// inside its own `setState`, so a change to the house notifies nobody;
/// listeners hear about the save state, which changes on its own.
class EditorController extends ChangeNotifier {
  EditorController(
      {required HouseDocument document,
      required this.store,
      required this.projectId,
      this.onFirstSaveFailure})
      : history = DesignHistory(document) {
    derive();
  }

  final ProjectStore store;
  final String projectId;

  /// Called once when saving starts to fail, to tell the user.
  final VoidCallback? onFirstSaveFailure;

  final DesignHistory history;

  HouseDocument get document => history.present;

  /// The floor being edited, by its place in the house.
  int floorIndex = 0;
  Floor get floor => document.floors[floorIndex];

  /// The house's geometry, worked out by [derive] after each change. A
  /// drag may show a preview in its place until the next [derive].
  late DerivedHouse derived;

  /// The edited floor's geometry. A drag may show a preview in its place.
  late FloorBase base;

  String? selectedRoomId;
  String? selectedOpeningId;
  String? selectedFurnitureId;

  /// Works the geometry out again for the house as it stands, keeping the
  /// edited floor within the house.
  void derive() {
    floorIndex = floorIndex.clamp(0, document.floors.length - 1);
    derived = deriveHouse(document);
    base = derived.floors[floorIndex].base;
  }

  /// The current design state, extracted once per document so repeated
  /// previews during a drag reuse it (and its cached validation).
  UndoableDesignState get presentState {
    if (!identical(_presentSource, document)) {
      _presentSource = document;
      _presentState = extractDesignState(document);
    }
    return _presentState;
  }

  HouseDocument? _presentSource;
  late UndoableDesignState _presentState;

  /// What command [kind] with [args] would make of the house, changing
  /// nothing.
  CommandResult run(String kind, Map<String, dynamic> args) => executeCommand(
      presentState,
      DesignCommand(kind, args),
      CommandContext(
          newId: () => const Uuid().v4(),
          now: () => DateTime.now().toUtc().toIso8601String()));

  /// Makes [state] the house as one undo step, keeping its name and dates.
  /// False, changing nothing, when it is the same house.
  bool commitState(UndoableDesignState state) =>
      history.commit(composeDocument(document.meta, state));

  /// Makes [next] the house as one undo step. False when it is the same
  /// house.
  bool commit(HouseDocument next) => history.commit(next);

  void undo() => history.undo();
  void redo() => history.redo();

  /// Every commit until [endGroup] undoes as one step, as for one spoken
  /// sentence.
  void beginGroup() => history.beginGroup();
  void endGroup() => history.endGroup();
  void pauseGroup() => history.pauseGroup();
  void resumeGroup() => history.resumeGroup();

  /// Renames the design, without an undo step.
  void rename(String name) {
    final meta = document.meta;
    history.rename(Meta(
        name: name,
        createdAt: meta.createdAt,
        updatedAt: DateTime.now().toUtc().toIso8601String()));
    markChanged();
  }

  // Saving.

  // The persisted revision, independent of undo snapshots and their metadata.
  String? _savedRevision;
  String get savedRevision => _savedRevision ?? document.meta.updatedAt;

  bool dirty = false;
  bool saving = false;
  SaveStatus status = SaveStatus.saved;
  Timer? _timer;
  Future<void>? _pendingSave;
  bool _disposed = false;

  /// The house changed: it saves itself shortly.
  void markChanged() {
    dirty = true;
    status = SaveStatus.unsaved;
    _schedule(const Duration(milliseconds: 1500));
  }

  /// Forgets the unsaved change, as when the user leaves without it.
  void discardChanges() {
    _timer?.cancel();
    dirty = false;
  }

  void _schedule(Duration after) {
    _timer?.cancel();
    _timer = Timer(after, save);
  }

  /// Saves now if anything is unsaved, after any save already running.
  Future<void> save() async {
    _timer?.cancel();
    while (_pendingSave != null) {
      await _pendingSave;
    }
    if (!dirty) return;
    final operation = _saveOnce();
    _pendingSave = operation;
    try {
      await operation;
    } finally {
      if (identical(_pendingSave, operation)) _pendingSave = null;
    }
  }

  /// Keeps site entry [id], just added to the house, on disk now. When that
  /// fails the entry is out of the house again, and the answer is false.
  Future<bool> keepEntry(String id) async {
    await save();
    if (status != SaveStatus.failed) return true;
    history.dropEvent(id);
    return false;
  }

  Future<void> _saveOnce() async {
    final doc = document;
    var failed = false;
    if (!_disposed) {
      saving = true;
      notifyListeners();
    }
    try {
      final first = store.neverSaved(projectId);
      final saved = await store.saveProject(projectId, doc);
      _savedRevision = saved.meta.updatedAt;
      if (first) Funnel.designFirstSaved();
      if (!_disposed) {
        dirty = document != doc;
        history.takeEvents(saved);
        status = dirty
            ? SaveStatus.unsaved
            : store.indexWarning != null
                ? SaveStatus.indexPending
                : SaveStatus.saved;
        notifyListeners();
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'editor.save');
      failed = true;
      if (!_disposed) {
        final firstFailure = status != SaveStatus.failed;
        status = SaveStatus.failed;
        notifyListeners();
        if (firstFailure) onFirstSaveFailure?.call();
      }
    } finally {
      saving = false;
      if (failed && !_disposed) {
        _schedule(const Duration(seconds: 5));
      } else if (!_disposed && dirty && document != doc) {
        _schedule(const Duration(milliseconds: 1500));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
