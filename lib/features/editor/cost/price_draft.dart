import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';

/// The house tried another way on the price pages: changes that wait
/// beside the design until they are taken, let go, or kept as a plan.
/// They stay through every page, and through closing the app.
extension PriceDraftPart on HouseEditorState {
  String get priceDraftKey => 'cost_draft_${widget.entry.id}';

  /// What the draft comes to, worked out once for one house, draft and
  /// price list; null when nothing is tried.
  DraftSum? get draftSumNow {
    final draft = priceDraft;
    if (draft.isEmpty) return null;
    final doc = history.present;
    final kept = draftKept;
    if (kept != null &&
        identical(kept.$1, doc) &&
        identical(kept.$2, draft) &&
        identical(kept.$3, priceBook)) {
      return kept.$4;
    }
    final sum = draftSum(doc, draft,
        context: CommandContext(
            newId: () => const Uuid().v4(),
            now: () => DateTime.now().toUtc().toIso8601String()),
        estimate: (d) => houseEstimate(d,
            book: priceBook, currency: languageCurrency));
    draftKept = (doc, draft, priceBook, sum);
    return sum;
  }

  /// How far [after] is from [before] as the two are shown: a difference a
  /// person can check by taking one figure on the page from the other.
  double shownGap(double after, double before) =>
      (after.round() - before.round()) + 0.0;

  /// The house with [draft] on it, whatever is tried now: for setting one
  /// way beside another before either is tried.
  ({HouseDocument doc, CostEstimate estimate, DraftSum? sum}) houseWith(
      CostDraft draft) {
    final now = history.present;
    if (draft.isEmpty) return (doc: now, estimate: estimate, sum: null);
    final kept = draftTries;
    final tries = kept != null &&
            identical(kept.$1, now) &&
            identical(kept.$2, priceBook)
        ? kept.$3
        : <String, DraftSum>{};
    draftTries = (now, priceBook, tries);
    final sum = tries[jsonEncode(draft.toJson())] ??= draftSum(now, draft,
        context: CommandContext(
            newId: () => const Uuid().v4(),
            now: () => DateTime.now().toUtc().toIso8601String()),
        estimate: (d) =>
            houseEstimate(d, book: priceBook, currency: languageCurrency));
    return (doc: sum.doc, estimate: sum.after, sum: sum);
  }

  /// Reads the draft put away for this design. What was tried before the
  /// reading came back stays on top of it.
  Future<void> loadPriceDraft() async {
    if (draftRead) return;
    draftRead = true;
    var was = const CostDraft();
    try {
      final prefs = await SharedPreferences.getInstance();
      was = CostDraft.fromJson(jsonDecode(prefs.getString(priceDraftKey) ?? '[]'));
    } on FormatException {
      // A draft that cannot be read is no draft.
    }
    if (!mounted || was.isEmpty) return;
    var draft = was;
    for (final c in priceDraft.changes) {
      draft = draft.put(c);
    }
    update(() => priceDraft = draft);
  }

  void _keepDraft(CostDraft draft) {
    update(() => priceDraft = draft);
    // Only what counts is kept: a change back to what the house has is none.
    final tidy = draftSumNow?.draft ?? const CostDraft();
    if (!tidy.sameAs(draft)) priceDraft = tidy;
    _storeDraft(priceDraft);
  }

  Future<void> _storeDraft(CostDraft draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (draft.isEmpty) {
        await prefs.remove(priceDraftKey);
      } else {
        await prefs.setString(priceDraftKey, jsonEncode(draft.toJson()));
      }
    } catch (e, s) {
      // The draft is still on screen; it is only not there after a restart.
      FirebaseSetup.report(e, s, where: 'cost_draft.store');
    }
  }

  /// Tries [change] on the house; nothing is written into the design.
  void tryChange(DraftChange change) => _keepDraft(priceDraft.put(change));

  /// Lets one change go.
  void dropChange(String slot) => _keepDraft(priceDraft.without(slot));

  /// Lets all of it go.
  void dropDraft() => _keepDraft(const CostDraft());

  /// Makes the draft the house, as one step that can be undone. False when
  /// there was nothing to take.
  bool takeDraft() {
    final sum = draftSumNow;
    if (sum == null || sum.draft.isEmpty) return false;
    final at = floorIndex;
    replaceDesign(sum.doc);
    // The materials changed, not the floors: stay on the one looked at.
    update(() => floorIndex = at);
    _keepDraft(const CostDraft());
    return true;
  }

  /// Keeps the house of the draft as plan [name], and lets the draft go:
  /// the house itself stays as it was.
  Future<void> keepDraftAsPlan(String name) async {
    final sum = draftSumNow;
    if (sum == null) return;
    final derived = deriveHouse(sum.doc);
    final split = costBreakdown(sum.doc, derived, estimate: sum.after);
    await storeCostPlans([
      ...(costPlans ?? const <SavedPlan>[]).where((p) => p.name != name),
      SavedPlan.of(name, sum.doc, split, design: encodeHouse(sum.doc))
    ]);
    if (mounted) _keepDraft(const CostDraft());
  }
}
