import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// What holds the house up and is not in the estimate: the total is short
/// of it and has to say so. Pure Dart.

enum StructureGap {
  /// Taken out of the estimate, and nobody has said the house does without.
  leftOut,

  /// The system has it, and the project's size is not given.
  size,

  /// Its size is given, and not where it stands.
  place,

  /// Its size is given, and not its bars.
  steel,
}

const memberLines = {
  MemberKind.column: 'column',
  MemberKind.tie: 'tieColumn',
  MemberKind.beam: 'beam',
};

/// The kinds of members the system is made of.
List<MemberKind> membersOf(StructureSystem? s) => switch (s) {
      StructureSystem.frame => const [MemberKind.column, MemberKind.beam],
      StructureSystem.confined => const [MemberKind.tie],
      _ => const [],
    };

/// Members the system needs and the project has not given, by the line of
/// the estimate they belong to.
Map<String, StructureGap> memberGaps(HouseDocument doc, DerivedHouse derived) {
  final spec = doc.extras.structure;
  final got = memberTakeoff(doc, derived);
  return {
    for (final k in MemberKind.values)
      if (!spec.notNeeded.contains(memberLines[k]))
        if (_gap(spec, got, k) case final gap?) memberLines[k]!: gap
  };
}

StructureGap? _gap(StructureSpec spec, MemberTakeoff got, MemberKind k) {
  final groups = spec.of(k);
  if (groups.isEmpty) {
    return membersOf(spec.system).contains(k) ? StructureGap.size : null;
  }
  if (groups.any((g) =>
      got.lost.any((l) => l.startsWith('${g.id}: ')) ||
      !got.members.any((m) => m.group.id == g.id))) {
    return StructureGap.place;
  }
  return groups.any((g) => g.bars == 0) ? StructureGap.steel : null;
}
