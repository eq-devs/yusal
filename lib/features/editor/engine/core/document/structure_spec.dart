import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/document/house_extras.dart';

/// What carries the house, as the engineer says it. Nothing here is worked
/// out by the app: a system nobody has named is null, and a column nobody
/// has given a size to is missing from the take-off and said to be missing.
/// It never says that a wall or a column is strong enough.

/// Walls laid first and held by cast ties and belts; a cast frame filled
/// with masonry; or masonry that carries by itself.
enum StructureSystem { confined, frame, bearing }

/// A column of a frame, a tie column cast between laid walls, or a beam of
/// a frame over the walls.
enum MemberKind { column, tie, beam }

/// The walls a beam runs over.
enum BeamOver { outside, bearing }

/// Lintels cast in place, or bought ready made.
enum LintelKind { cast, precast }

/// Members of one section: how many bars, and where they stand.
@immutable
class MemberGroup {
  MemberGroup(
      {required this.id,
      required this.kind,
      required this.width,
      required this.depth,
      this.bars = 0,
      this.barDia = 12,
      this.stirrupDia = 6,
      this.stirrupStep = 200,
      this.cover = 30,
      List<String> floors = const [],
      List<String> at = const [],
      this.over = BeamOver.bearing,
      this.inSlab = true})
      : floors = List.unmodifiable(floors),
        at = List.unmodifiable(at);
  final String id;
  final MemberKind kind;

  /// The section, mm: along x and along y of the plan for a column, across
  /// the wall and in height for a beam.
  final int width;
  final int depth;

  /// Bars along it; 0 while the drawing has not been given, and then the
  /// steel is missing rather than none.
  final int bars;
  final int barDia;
  final int stirrupDia;
  final int stirrupStep;
  final int cover;

  /// Floor ids; empty is every floor.
  final List<String> floors;

  /// Where columns stand: `x/y`, the ids of the two axes that cross there,
  /// so that they move with the walls.
  final List<String> at;
  final BeamOver over;

  /// The height of a beam is measured to the top of the slab cast with it.
  final bool inSlab;

  static String place(String x, String y) => '$x/$y';

  MemberGroup copyWith(
          {int? width,
          int? depth,
          int? bars,
          int? barDia,
          int? stirrupDia,
          int? stirrupStep,
          int? cover,
          List<String>? floors,
          List<String>? at,
          BeamOver? over,
          bool? inSlab}) =>
      MemberGroup(
          id: id,
          kind: kind,
          width: width ?? this.width,
          depth: depth ?? this.depth,
          bars: bars ?? this.bars,
          barDia: barDia ?? this.barDia,
          stirrupDia: stirrupDia ?? this.stirrupDia,
          stirrupStep: stirrupStep ?? this.stirrupStep,
          cover: cover ?? this.cover,
          floors: floors ?? this.floors,
          at: at ?? this.at,
          over: over ?? this.over,
          inSlab: inSlab ?? this.inSlab);

  String? get problem => id.isEmpty ||
          width < 100 ||
          width > 2000 ||
          depth < 100 ||
          depth > 2000 ||
          bars < 0 ||
          bars > 40 ||
          barDia < 6 ||
          barDia > 40 ||
          stirrupDia < 4 ||
          stirrupDia > 16 ||
          stirrupStep < 50 ||
          stirrupStep > 500 ||
          cover < 10 ||
          cover * 2 >= width ||
          cover * 2 >= depth ||
          at.any((p) => p.split('/').length != 2)
      ? '柱梁尺寸无效'
      : null;

  Json toJson() => {
        'id': id,
        'kind': kind.name,
        'width': width,
        'depth': depth,
        if (bars != 0) 'bars': bars,
        'barDia': barDia,
        'stirrupDia': stirrupDia,
        'stirrupStep': stirrupStep,
        'cover': cover,
        if (floors.isNotEmpty) 'floors': floors,
        if (at.isNotEmpty) 'at': [...at]..sort(),
        if (kind == MemberKind.beam) 'over': over.name,
        if (kind == MemberKind.beam && !inSlab) 'inSlab': false,
      };

  static MemberGroup fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    int i(String k, int or) => r.integer(m[k], p / k, or);
    List<String> texts(String k) {
      final l = r.list(m[k], p / k);
      return [for (var i = 0; i < l.length; i++) r.text(l[i], p / k / i)];
    }

    return MemberGroup(
        id: r.text(m['id'], p / 'id'),
        kind: r.en(m['kind'], p / 'kind', MemberKind.values, MemberKind.column),
        width: i('width', 0),
        depth: i('depth', 0),
        bars: i('bars', 0),
        barDia: i('barDia', 12),
        stirrupDia: i('stirrupDia', 6),
        stirrupStep: i('stirrupStep', 200),
        cover: i('cover', 30),
        floors: texts('floors'),
        at: texts('at'),
        over: r.en(m['over'], p / 'over', BeamOver.values, BeamOver.bearing),
        inSlab: r.flag(m['inSlab'], p / 'inSlab', true));
  }
}

/// Concrete as the project names it. The class (B) is a strength that was
/// tested, the mark (M) what a plant calls its mix: one is never turned
/// into the other. Empty is not said.
@immutable
class ConcreteSpec {
  const ConcreteSpec(
      {this.strength = '',
      this.mark = '',
      this.slump = '',
      this.frost = '',
      this.water = '',
      this.density = 0});
  final String strength;
  final String mark;
  final String slump;
  final String frost;
  final String water;

  /// kg/m³; 0 is not said.
  final int density;

  static final _form = {
    'strength': RegExp(r'^B\d{1,2}(\.\d)?$'),
    'mark': RegExp(r'^M\d{2,4}$'),
    'slump': RegExp(r'^P\d$'),
    'frost': RegExp(r'^F\d{2,4}$'),
    'water': RegExp(r'^W\d{1,2}$'),
  };

  Map<String, String> get _texts => {
        'strength': strength,
        'mark': mark,
        'slump': slump,
        'frost': frost,
        'water': water
      };

  bool get isEmpty => _texts.values.every((v) => v.isEmpty) && density == 0;

  String? get problem =>
      _texts.entries.any((e) => e.value.isNotEmpty && !fits(e.key, e.value)) ||
              density != 0 && (density < 300 || density > 5000)
          ? '混凝土标号无效'
          : null;

  static bool fits(String field, String value) =>
      _form[field]?.hasMatch(value) ?? false;

  /// What a design wrote as one line, `B20 (M250) · W6 · F150`, field by
  /// field; what is not there stays unsaid.
  static ConcreteSpec parse(String text) {
    String find(String pattern) =>
        RegExp('(?<![A-Za-z0-9.])$pattern(?![A-Za-z0-9])')
            .firstMatch(text)
            ?.group(0) ??
        '';
    return ConcreteSpec(
        strength: find(r'B\d{1,2}(?:\.\d)?'),
        mark: find(r'M\d{2,4}'),
        slump: find(r'P\d'),
        frost: find(r'F\d{2,4}'),
        water: find(r'W\d{1,2}'));
  }

  /// One line again, as drawings and suppliers write it.
  String get text => [
        if (strength.isNotEmpty || mark.isNotEmpty)
          strength.isEmpty
              ? mark
              : mark.isEmpty
                  ? strength
                  : '$strength ($mark)',
        if (slump.isNotEmpty) slump,
        if (water.isNotEmpty) water,
        if (frost.isNotEmpty) frost,
      ].join(' · ');

  Json toJson() => {
        for (final e in _texts.entries)
          if (e.value.isNotEmpty) e.key: e.value,
        if (density != 0) 'density': density,
      };
  static ConcreteSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    String t(String k) => r.text(m[k], p / k);
    return ConcreteSpec(
        strength: t('strength'),
        mark: t('mark'),
        slump: t('slump'),
        frost: t('frost'),
        water: t('water'),
        density: r.integer(m['density'], p / 'density', 0));
  }
}

/// Reinforcing steel as it is sold: its class, the length of a bar, and the
/// weight of a metre by the maker's list where it is not the usual one.
@immutable
class SteelSpec {
  SteelSpec(
      {this.grade = '',
      this.barLength = 11700,
      Map<String, int> gramsPerM = const {}})
      : gramsPerM = Map.unmodifiable(gramsPerM);
  final String grade;

  /// mm.
  final int barLength;

  /// Grams, by diameter.
  final Map<String, int> gramsPerM;

  bool get isDefault =>
      grade.isEmpty && barLength == 11700 && gramsPerM.isEmpty;

  String? get problem => grade.length > 20 ||
          barLength < 1000 ||
          barLength > 18000 ||
          gramsPerM.entries.any((e) {
            final d = int.tryParse(e.key);
            return d == null || d < 4 || d > 60 || e.value < 50;
          })
      ? '钢筋规格无效'
      : null;

  Json toJson() => {
        if (grade.isNotEmpty) 'grade': grade,
        if (barLength != 11700) 'barLength': barLength,
        if (gramsPerM.isNotEmpty)
          'gramsPerM': {
            for (final k in gramsPerM.keys.toList()..sort()) k: gramsPerM[k]
          },
      };
  static SteelSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    return SteelSpec(
        grade: r.text(m['grade'], p / 'grade'),
        barLength: r.integer(m['barLength'], p / 'barLength', 11700),
        gramsPerM: {
          if (m['gramsPerM'] != null)
            for (final e in r.obj(m['gramsPerM'], p / 'gramsPerM').entries)
              e.key: r.integer(e.value, p / 'gramsPerM' / e.key, 0)
        });
  }
}

/// Lines of the estimate that hold the house up. One of them left out is
/// not a saving: until the project says it is not needed, it is missing.
const bearingLines = {
  'concrete',
  'rebar',
  'masonryExt',
  'ringBeam',
  'lintel',
  'tieColumn',
  'column',
  'beam',
  'floorSlab',
  'stair',
  'roofSlab',
  'roofFrame',
};

@immutable
class StructureSpec {
  StructureSpec(
      {this.system,
      this.approved = false,
      List<MemberGroup> members = const [],
      List<String> notNeeded = const [],
      this.lintels = LintelKind.cast,
      this.concrete = const ConcreteSpec(),
      SteelSpec? steel})
      : steel = steel ?? SteelSpec(),
        members = List.unmodifiable(members),
        notNeeded = List.unmodifiable(notNeeded);

  static final none = StructureSpec();

  /// Null when nobody has said: a design made before there was a choice is
  /// not taken for one an engineer called load-bearing masonry.
  final StructureSystem? system;

  /// An engineer has confirmed the system and the sizes.
  final bool approved;
  final List<MemberGroup> members;

  /// Of [bearingLines], those the project says this house does without.
  final List<String> notNeeded;
  final LintelKind lintels;

  /// The concrete of columns, beams, belts and slabs. The foundation has
  /// its own.
  final ConcreteSpec concrete;
  final SteelSpec steel;

  Iterable<MemberGroup> of(MemberKind kind) =>
      members.where((m) => m.kind == kind);

  StructureSpec copyWith(
          {StructureSystem? Function()? system,
          bool? approved,
          List<MemberGroup>? members,
          List<String>? notNeeded,
          LintelKind? lintels,
          ConcreteSpec? concrete,
          SteelSpec? steel}) =>
      StructureSpec(
          system: system == null ? this.system : system(),
          approved: approved ?? this.approved,
          members: members ?? this.members,
          notNeeded: notNeeded ?? this.notNeeded,
          lintels: lintels ?? this.lintels,
          concrete: concrete ?? this.concrete,
          steel: steel ?? this.steel);

  Json toJson() => {
        if (system != null) 'system': system!.name,
        if (approved) 'approved': true,
        if (members.isNotEmpty)
          'members': [for (final m in members) m.toJson()],
        if (notNeeded.isNotEmpty) 'notNeeded': [...notNeeded]..sort(),
        if (lintels != LintelKind.cast) 'lintels': lintels.name,
        if (!concrete.isEmpty) 'concrete': concrete.toJson(),
        if (!steel.isDefault) 'steel': steel.toJson(),
      };
  bool get isDefault => toJson().isEmpty;

  static StructureSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    final members = r.list(m['members'], p / 'members');
    final not = r.list(m['notNeeded'], p / 'notNeeded');
    return StructureSpec(
        system: m['system'] == null
            ? null
            : r.en(m['system'], p / 'system', StructureSystem.values,
                StructureSystem.bearing),
        approved: r.flag(m['approved'], p / 'approved', false),
        members: [
          for (var i = 0; i < members.length; i++)
            MemberGroup.fromJson(members[i], p / 'members' / i, r)
        ],
        notNeeded: [
          for (var i = 0; i < not.length; i++)
            r.text(not[i], p / 'notNeeded' / i)
        ],
        lintels: r.en(
            m['lintels'], p / 'lintels', LintelKind.values, LintelKind.cast),
        concrete: m['concrete'] == null
            ? const ConcreteSpec()
            : ConcreteSpec.fromJson(m['concrete'], p / 'concrete', r),
        steel: m['steel'] == null
            ? null
            : SteelSpec.fromJson(m['steel'], p / 'steel', r));
  }

  /// What is wrong with it, by path; empty when nothing is.
  Iterable<(String, String)> problems(String p) sync* {
    final seen = <String>{};
    for (final (i, m) in members.indexed) {
      if (m.problem case final text?) yield ('$p/members/$i', text);
      if (!seen.add(m.id)) yield ('$p/members/$i/id', '柱梁编号重复');
    }
    for (final k in notNeeded) {
      if (!bearingLines.contains(k)) yield ('$p/notNeeded', '未知的构件');
    }
    if (concrete.problem case final text?) yield ('$p/concrete', text);
    if (steel.problem case final text?) yield ('$p/steel', text);
  }
}
