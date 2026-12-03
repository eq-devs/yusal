import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

sealed class SourceRef {
  const SourceRef();
}

@immutable
class RoomSource extends SourceRef {
  const RoomSource(this.roomId);
  final String roomId;
  @override
  bool operator ==(Object other) =>
      other is RoomSource && other.roomId == roomId;
  @override
  int get hashCode => Object.hash(RoomSource, roomId);
}

@immutable
class StairSource extends SourceRef {
  const StairSource(this.stairId);
  final String stairId;
  @override
  bool operator ==(Object other) =>
      other is StairSource && other.stairId == stairId;
  @override
  int get hashCode => Object.hash(StairSource, stairId);
}

@immutable
class OpeningSource extends SourceRef {
  const OpeningSource(this.openingId);
  final String openingId;
  @override
  bool operator ==(Object other) =>
      other is OpeningSource && other.openingId == openingId;
  @override
  int get hashCode => Object.hash(OpeningSource, openingId);
}

@immutable
class WallSource extends SourceRef {
  const WallSource(this.wall);
  final WallRef wall;
  @override
  bool operator ==(Object other) => other is WallSource && other.wall == wall;
  @override
  int get hashCode => Object.hash(WallSource, wall);
}

@immutable
class FurnitureSource extends SourceRef {
  const FurnitureSource(this.furnitureId);
  final String furnitureId;
  @override
  bool operator ==(Object other) =>
      other is FurnitureSource && other.furnitureId == furnitureId;
  @override
  int get hashCode => Object.hash(FurnitureSource, furnitureId);
}

/// A whole part of the house (the roof, the foundation, the floors), as
/// the cost view picks it: these faces stand for no single object.
@immutable
class PartSource extends SourceRef {
  const PartSource(this.part);
  final String part;
  @override
  bool operator ==(Object other) => other is PartSource && other.part == part;
  @override
  int get hashCode => Object.hash(PartSource, part);
}
