import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

/// The house in 3D, small, in a corner of the plan: what is being drawn
/// already stands there, and a tap opens the 3D view.
///
/// It follows the plan a moment after the hand stops, never during a
/// drag, so drawing keeps its frames: the scene is rebuilt once per
/// pause, not once per change.
class ScenePeek extends StatefulWidget {
  const ScenePeek(
      {super.key,
      required this.doc,
      required this.derived,
      required this.roomName,
      required this.settings,
      required this.label,
      required this.onTap});
  final HouseDocument doc;
  final DerivedHouse derived;
  final String Function(Room) roomName;
  final SceneSettings settings;

  /// Read out and shown as the tooltip.
  final String label;
  final VoidCallback onTap;

  /// How long the plan has to rest before the small scene follows it.
  static const rest = Duration(milliseconds: 450);

  @override
  State<ScenePeek> createState() => _ScenePeekState();
}

class _ScenePeekState extends State<ScenePeek> {
  late HouseDocument _doc = widget.doc;
  late DerivedHouse _derived = widget.derived;
  Timer? _wait;

  @override
  void didUpdateWidget(ScenePeek old) {
    super.didUpdateWidget(old);
    if (identical(widget.doc, _doc)) return;
    _wait?.cancel();
    _wait = Timer(ScenePeek.rest, () {
      if (!mounted) return;
      setState(() {
        _doc = widget.doc;
        _derived = widget.derived;
      });
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.line));
    return Semantics(
        button: true,
        label: widget.label,
        excludeSemantics: true,
        child: Tooltip(
            message: widget.label,
            excludeFromSemantics: true,
            child: Material(
                color: t.panel,
                elevation: 3,
                shadowColor: Colors.black.withValues(alpha: 0.18),
                shape: shape,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                    onTap: widget.onTap,
                    child: SizedBox(
                        width: 112,
                        height: 88,
                        child: Stack(fit: StackFit.expand, children: [
                          // Looked at, not handled: turning it is what
                          // the 3D view is for.
                          IgnorePointer(
                              child: RepaintBoundary(
                                  child: SceneView(
                                      doc: _doc,
                                      derived: _derived,
                                      roomName: widget.roomName,
                                      settings: widget.settings,
                                      walk: false))),
                          Positioned(
                              left: 6,
                              bottom: 6,
                              child: DecoratedBox(
                                  decoration: ShapeDecoration(
                                      color: t.ink.withValues(alpha: 0.78),
                                      shape: const StadiumBorder()),
                                  child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      child: Text('3D',
                                          style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: t.panel))))),
                        ]))))));
  }
}
