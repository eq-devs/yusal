import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/util/wall_snap.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/theme.dart' show YTokens;
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/ui/scope.dart' show pushPage;
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/storage/project_store.dart' show notBackedUpText;
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/features/editor/state/editor_controller.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What the plan tells the user: coach marks, hints, the cursor and the save state.
extension HintsPart on HouseEditorState {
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
          ky: 'Кызгылт сары ＋ белгисин кармап, ичкери сүйрөңүз: коё берсеңиз, дубал курулат',
          uz: 'Toʻq sariq ＋ ni bosib turib ichkariga suring: qoʻyib yuborsangiz, devor quriladi')
      : showStartCoach
          ? (() {
              // The button by the name it has on screen: on a phone with a
              // room already, the bar calls it plain 房间.
              final button = phone && !emptyFloor
                  ? planPanelName(PlanPanel.room)
                  : tr3('加房间', 'Бөлме қосу', 'Добавить комнату', 'Add a room',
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
          ? tr3(
              '按住 ＋ 拖出新墙', '＋ ұстап қабырға тартыңыз', 'Зажмите ＋ и вытяните стену', 'Hold ＋ and drag out a wall',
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
                              '拖动楼梯到想要的位置，一般靠墙角放', 'Баспалдақты керек жерге сүйреңіз, әдетте бұрышқа қойылады', 'Перетащите лестницу на место, обычно её ставят в угол', 'Drag the stairs into place; they usually go in a corner',
                              ky: 'Тепкичти ордуна сүйрөңүз; адатта ал бурчта болот',
                              uz: 'Zinapoyani joyiga suring; odatda u burchakda boʻladi')
                          : stamping
                              ? tr3('拖动房间到想要的位置，靠近墙会自动贴上', 'Бөлмені керек жерге сүйреңіз, қабырғаға жақындаса өзі жабысады', 'Перетащите комнату на место: у стены она прилипнет сама', 'Drag the room into place: it snaps to walls by itself', ky: 'Бөлмөнү ордуна сүйрөңүз: ал дубалдарга өзү жабышат', uz: 'Xonani joyiga suring: u devorlarga oʻzi yopishadi')
                              : spatialTool
                                  ? (tool == EditorTool.split ? tr3('拉一条横线或竖线，松手分房', 'Көлденең не тік сызық тартып, жіберсеңіз бөлінеді', 'Проведите горизонтальную или вертикальную линию и отпустите — комната разделится', 'Draw a horizontal or vertical line and release to split the room', ky: 'Туурасынан же тикесинен сызык чийип, бөлмөнү бөлүү үчүн коё бериңиз', uz: 'Gorizontal yoki vertikal chiziq torting va xonani boʻlish uchun qoʻyib yuboring') : tr3('从一角拖到另一角，松手创建房间', 'Бір бұрыштан екіншісіне тартып жіберсеңіз, бөлме жасалады', 'Протяните от одного угла к другому и отпустите — комната будет создана', 'Drag from one corner to the other and release to create the room', ky: 'Бир бурчтан экинчисине чейин сүйрөп, бөлмө түзүү үчүн коё бериңиз', uz: 'Bir burchakdan ikkinchisigacha suring va xona yaratish uchun qoʻyib yuboring'))
                                  : tool == EditorTool.resize
                                      ? tr3('拖右边或上边的圆形手柄改长宽 · 所有楼层一起改', 'Оң не жоғарғы дөңгелек тұтқаны сүйреп өлшемін өзгертіңіз · барлық қабат бірге өзгереді', 'Тяните круглую ручку справа или сверху, чтобы изменить размер · меняются все этажи', 'Drag the round handle on the right or top to resize · all floors change', ky: 'Өлчөмүн өзгөртүү үчүн оңдогу же үстүдөгү тегерек туткаянды сүйрөңүз · бардык кабаттар өзгөрөт', uz: 'Oʻlchamni oʻzgartirish uchun oʻngdagi yoki tepadagi yumaloq tutqichni suring · barcha qavatlar oʻzgaradi')
                                      : tr3('拖动画布 · 点选对象调整 · 双指缩放', 'Сызбаны сүйреп жылжытыңыз · нысанды басып өзгертіңіз · екі саусақпен үлкейтіңіз', 'Тяните, чтобы сдвинуть чертёж · нажмите на объект, чтобы изменить · масштаб двумя пальцами', 'Drag to pan the drawing · tap an item to edit · pinch to zoom', ky: 'Чиймени жылдыруу үчүн сүйрөңүз · түзөтүү үчүн нерсени басыңыз · чоңойтуу үчүн эки манжа менен кыпчыңыз', uz: 'Chizmani surish uchun suring · tahrirlash uchun elementga bosing · kattalashtirish uchun ikki barmoq bilan qisib-oching'));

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

  /// Whether the design is saved here, and beside it that the account did
  /// not take it; [brief] leaves out the first unless there is room.
  Widget saveIndicator({bool brief = false}) =>
      ValueListenableBuilder<Set<String>>(
          valueListenable: widget.store.notBackedUp,
          builder: (context, ids, _) {
            if (!ids.contains(widget.entry.id)) {
              return brief ? const SizedBox.shrink() : savedHere();
            }
            final warn = YTokens.of(context).warn;
            return Row(mainAxisSize: MainAxisSize.min, children: [
              if (!brief) ...[
                Flexible(child: savedHere()),
                const SizedBox(width: 6),
              ],
              Semantics(
                  button: true,
                  label: notBackedUpText,
                  excludeSemantics: true,
                  child: InkWell(
                      key: const Key('not-backed-up'),
                      onTap: () async {
                        await save();
                        if (!context.mounted) return;
                        await pushPage<void>(
                            context,
                            (_) =>
                                pageFor(ToBackup(highlight: widget.entry.id)));
                      },
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(YIcons.alert, size: 14, color: warn),
                            if (!brief) ...[
                              const SizedBox(width: 2),
                              Text(notBackedUpText,
                                  style: TextStyle(fontSize: 11, color: warn)),
                            ],
                          ])))),
            ]);
          });

  /// Saved state at a glance: icon plus a word, red when saving failed.
  Widget savedHere() {
    final failed = status == SaveStatus.failed;
    final color = failed ? Theme.of(context).colorScheme.error : null;
    // Seen and read out alike.
    final words = saving
        ? tr3('保存中', 'Сақталуда', 'Сохранение', 'Saving',
            ky: 'Сакталууда', uz: 'Saqlanmoqda')
        : switch (status) {
            SaveStatus.saved => tr3(
                '已保存', 'Сақталды', 'Сохранено', 'Saved',
                ky: 'Сакталды', uz: 'Saqlandi'),
            SaveStatus.indexPending => tr3(
                '已保存', 'Сақталды', 'Сохранено', 'Saved',
                ky: 'Сакталды', uz: 'Saqlandi'),
            SaveStatus.unsaved => tr3(
                '未保存', 'Сақталмаған', 'Не сохранено', 'Not saved',
                ky: 'Сакталган жок', uz: 'Saqlanmagan'),
            SaveStatus.failed => tr3('保存失败', 'Сақталмады',
                'Ошибка сохранения', 'Save failed',
                ky: 'Сактоо ишке ашкан жок',
                uz: 'Saqlab boʻlmadi'),
          };
    return Semantics(
        liveRegion: true,
        label: words,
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
                  words,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: color))),
        ])));
  }

  /// Esc steps back one level: an unfinished gesture, then the selection
  /// or menu, then the tool.
  void escape() {
    update(() {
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

  Widget buildPage(BuildContext context) {
    watchLang(context);
    // The professional switch changes which pages are listed.
    ref.watch(settingsProvider.select((s) => s.pro));
    final t = Tokens.of(context);
    safeInsets = MediaQuery.paddingOf(context);
    final spatial = costView && tab == 'ext';
    final walkedIn = tab == 'walk' && (phone || compact);
    // The price is one of the three views of the house: back leaves the
    // design from it as from the others, once nothing is open on it.
    final panel = priceShell && workPanelOpen;
    final over = phonePage && !(priceShell && costOpen == null);
    return PopScope(
        // On a phone the other pages open over the drawing; back returns
        // to it before it leaves the design.
        canPop: !spatial && !dirty && !over && !panel && !walkedIn,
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
          if (!didPop && panel) {
            closeWorkPanel();
            return;
          }
          if (!didPop && phonePage && tab == 'cost' && costOpen != null) {
            costBackStep();
            return;
          }
          if (!didPop && over) {
            showTab(tab == 'cost' ? costFrom : 'plan');
            return;
          }
          if (!didPop) {
            await save();
            if (!context.mounted) return;
            if (!dirty) {
              Navigator.pop(context);
            } else if (status == SaveStatus.failed) {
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
              const SingleActivator(LogicalKeyboardKey.escape):
                  spatial ? backFromCost : escape,
              const SingleActivator(LogicalKeyboardKey.delete): deleteSelection,
              const SingleActivator(LogicalKeyboardKey.backspace):
                  deleteSelection,
            },
            child: Focus(
                autofocus: true,
                child: Scaffold(
                    backgroundColor: t.bg,
                    bottomNavigationBar:
                        wallTrial == null ? null : wallTrialBar(wallTrial!),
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
                          Offstage(
                              offstage: budgetDetailsOpen,
                              child: TickerMode(
                                  enabled: !budgetDetailsOpen,
                                  child: sceneTab(wide))),
                          if (budgetDetailsOpen)
                            Material(
                                color: t.bg,
                                child: Column(children: [
                                  Row(children: [
                                    BackButton(
                                        key: const Key('budget-back-to-model'),
                                        onPressed: backFromCost),
                                    Expanded(
                                        child: Text(budgetDetailsLabel,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium)),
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
