import 'package:yusal/features/editor/engine/core/perf/engine_perf.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/validation/document_validator.dart';
import 'package:yusal/features/editor/engine/core/commands/design_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/delete_axis.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/spatial_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/spatial_wall_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/drawn_wall_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/opening_constraints.dart';
import 'package:yusal/features/editor/engine/core/commands/extras_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/furnish_room.dart';
import 'package:yusal/features/editor/engine/core/commands/outline_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/mirror_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_follow.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/canonicalization/room_canonicalizer.dart';

class DesignCommand {
  DesignCommand(this.kind, Map<String, dynamic> arguments)
      : arguments = Map.unmodifiable(arguments);
  final String kind;
  final Map<String, dynamic> arguments;
}

class CommandContext {
  const CommandContext({required this.newId, required this.now});
  final String Function() newId;
  final String Function() now;
}

sealed class CommandResult {
  const CommandResult();
}

class Applied extends CommandResult {
  const Applied(this.newState);
  final UndoableDesignState newState;
}

class Rejected extends CommandResult {
  const Rejected(this.reason, this.message, {this.objectIds = const []});
  final String reason;
  final String message;

  /// What stands in the way, when the refusal knows: the doors and windows
  /// the edit would break.
  final List<String> objectIds;
}

class NeedsResolution extends CommandResult {
  const NeedsResolution(this.conflict);
  final CommandConflict conflict;
}

class CommandConflict {
  const CommandConflict(this.kind, this.message, this.choices, this.objectIds);
  final String kind;
  final String message;
  final List<String> choices;
  final List<String> objectIds;
}

/// The doors and windows on [floorIds] that sat well on their walls in
/// [before] and no longer do in [after].
List<String> brokenOpenings(
    HouseDocument before, HouseDocument after, List<String> floorIds) {
  final out = <String>[];
  for (final id in floorIds) {
    if (!before.floors.any((f) => f.id == id)) continue;
    final healthy = documentOpenings(before, floorId: id)
        .where((p) => p.status == 'ok')
        .map((p) => p.opening.id)
        .toSet();
    if (healthy.isEmpty) continue;
    out.addAll(documentOpenings(after, floorId: id)
        .where((p) => healthy.contains(p.opening.id) && p.status != 'ok')
        .map((p) => p.opening.id));
  }
  return out;
}

HouseDocument _document(UndoableDesignState state) => composeDocument(
    const Meta(
        name: '',
        createdAt: '1970-01-01T00:00:00Z',
        updatedAt: '1970-01-01T00:00:00Z'),
    state);
@visibleForTesting
List<ValidationError> validateDesignState(UndoableDesignState state) =>
    validateHouse(_document(state));

/// Design states already checked as valid input. A drag previews many
/// commands against the same state; it only needs validating once. States
/// are immutable, so caching by identity is safe.
final _validInputs = Expando<bool>('validInputs');

/// The commands that move walls and leave the rooms as they are: what
/// stands against such a wall goes with it.
const _wallMovers = {
  'MoveRoomSide',
  'ResizeRoom',
  'MoveDrawnWall',
  'MoveLocalWall',
  'MoveAxis',
  'SetFootprintSize',
};

CommandResult executeCommand(UndoableDesignState state, DesignCommand command,
        CommandContext context) =>
    timed('command.${command.kind}',
        () => _executeCommand(state, command, context));

CommandResult _executeCommand(
    UndoableDesignState state, DesignCommand command, CommandContext context) {
  final doc = _document(state);
  final args = command.arguments;
  CommandResult apply(HouseDocument input) {
    var document = input;
    if ([
      'SplitSpace',
      'CarveRoom',
      'PaintCells',
      'EraseCells',
      'DeleteRoom',
      'MergeRooms',
      'AddStair',
      'UpdateStair',
      'DeleteStair',
      'PlaceStair',
      'RemoveStair',
      'CutOutline',
      'RestoreOutline'
    ].contains(command.kind)) {
      // Only floors the command changed need their walls brought in line
      // and their doors and windows checked.
      final changed = [
        for (final f in document.floors)
          if (!sameFloorInputs(doc, document, f.id)) f.id
      ];
      for (final id in changed) {
        if (document.floors.firstWhere((f) => f.id == id).explicitWalls) {
          document = syncRoomWalls(doc, document, id, context.newId);
        }
      }
      final broken = command.kind == 'MergeRooms'
          ? const <String>[]
          : brokenOpenings(doc, document, changed);
      if (broken.isNotEmpty) {
        return Rejected('HOST_CONFLICT', '此调整会影响已有门窗，请避开门窗位置',
            objectIds: broken);
      }
    }
    // Geometry operations build documents without extras; carry them over.
    final next = extractDesignState(document);
    var extras = document.extras.isEmpty ? state.extras : document.extras;
    if (_wallMovers.contains(command.kind) &&
        (extras.furniture.isNotEmpty || extras.utilities.isNotEmpty)) {
      for (final f in doc.floors) {
        if (sameFloorInputs(doc, document, f.id)) continue;
        extras = furnishingsAfterWalls(extras, f.id, deriveFloorBase(doc, f.id),
            deriveFloorBase(document, f.id));
      }
    }
    return Applied(next.withExtras(prunedExtras(extras, next.floors)));
  }

  try {
    if (_validInputs[state] != true) {
      if (validateHouse(doc).isNotEmpty) {
        return const Rejected('INTERNAL_INVALID', '输入设计状态无效');
      }
      _validInputs[state] = true;
    }
    final identities = <String, Set<String>>{
      'floorId': doc.floors.map((f) => f.id).toSet(),
      'axisId': {
        ...doc.axes.global.map((a) => a.id),
        ...doc.axes.floor.map((a) => a.id),
        '@left',
        '@right',
        '@bottom',
        '@top'
      },
      'roomId': doc.floors.expand((f) => f.rooms).map((r) => r.id).toSet(),
      'openingId':
          doc.floors.expand((f) => f.openings).map((o) => o.id).toSet(),
      'stairId': doc.floors.expand((f) => f.stairs).map((s) => s.id).toSet(),
    };
    for (final entry in args.entries) {
      final key =
          ['roomIdA', 'roomIdB'].contains(entry.key) ? 'roomId' : entry.key;
      if (identities.containsKey(key) &&
          entry.value != null &&
          !identities[key]!.contains(entry.value)) {
        return const Rejected('NOT_FOUND', '找不到要编辑的对象');
      }
    }
    final extras =
        executeExtrasCommand(state, command.kind, args, context.newId);
    if (extras != null) {
      return extras.state != null
          ? Applied(extras.state!)
          : Rejected('INVALID_VALUE', extras.error!);
    }
    if (['AddDrawnWall', 'UpdateDrawnWall', 'DeleteDrawnWall']
        .contains(command.kind)) {
      final result = editDrawnWall(doc, command.kind, args, context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('WALL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    if (command.kind == 'SetDrawnWallHeight') {
      final result = setDrawnWallHeight(doc, args, context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('WALL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    // A room's clear size, typed on its card; not one of the catalog's
    // commands, so the assistant does not see it.
    if (command.kind == 'ResizeRoom') {
      final result = resizeRoom(
          doc,
          args['floorId'] as String,
          args['roomId'] as String,
          args['width'] as int,
          args['depth'] as int,
          context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('WALL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    // A side of a room pulled on the plan; the finger's own command, so
    // the assistant does not see it either.
    if (command.kind == 'MoveRoomSide') {
      final result = moveRoomSide(
          doc,
          args['floorId'] as String,
          args['roomId'] as String,
          args['side'] as RoomSide,
          args['pos'] as int,
          context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('WALL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    // The pieces a wall, a stair or the outline now runs through, moved
    // the least way back into a room.
    if (command.kind == 'MoveFurnitureIn') {
      final ids = (args['furnitureIds'] as List?)?.cast<String>().toSet();
      final next = furnitureMovedIn(
          composeDocument(doc.meta, state), args['floorId'] as String,
          ids: ids);
      if (next == state.extras) {
        return const Rejected('NO_SPACE', '没有地方放下这些家具了');
      }
      return Applied(state.withExtras(next));
    }
    // Furniture for whole rooms at once, from the plan's own button.
    // With replace, what stands in those rooms goes first; without, only
    // what is missing is added.
    if (command.kind == 'FurnishRooms') {
      final floorId = args['floorId'] as String;
      final rooms = args['roomIds'] as List<String>;
      var extras = state.extras;
      if (args['replace'] == true) {
        final current = composeDocument(doc.meta, state);
        final gone = {
          for (final id in rooms)
            for (final f in furnitureInRoom(current, floorId, id)) f.id
        };
        extras = extras.copyWith(furniture: [
          for (final f in extras.furniture)
            if (!gone.contains(f.id)) f
        ]);
      }
      final emptied = state.withExtras(extras);
      final added = [
        for (final id in rooms)
          ...furnishRoom(composeDocument(doc.meta, emptied), floorId, id,
              args['variant'] as int, context.newId)
      ];
      if (added.isEmpty) {
        return const Rejected('NO_SPACE', '这里放不下更多家具了');
      }
      return Applied(state.withExtras(
          extras.copyWith(furniture: [...extras.furniture, ...added])));
    }
    if (command.kind == 'MoveDrawnWall') {
      final result = moveDrawnWall(doc, args, context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('WALL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    if (command.kind == 'CutOutline' || command.kind == 'RestoreOutline') {
      final ids = (args['floorIds'] as List?)?.cast<String>() ??
          [for (final f in doc.floors) f.id];
      final result = command.kind == 'CutOutline'
          ? cutCorner(
              doc,
              ids,
              args['corner'] as String,
              (args['width'] as num).round(),
              (args['depth'] as num).round(),
              context.newId)
          : restoreOutline(doc, ids);
      return result.accepted
          ? apply(result.document!)
          : Rejected('SPATIAL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    // Grown or shrunk on the left or bottom side: everything in the house
    // keeps its place against that side's far wall. Flipped, sized on the
    // right or top, and flipped back.
    if (command.kind == 'SetFootprintSize' &&
        (args['side'] == 'left' || args['side'] == 'bottom')) {
      final horizontal = args['side'] == 'left';
      final flipped = mirrorPlan(doc, horizontal: horizontal);
      if (!flipped.accepted) {
        return Rejected('SPATIAL_CONFLICT', flipped.error!);
      }
      final sized = executeDocumentCommand(flipped.document!,
          'SetFootprintSize', {...args}..remove('side'), context.newId);
      if (!sized.accepted) {
        return Rejected(sized.code, sized.error!, objectIds: sized.objectIds);
      }
      final back = mirrorPlan(sized.document!, horizontal: horizontal);
      if (!back.accepted) return Rejected('SPATIAL_CONFLICT', back.error!);
      return Applied(
          extractDesignState(back.document!).withExtras(back.document!.extras));
    }
    if (command.kind == 'MirrorPlan') {
      final result =
          mirrorPlan(doc, horizontal: args['direction'] != 'vertical');
      return result.accepted
          ? apply(result.document!)
          : Rejected('SPATIAL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    if (command.kind == 'EnableWallDrawing') {
      return apply(
          enableWallDrawing(doc, args['floorId'] as String, context.newId));
    }
    if (command.kind == 'MoveLocalWall') {
      final result = moveLocalWall(doc, args['floorId'] as String,
          args['anchor'] as BoundaryAnchor, args['pos'] as int, context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('SPATIAL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    if (command.kind == 'SplitSpace') {
      final result = splitSpace(
          doc,
          args['floorId'] as String,
          args['dir'] as AxisDir,
          args['pos'] as int,
          args['x'] as int,
          args['y'] as int,
          context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('SPATIAL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    if (command.kind == 'CarveRoom') {
      final result = carveRoom(
          doc,
          args['floorId'] as String,
          args['left'] as int,
          args['bottom'] as int,
          args['right'] as int,
          args['top'] as int,
          args['roomType'] as RoomType? ?? RoomType.custom,
          context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('SPATIAL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    if (command.kind == 'PlaceStair') {
      final result = placeStair(
          doc,
          args['floorId'] as String,
          args['left'] as int,
          args['bottom'] as int,
          args['right'] as int,
          args['top'] as int,
          context.newId,
          type: args['type'] as StairType?,
          stairId: args['stairId'] as String?);
      return result.accepted
          ? apply(result.document!)
          : Rejected('SPATIAL_CONFLICT', result.error!,
              objectIds: result.objectIds);
    }
    if (command.kind == 'RemoveStair') {
      final result = removeStair(doc, args['stairId'] as String, context.newId);
      return result.accepted
          ? apply(result.document!)
          : Rejected('NOT_FOUND', result.error!, objectIds: result.objectIds);
    }
    if (command.kind == 'DeleteAxis') {
      final result = deleteAxis(doc, args['axisId'] as String, context.newId,
          resolution: args['resolution'] as String?,
          deleteHostedObjects: args['deleteHostedObjects'] == true,
          deleteStairs: args['deleteStairs'] == true);
      if (result.document != null) return apply(result.document!);
      if (result.needsResolution) {
        return NeedsResolution(CommandConflict(
            'DeleteAxis',
            result.message!,
            List.unmodifiable([
              'mergeRooms',
              'keepLowSide',
              'keepHighSide',
              if (result.hasHosted) 'deleteHostedObjects',
              if (result.hasStairs) 'deleteStairs'
            ]),
            List.unmodifiable([args['axisId'] as String])));
      }
      return Rejected('INVALID_VALUE', result.message!);
    }
    if (command.kind == 'DeleteFloor') {
      final index = doc.floors.indexWhere((f) => f.id == args['floorId']);
      if (doc.floors.length == 1) return const Rejected('LAST_FLOOR', '至少保留一层');
      if (index == doc.floors.length - 1 &&
          index > 0 &&
          doc.floors[index - 1].stairs.isNotEmpty &&
          args['deleteStairs'] != true) {
        return NeedsResolution(CommandConflict(
            'DeleteFloor',
            '下层楼梯将没有上层，请确认同时删除',
            const ['deleteStairs'],
            List.unmodifiable(doc.floors[index - 1].stairs.map((s) => s.id))));
      }
    }
    // A whole room taken off the plan, with what stood in it; the doors
    // and windows whose wall goes with it are named first.
    if (command.kind == 'DeleteRoom') {
      final floor = doc.floors.firstWhere((f) => f.id == args['floorId']);
      final room = floor.rooms.firstWhere((r) => r.id == args['roomId']);
      final axes = resolveFloorAxes(doc, floor.id)!;
      var document = paintCells(
          doc,
          floor.id,
          regionCells(axes, room.regions).cells.toList(),
          room.type,
          context.newId,
          erase: true);
      if (floor.explicitWalls) {
        document = syncRoomWalls(doc, document, floor.id, context.newId);
      }
      final broken = brokenOpenings(doc, document, [floor.id]);
      if (broken.isNotEmpty && args['deleteHostedObjects'] != true) {
        return NeedsResolution(CommandConflict(
            'DeleteRoom',
            '删掉这间房会一起删掉 ${broken.length} 扇门窗',
            const ['deleteHostedObjects'],
            List.unmodifiable(broken)));
      }
      for (final id in broken) {
        document = executeDocumentCommand(
                document, 'DeleteOpening', {'openingId': id}, context.newId)
            .document!;
      }
      final inside = {
        for (final f in furnitureInRoom(doc, floor.id, room.id)) f.id
      };
      final result = apply(document);
      if (result is! Applied) return result;
      final extras = result.newState.extras;
      return Applied(result.newState.withExtras(extras.copyWith(furniture: [
        for (final f in extras.furniture)
          if (!inside.contains(f.id)) f
      ])));
    }
    if (command.kind == 'PaintCells' || command.kind == 'EraseCells') {
      final floor = doc.floors.firstWhere((f) => f.id == args['floorId']);
      final axes = resolveFloorAxes(doc, floor.id)!;
      final cells = args['cells'] as List<Cell>;
      if (cells
          .any((c) => c.i < 0 || c.j < 0 || c.i >= axes.nx || c.j >= axes.ny)) {
        return const Rejected('INVALID_VALUE', '格子超出房屋范围');
      }
      final cut = {
        for (final r in floor.outside)
          ...cellsOfRect(resolveRect(axes, r).rect!)
      };
      if (command.kind == 'PaintCells' && cells.any(cut.contains)) {
        return const Rejected('OUTSIDE', '房间和楼梯不能放在房屋外（缺角处）');
      }
      if (command.kind == 'PaintCells' &&
          cells.isNotEmpty &&
          floor.stairs.any((s) => cellsOfRect(resolveRect(axes, s.region).rect!)
              .contains(cells.first))) {
        return const Rejected('STAIR_CELL', '请从楼梯以外的格子开始');
      }
      return apply(paintCells(doc, floor.id, cells,
          args['roomType'] as RoomType? ?? RoomType.custom, context.newId,
          erase: command.kind == 'EraseCells'));
    }
    final result =
        executeDocumentCommand(doc, command.kind, args, context.newId);
    if (result.accepted) {
      var document = result.document!;
      if (command.kind == 'MergeRooms') {
        for (final floor in document.floors.where((f) => f.explicitWalls)) {
          document = syncRoomWalls(doc, document, floor.id, context.newId);
        }
        final healthy = documentOpenings(doc)
            .where((p) => p.status == 'ok')
            .map((p) => p.opening.id)
            .toSet();
        final removedHosts = documentOpenings(document)
            .where((p) => healthy.contains(p.opening.id) && p.status != 'ok')
            .map((p) => p.opening.id)
            .toList();
        if (removedHosts.isNotEmpty && args['deleteHostedObjects'] != true) {
          return NeedsResolution(CommandConflict(
              'MergeRooms',
              '合并后有 ${removedHosts.length} 个门窗所在的墙会消失，需要同时移除这些门窗。',
              const ['deleteHostedObjects'],
              List.unmodifiable(removedHosts)));
        }
        for (final id in removedHosts) {
          document = executeDocumentCommand(
                  document, 'DeleteOpening', {'openingId': id}, context.newId)
              .document!;
        }
      }
      if (command.kind == 'SetWallOverride') {
        document = recognizeWallRooms(
            document, args['floorId'] as String, context.newId,
            preserveOpenZones: args['type'] != 'open');
      }
      return apply(document);
    }

    return Rejected(result.code, result.error!, objectIds: result.objectIds);
  } on StateError {
    return const Rejected('NOT_FOUND', '找不到要编辑的对象');
  } catch (_) {
    // Arguments the command cannot use: refused, the design is kept.
    return const Rejected('INVALID_VALUE', '操作参数无效');
  }
}
