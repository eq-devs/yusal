import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/state/plan_cover.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

HouseDocument? _document(DesignSnapshot? snapshot) {
  final text = snapshot?.planJson;
  if (text == null) return null;
  return loadHouse(utf8.encode(text)).document;
}

/// The ground-floor plan as a cover, for houses published without a
/// picture. Loads the snapshot once and keeps the parsed, derived plan;
/// shows nothing (the cover's paper) while loading or if unavailable.
///
/// Once loaded it draws in the very first frame: a house page, or the
/// card's picture flying into it, builds a new cover, and waiting a frame
/// for the cache would flash the empty placeholder.
class PlanCover extends StatelessWidget {
  const PlanCover({super.key, required this.snapshotId, this.postId});
  final String snapshotId;
  final String? postId;

  static final _cache = <String, _CoverPlan?>{};

  @override
  Widget build(BuildContext context) {
    if (_cache.containsKey(snapshotId)) {
      return _CoverSheet(plan: _cache[snapshotId]);
    }
    return Live<DesignSnapshot?>(
        provider: coverSnapshotProvider((snapshotId, postId)),
        loading: const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
        builder: (context, snap) => _CoverSheet(
            plan: _cache.containsKey(snapshotId)
                ? _cache[snapshotId]
                : _cache[snapshotId] = _CoverPlan.of(_document(snap))));
  }
}

/// A plan ready to paint: derived once, not on every frame of a flight.
class _CoverPlan {
  _CoverPlan(this.doc, this.floor);
  final HouseDocument doc;
  final DerivedFloor floor;

  static _CoverPlan? of(HouseDocument? doc) => doc == null || doc.floors.isEmpty
      ? null
      : _CoverPlan(doc, deriveHouse(doc).floors.first);
}

class _CoverSheet extends StatelessWidget {
  const _CoverSheet({required this.plan});
  final _CoverPlan? plan;

  @override
  Widget build(BuildContext context) {
    final p = plan;
    if (p == null) return const SizedBox.shrink();
    final rooms = p.doc.floors.first.rooms;
    return RepaintBoundary(
        child: ColoredBox(
            color: YTokens.paper,
            child: CustomPaint(
                painter: FloorPlanPainter(
                    p.floor.base,
                    {for (final r in rooms) r.id: ''},
                    {for (final r in rooms) r.id: roomColors[r.type]!},
                    openings: p.floor.openings,
                    stairs: p.floor.stairs,
                    furniture: p.doc.extras.furniture,
                    showDimensions: false,
                    showLabels: false,
                    viewportInsets: const EdgeInsets.all(18)))));
  }
}

/// The rooms of a published plan a comment can point at, floor by floor
/// as drawn: their ids and the names shown on the plan.
List<({String id, String name})> planRooms(DesignSnapshot? snapshot) => [
      for (final f in _document(snapshot)?.floors ?? const <Floor>[])
        for (final r in f.rooms) (id: r.id, name: shownRoomName(r))
    ];

/// The floor of a published plan with one room marked, for a comment that
/// points at it: [builder] gets the drawing and the room's name, or nulls
/// while the plan loads, when it cannot be read, or has no such room.
class RoomOnPlan extends StatelessWidget {
  const RoomOnPlan(
      {super.key,
      required this.snapshotId,
      required this.roomId,
      required this.builder,
      this.postId});
  final String snapshotId;
  final String? postId;
  final String roomId;
  final Widget Function(BuildContext context, Widget? plan, String? name)
      builder;

  @override
  Widget build(BuildContext context) => Live<DesignSnapshot?>(
      provider: coverSnapshotProvider((snapshotId, postId)),
      loading: builder(context, null, null),
      error: (context, _) => builder(context, null, null),
      builder: (context, snap) {
        final doc = _document(snap);
        final at =
            doc?.floors.indexWhere((f) => f.rooms.any((r) => r.id == roomId)) ??
                -1;
        if (doc == null || at < 0) return builder(context, null, null);
        final rooms = doc.floors[at].rooms;
        final floor = deriveHouse(doc).floors[at];
        return builder(
            context,
            RepaintBoundary(
                child: ColoredBox(
                    color: YTokens.paper,
                    child: CustomPaint(
                        painter: FloorPlanPainter(
                            floor.base,
                            {for (final r in rooms) r.id: ''},
                            // The room in the accent; the rest step back.
                            {
                              for (final r in rooms)
                                r.id: r.id == roomId
                                    ? YTokens.of(context).accent
                                    : Color.lerp(
                                        roomColors[r.type], YTokens.paper, 0.6)!
                            },
                            openings: floor.openings,
                            stairs: floor.stairs,
                            furniture: doc.extras.furniture,
                            showDimensions: false,
                            showLabels: false,
                            viewportInsets: const EdgeInsets.all(18))))),
            shownRoomName(rooms.firstWhere((r) => r.id == roomId)));
      });
}

/// Shared public entry point. Never opens the editor or writes local projects.
class PlanAttachment extends StatelessWidget {
  const PlanAttachment(
      {super.key, required this.snapshot, this.hidden = false});
  final DesignSnapshot? snapshot;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final doc = hidden ? null : _document(snapshot);
    final available = !hidden && (doc != null || snapshot?.preview != null);
    final t = YTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(tr3(
          '设计图纸', 'Жоба сызбалары', 'Чертежи проекта', 'Design drawings',
          ky: 'Долбоордун чиймелери', uz: 'Loyiha chizmalari')),
      if (available) ...[
        // The plan itself is the way in: large, with a corner that says
        // it opens.
        Semantics(
            button: true,
            label: tr3('打开图纸', 'Сызбаны ашу', 'Открыть чертёж', 'Open the plan',
                ky: 'Чиймени ачуу', uz: 'Chizmani ochish'),
            child: InkWell(
                key: const Key('plan-open'),
                borderRadius: BorderRadius.circular(YRadius.card),
                onTap: () => _open(context),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(YRadius.card),
                    child: Stack(children: [
                      SizedBox(
                          height: 240,
                          width: double.infinity,
                          child: ExcludeSemantics(
                              child: _Sheet(
                                  document: doc,
                                  snapshot: snapshot!,
                                  floor: 0,
                                  quiet: true))),
                      PositionedDirectional(
                          end: 10,
                          bottom: 10,
                          child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                  color: t.card, shape: BoxShape.circle),
                              child:
                                  Icon(YIcons.expand, size: 18, color: t.ink))),
                    ])))),
      ] else
        Text(hidden
            ? tr3(
                '图纸未公开，可联系发布者',
                'Сызба жарияланбаған, автормен байланысыңыз',
                'Чертежи скрыты — свяжитесь с автором',
                'Drawings are hidden; contact the author',
                ky: 'Чиймелер жашырылган; автор менен байланышыңыз',
                uz: 'Chizmalar yashirilgan; muallif bilan bogʻlaning')
            : tr3(
                '此内容暂未附可查看的图纸，请联系发布者补充',
                'Көруге болатын сызба тіркелмеген. Автордан сұраңыз.',
                'Чертежи пока не приложены. Попросите автора добавить их.',
                'No drawings attached yet. Ask the author to add them.',
                ky: 'Азырынча чиймелер тиркелген жок. Авторду аларды кошууну сураныңыз.',
                uz: 'Hozircha chizmalar biriktirilmagan. Muallifdan ularni qoʻshishni soʻrang.')),
    ]);
  }

  void _open(BuildContext context) => Navigator.of(context).push(
      LightboxRoute<void>(builder: (_) => PlanViewer(snapshot: snapshot!)));
}

/// The switch between a published house's plan and the house standing: on
/// its cover and in the opened drawings.
class PlanOrHouse extends StatelessWidget {
  const PlanOrHouse(
      {super.key,
      required this.threeD,
      required this.onChanged,
      this.onPaper = false});
  final bool threeD;
  final ValueChanged<bool> onChanged;

  /// On the drawing itself, not on the page's own ground.
  final bool onPaper;

  @override
  Widget build(BuildContext context) => Segments<bool>(
      value: threeD,
      items: [
        (false, tr3('平面', 'Жоспар', 'План', 'Plan', ky: 'План', uz: 'Reja')),
        (true, tr3('立体', '3D', '3D', '3D', ky: '3D', uz: '3D')),
      ],
      fill: !onPaper,
      onPaper: onPaper,
      onChanged: onChanged);
}

/// A published house standing, as a picture: it does not turn, so the page
/// it is on still scrolls under the finger.
class StandingHouse extends StatefulWidget {
  const StandingHouse({super.key, required this.snapshot});
  final DesignSnapshot snapshot;

  @override
  State<StandingHouse> createState() => _StandingHouseState();
}

class _StandingHouseState extends State<StandingHouse> {
  late final doc = _document(widget.snapshot);
  late final derived = doc == null ? null : deriveHouse(doc!);

  @override
  Widget build(BuildContext context) => doc == null
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: ClipRect(
              child: SceneView(
                  doc: doc!,
                  derived: derived!,
                  roomName: shownRoomName,
                  settings: SceneSettings(
                      furniture: false,
                      site: false,
                      dark: YTokens.of(context).dark),
                  walk: false)));
}

class PlanViewer extends StatefulWidget {
  const PlanViewer(
      {super.key,
      required this.snapshot,
      this.threeD = false,
      this.title,
      this.restore = false});
  final DesignSnapshot snapshot;

  /// Opens on the house standing rather than on its plan.
  final bool threeD;

  /// Said in place of the house's name.
  final String? title;

  /// An earlier version of one's own house: it can be put back, which
  /// closes the viewer with true.
  final bool restore;
  @override
  State<PlanViewer> createState() => _PlanViewerState();
}

class _PlanViewerState extends State<PlanViewer> {
  late final HouseDocument? document = _document(widget.snapshot);

  /// Worked out once: a new one on every build started the scene again.
  late final derived = document == null ? null : deriveHouse(document!);
  final transform = TransformationController();
  int floor = 0;
  late bool threeD = widget.threeD;
  bool roof = true;
  int viewToken = 0;
  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doc = document;
    final t = YTokens.of(context);
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.title ?? widget.snapshot.projectName,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
                tooltip: tr3('重置缩放', 'Масштабты қалпына келтіру',
                    'Сбросить масштаб', 'Reset zoom',
                    ky: 'Масштабды баштапкы абалга келтирүү',
                    uz: 'Masshtabni asliga qaytarish'),
                onPressed: () => setState(() {
                      transform.value = Matrix4.identity();
                      viewToken++;
                    }),
                icon: const Icon(YIcons.fit)),
          ]),
      body: SafeArea(
          child: Column(children: [
        if (doc != null)
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: SizedBox(
                  width: double.infinity,
                  child: PlanOrHouse(
                      key: const Key('viewer-view'),
                      threeD: threeD,
                      onChanged: (v) => setState(() => threeD = v)))),
        Expanded(
            child: Stack(children: [
          Positioned.fill(
              child: threeD && doc != null
                  // The ground reaches past the view's edge.
                  ? ClipRect(
                      child: SceneView(
                          doc: doc,
                          derived: derived!,
                          roomName: shownRoomName,
                          settings: SceneSettings(
                              roof: roof,
                              furniture: false,
                              site: false,
                              dark: t.dark),
                          walk: false,
                          viewToken: viewToken))
                  : ClipRect(
                      child: InteractiveViewer(
                      transformationController: transform,
                      minScale: 1,
                      maxScale: 8,
                      child: SizedBox.expand(
                          child: _Sheet(
                              document: doc,
                              snapshot: widget.snapshot,
                              floor: floor)),
                    ))),
          // The floors, or the roof, on a bar that floats over the
          // drawing's lower edge, as the design tool's does.
          if (doc != null && (threeD || doc.floors.length > 1))
            Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Center(
                    child: Material(
                        color: t.card,
                        elevation: 3,
                        shadowColor: t.shadow,
                        shape: const StadiumBorder(),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (threeD)
                                        FilterPill(
                                            key: const Key('viewer-roof'),
                                            label: tr3(
                                                '屋顶', 'Шатыр', 'Крыша', 'Roof',
                                                ky: 'Чатыр', uz: 'Tom'),
                                            selected: roof,
                                            onTap: () =>
                                                setState(() => roof = !roof))
                                      else
                                        for (var i = 0;
                                            i < doc.floors.length;
                                            i++) ...[
                                          if (i > 0) const SizedBox(width: 4),
                                          FilterPill(
                                              key: Key('viewer-floor-$i'),
                                              label: floorDisplayName(
                                                  doc.floors[i].name),
                                              selected: floor == i,
                                              onTap: () => setState(() {
                                                    floor = i;
                                                    transform.value =
                                                        Matrix4.identity();
                                                  })),
                                        ],
                                    ])))))),
        ])),
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: widget.restore
                ? SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                        key: const Key('viewer-restore'),
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(tr3('恢复到这一版', 'Осы нұсқаға қайту',
                            'Вернуть эту версию', 'Go back to this version',
                            ky: 'Ушул версияга кайтуу',
                            uz: 'Shu versiyaga qaytish'))))
                : Text(
                    tr3(
                        '设计图不替代专业施工图。',
                        'Бұл кәсіби құрылыс сызбасы емес.',
                        'План не заменяет рабочую документацию.',
                        "The plan doesn't replace working drawings.",
                        ky: 'План иштөөчү чиймелерди алмаштырбайт.',
                        uz: 'Reja ishchi chizmalarni almashtirmaydi.'),
                    textAlign: TextAlign.center,
                    style: YText.caption.copyWith(color: t.muted))),
      ])),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet(
      {required this.document,
      required this.snapshot,
      required this.floor,
      this.quiet = false});
  final HouseDocument? document;
  final DesignSnapshot snapshot;
  final int floor;

  /// Small, on the house's page: the rooms and their names, no dimensions.
  final bool quiet;
  @override
  Widget build(BuildContext context) {
    final doc = document;
    if (doc == null) {
      final bytes = snapshot.preview;
      if (bytes == null) {
        return Center(
            child: Text(tr3('图纸暂不可用', 'Сызба қолжетімсіз', 'Чертежи недоступны',
                'Drawings unavailable',
                ky: 'Чиймелер жеткиликсиз', uz: 'Chizmalar mavjud emas')));
      }
      return Image.memory(imageBytes(bytes),
          fit: BoxFit.contain,
          errorBuilder: (_, error, stack) => Center(
              child: Text(tr3('预览图无法读取', 'Көріністі оқу мүмкін емес',
                  'Не удалось прочитать изображение', "Couldn't read the image",
                  ky: 'Сүрөттү окуу мүмкүн болбоду',
                  uz: 'Rasmni oʻqib boʻlmadi'))));
    }
    final derived = deriveHouse(doc).floors[floor];
    return ColoredBox(
        color: YTokens.paper,
        child: CustomPaint(
          painter: FloorPlanPainter(
              derived.base,
              {
                for (final room in doc.floors[floor].rooms)
                  room.id: shownRoomName(room)
              },
              {
                for (final room in doc.floors[floor].rooms)
                  room.id: roomColors[room.type]!
              },
              openings: derived.openings,
              stairs: derived.stairs,
              showDimensions: !quiet,
              // Room for the north mark beside the plan's corner.
              viewportInsets: quiet
                  ? const EdgeInsets.only(top: 44, bottom: 8)
                  : EdgeInsets.zero,
              northAngleDeg: doc.footprint.northAngleDeg),
        ));
  }
}
