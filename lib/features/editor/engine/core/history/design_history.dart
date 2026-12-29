import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/document/site_records.dart';

/// Undo and redo over whole-document snapshots.
///
/// Snapshots share every unchanged object with their neighbours (documents
/// are immutable), so a step costs what the edit changed, not the house.
/// The design's name and dates ([Meta]) are not part of undo: [rename]
/// changes them without a step, and undo keeps the current ones.
class DesignHistory {
  DesignHistory(HouseDocument doc, {this.limit = 100}) : _present = doc;

  /// How many steps back undo reaches.
  final int limit;
  HouseDocument _present;
  final List<HouseDocument> _past = [];
  final List<HouseDocument> _future = [];

  /// Whether a group is open, and whether it has taken its one step yet.
  bool _grouping = false;
  bool _groupStepped = false;

  /// While a group waits, a change is made by hand: a step of its own.
  bool _groupPaused = false;

  HouseDocument get present => _present;
  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _future.isNotEmpty;
  int get undoDepth => _past.length;

  /// Makes [next] the present as one undo step. Returns false, and changes
  /// nothing, when [next] designs the same house.
  bool commit(HouseDocument next) {
    if (extractDesignState(next) == extractDesignState(_present)) return false;
    // What happened on the site is not a change to the house: writing it
    // down is no undo step, and redo is kept.
    if (onlySiteRecords(_present, next)) {
      _present = next;
      return true;
    }
    final grouped = _grouping && !_groupPaused;
    if (!(grouped && _groupStepped)) {
      _past.add(_present);
      if (_past.length > limit) _past.removeAt(0);
      // After a change by hand the group's next one starts a new step.
      _groupStepped = grouped;
    }
    _present = next;
    _future.clear();
    return true;
  }

  /// Takes in the entries another device wrote, found in [saved].
  void takeEvents(HouseDocument saved) =>
      _present = withEventsOf(_present, saved);

  /// Takes entry [id] out of the book of the site: it was never written
  /// down. One that was is taken back by another entry instead.
  void dropEvent(String id) {
    final cost = _present.extras.cost;
    _present = withExtras(
        _present,
        _present.extras.copyWith(
            cost: cost.copyWith(
                details: cost.details.copyWith(events: [
          for (final e in cost.details.events)
            if (e.id != id) e
        ]))));
  }

  /// Changes the design's name and dates without an undo step.
  void rename(Meta meta) =>
      _present = composeDocument(meta, extractDesignState(_present));

  void reset(HouseDocument doc) {
    _present = doc;
    _past.clear();
    _future.clear();
    _grouping = false;
    _groupStepped = false;
  }

  /// Starts a group: every commit until [endGroup] undoes as one step.
  /// One spoken sentence can run several commands.
  void beginGroup() {
    _grouping = true;
    _groupStepped = false;
    _groupPaused = false;
  }

  /// Between these the group takes no commits: the sentence is waiting for
  /// its next command, and what changes meanwhile is the user's own.
  void pauseGroup() => _groupPaused = true;
  void resumeGroup() => _groupPaused = false;

  void endGroup() {
    _grouping = false;
    _groupPaused = false;
    _groupStepped = false;
  }

  void undo() {
    if (!canUndo) return;
    endGroup();
    _future.add(_present);
    _present = _withCurrentMeta(_past.removeLast());
  }

  void redo() {
    if (!canRedo) return;
    endGroup();
    _past.add(_present);
    _present = _withCurrentMeta(_future.removeLast());
  }

  /// Going back in the drawing does not take back what the site wrote down.
  HouseDocument _withCurrentMeta(HouseDocument doc) {
    final restored = withSiteRecords(doc, _present);
    return restored.meta == _present.meta
        ? restored
        : composeDocument(_present.meta, extractDesignState(restored));
  }
}
