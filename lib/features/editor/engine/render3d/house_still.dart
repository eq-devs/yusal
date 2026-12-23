import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

/// A house standing, as a picture. The same house is the same picture
/// wherever it is shown and however often its card comes and goes: it is
/// worked out once per design and drawn once per size and theme.
class HouseStill extends StatefulWidget {
  const HouseStill({
    super.key,
    required this.doc,
    this.settings = const SceneSettings(),
    this.empty = const SizedBox.shrink(),
  });
  final HouseDocument doc;
  final SceneSettings settings;

  /// Shown for a design the engine cannot work out.
  final Widget empty;

  @override
  State<HouseStill> createState() => _HouseStillState();
}

/// What is kept of one design while something still holds its document.
class _Kept {
  _Kept(this.model);
  final SceneModel? model;
  (Size, SceneSettings)? key;
  ui.Image? image;
}

class _HouseStillState extends State<HouseStill> {
  static final _kept = Expando<_Kept>('house still');

  _Kept get _mine => _kept[widget.doc] ??= _Kept(_model(widget.doc));

  static SceneModel? _model(HouseDocument doc) {
    try {
      return buildScene(
        doc,
        deriveHouse(doc),
        const SceneOptions(),
        roomLabel,
      );
    } on Object catch (e) {
      // The house still opens from its name; only its picture is missing.
      debugPrint('no picture of ${doc.meta.name}: $e');
      return null;
    }
  }

  /// Draws the picture for [size], then shows it in place of the painter.
  Future<void> _take(ScenePainter painter, Size size, double ratio) async {
    final kept = _mine;
    final key = (size, widget.settings);
    if (kept.key == key) return;
    kept.key = key;
    // While its card changes size the painter draws it; the picture is
    // taken once, at the size the card comes to rest at.
    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
    if (kept.key != key) return;
    if (!mounted) {
      // Left for the next card of this house to take.
      kept.key = null;
      return;
    }
    final image = await painter.still(
      size,
      longSide: (size.longestSide * ratio).round(),
    );
    if (kept.key != key) return image.dispose();
    // The one before goes with its last listener.
    kept.image = image;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final kept = _mine;
    final model = kept.model;
    if (model == null) return widget.empty;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final size = c.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        if (kept.image case final image?
            when kept.key == (size, widget.settings)) {
          return RawImage(image: image, fit: BoxFit.fill);
        }
        final pose = viewPose(model, 'iso', aspect: size.aspectRatio);
        final painter = ScenePainter(
          model: model,
          camera: orbitCamera(
            pose.target,
            pose.yaw,
            pose.pitch,
            pose.distance,
          ),
          settings: widget.settings,
          northAngleDeg: widget.doc.footprint.northAngleDeg,
          walk: false,
          labels: true,
          gpu: SceneGpu.instance,
          pixelRatio: ratio,
        );
        _take(painter, size, ratio);
        // The same picture straight away, until its image is ready.
        return RepaintBoundary(
          child: ClipRect(
            child: CustomPaint(painter: painter, size: Size.infinite),
          ),
        );
      },
    );
  }
}
