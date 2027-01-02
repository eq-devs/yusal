import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_gpu/gpu.dart' as gpu;
import 'package:vector_math/vector_math.dart' as vm;
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu_frame.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart'
    show Vec3;
import 'package:yusal/service/firebase_setup.dart';

const _bundle = 'build/shaderbundles/scene.shaderbundle';

/// The Flutter GPU renderer, or null where Flutter GPU does not run: it
/// needs the Impeller engine, which older Android phones do not use.
Future<SceneGpu?> createSceneGpu() async {
  final gpu.GpuContext context;
  try {
    context = gpu.gpuContext;
  } catch (_) {
    // No Flutter GPU here (not Impeller): the caller draws without it.
    return null;
  }
  // False on OpenGL ES alone. There a draw can wait for the raster thread
  // while that waits for it, and the app stands still; what it did draw
  // never passed the trial below.
  if (!context.doesSupportFramebufferRenderMipmap) return null;
  final library = await gpu.ShaderLibrary.fromAsset(_bundle);
  final vertex = library?['SceneVertex'];
  final fragment = library?['SceneFragment'];
  final edgeVertex = library?['EdgeVertex'];
  final edgeFragment = library?['EdgeFragment'];
  final groundVertex = library?['GroundVertex'];
  final groundFragment = library?['GroundFragment'];
  if (vertex == null ||
      fragment == null ||
      edgeVertex == null ||
      edgeFragment == null ||
      groundVertex == null ||
      groundFragment == null) {
    return null;
  }
  final depthVertex = library?['DepthVertex'];
  final depthFragment = library?['DepthFragment'];
  final renderer = _ImpellerScene(
      context,
      context.createRenderPipeline(vertex, fragment),
      context.createRenderPipeline(edgeVertex, edgeFragment),
      context.createRenderPipeline(groundVertex, groundFragment),
      depthVertex == null || depthFragment == null
          ? null
          : context.createRenderPipeline(depthVertex, depthFragment));
  // A first, tiny frame: a device that cannot draw says so here rather
  // than in front of the user.
  renderer
      .draw(
          GpuFrame(Float32List(16), Float32List(24), const [], const []), 4, 4)
      .dispose();
  if (renderer.depthPipeline != null) {
    try {
      await renderer.tryShadows();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'scene_gpu.shadows');
      renderer.mapsUp = 0;
    }
  }
  // Some drivers refuse work without saying so: a face that does not show
  // on the trial picture would not show in front of the user either.
  return await renderer.showsFaces() ? renderer : null;
}

class _ImpellerScene extends SceneGpu {
  _ImpellerScene(this.context, this.pipeline, this.edgePipeline,
      this.groundPipeline, this.depthPipeline)
      : frameInfo = pipeline.vertexShader.getUniformSlot('FrameInfo'),
        edgeInfo = edgePipeline.vertexShader.getUniformSlot('EdgeInfo'),
        groundPlace = groundPipeline.vertexShader.getUniformSlot('GroundPlace'),
        groundInfo = groundPipeline.fragmentShader.getUniformSlot('GroundInfo'),
        groundLight = groundPipeline.fragmentShader.getUniformSlot('LightInfo'),
        groundShadow =
            groundPipeline.fragmentShader.getUniformSlot('shadow_map'),
        shadowMap = pipeline.fragmentShader.getUniformSlot('shadow_map'),
        depthMap = pipeline.fragmentShader.getUniformSlot('depth_map'),
        lightInfo = pipeline.fragmentShader.getUniformSlot('LightInfo'),
        depthInfo = depthPipeline?.vertexShader.getUniformSlot('DepthInfo'),
        host = context.createHostBuffer(),
        white = context.createTexture(gpu.StorageMode.hostVisible, 1, 1,
            enableRenderTargetUsage: false) {
    white.overwrite(
        ByteData.sublistView(Uint8List.fromList(const [255, 255, 255, 255])));
    samples = context.doesSupportOffscreenMSAA ? 4 : 1;
  }

  final gpu.GpuContext context;
  final gpu.RenderPipeline pipeline;
  final gpu.UniformSlot frameInfo;
  final gpu.RenderPipeline edgePipeline;
  final gpu.UniformSlot edgeInfo;
  final gpu.RenderPipeline groundPipeline;
  final gpu.UniformSlot groundPlace;
  final gpu.UniformSlot groundInfo;
  final gpu.UniformSlot groundLight;
  final gpu.UniformSlot groundShadow;
  final gpu.UniformSlot shadowMap;
  final gpu.UniformSlot depthMap;
  final gpu.UniformSlot lightInfo;

  /// Draws distances: from the sun for shadows, from the eye for corners.
  final gpu.RenderPipeline? depthPipeline;
  final gpu.UniformSlot? depthInfo;

  /// Which way up a picture drawn here reads back in a shader: 1, -1, or
  /// 0 while unknown, and for good where the trial of it failed.
  double mapsUp = 0;

  @override
  bool get shades => mapsUp != 0;

  gpu.Texture? sunMap;
  gpu.Texture? sunDepth;
  String? sunKey;
  Float32List? sunSolids;

  static final _nearest = gpu.SamplerOptions();

  /// Whether a square drawn over the whole of a small picture is there.
  Future<bool> showsFaces() async {
    final v = Float32List(gpuVertexFloats * 6);
    _square(v);
    final m = _trialCamera();
    final bytes = await _read(GpuFrame(
        m,
        gpuFrameInfo(m, const Vec3(0, 0, 4), const ui.Color(0xffffffff)),
        [GpuBatch(v)],
        const []));
    // A picture that cannot be read back proves nothing either way.
    if (bytes == null || bytes.getUint8((8 * 16 + 8) * 4 + 3) > 200) {
      return true;
    }
    FirebaseSetup.report(StateError('the GPU drew no face'), StackTrace.current,
        where: 'scene_gpu.trial');
    return false;
  }

  /// The pixels of a trial frame, 16 by 16. Read only once the GPU says it
  /// is drawn: on Vulkan the engine copies a picture out without waiting
  /// for that, and on the Pixel 8 Pro most trials came back blank.
  Future<ByteData?> _read(GpuFrame frame) async {
    final image = draw(frame, 16, 16);
    final drawn = _drawn = Completer<void>();
    await drawn.future;
    final bytes = await image.toByteData();
    image.dispose();
    return bytes;
  }

  /// Completes when the GPU has finished every frame sent to it.
  Completer<void>? _drawn;

  static Float32List _trialCamera() => Float32List(16)
    ..[0] = 1
    ..[5] = 1
    ..[10] = -0.25
    ..[14] = 0.5
    ..[15] = 1;

  /// Two white triangles over the whole picture, and where they stand.
  static List<double> _square(Float32List v) {
    final solids = <double>[];
    var at = 0;
    for (final (x, y) in const [
      (-1, -1),
      (1, -1),
      (1, 1),
      (-1, -1),
      (1, 1),
      (-1, 1)
    ]) {
      v[at] = x.toDouble();
      v[at + 1] = y.toDouble();
      v[at + 3] = v[at + 4] = v[at + 5] = v[at + 6] = 1;
      v[at + 9] = 1;
      v[at + 10] = 0.9;
      at += gpuVertexFloats;
      solids.addAll([x.toDouble(), y.toDouble(), 0]);
    }
    return solids;
  }

  /// A square receiver with a caster over its upper half, lit from the
  /// eye: the half that comes out dark says which way up a map reads, and
  /// neither dark says shadows do not work here.
  Future<void> tryShadows() async {
    final m = _trialCamera();
    final v = Float32List(gpuVertexFloats * 6);
    final solids = _square(v);
    for (final (x, y) in const [
      (-1, 0),
      (1, 0),
      (1, 1),
      (-1, 0),
      (1, 1),
      (-1, 1)
    ]) {
      solids.addAll([x.toDouble(), y.toDouble(), 1]);
    }
    final row = Float32List.fromList(const [0, 0, -0.25, 0.5]);
    mapsUp = 1;
    const eye = Vec3(0, 0, 4);
    final bytes = await _read(GpuFrame(
        m,
        gpuFrameInfo(m, eye, const ui.Color(0xffffffff)),
        [GpuBatch(v)],
        const [],
        effects: GpuEffects(
            Float32List.fromList(solids),
            12,
            m,
            'trial',
            1,
            0,
            0.01,
            m,
            row,
            1,
            const Vec3(0, 0, -1),
            const Vec3(1, 0, 0),
            const Vec3(0, 1, 0),
            1,
            1),
        eye: eye));
    sunKey = null;
    if (bytes == null) {
      mapsUp = 0;
      return;
    }
    int red(int x, int y) => bytes.getUint8((y * 16 + x) * 4);
    final top = red(8, 3);
    final bottom = red(8, 12);
    mapsUp = top + 60 < bottom ? 1 : (bottom + 60 < top ? -1 : 0);
  }

  gpu.Texture _map(int width, int height) =>
      context.createTexture(gpu.StorageMode.devicePrivate, width, height,
          format: gpu.PixelFormat.r32Float);

  gpu.Texture _mapDepth(int width, int height) =>
      context.createTexture(gpu.StorageMode.deviceTransient, width, height,
          format: context.defaultDepthStencilFormat,
          enableShaderReadUsage: false);

  /// The solids' distances, drawn with [matrix] onto [colour].
  ///
  /// In commands of its own: a second pass in the frame's commands brings
  /// the engine down.
  void _distances(gpu.Texture colour, gpu.Texture depth, GpuEffects e,
      Float32List matrix, Float32List row) {
    final commands = context.createCommandBuffer();
    final pass = commands.createRenderPass(gpu.RenderTarget.singleColor(
        gpu.ColorAttachment(texture: colour, clearValue: vm.Vector4.all(1)),
        depthStencilAttachment:
            gpu.DepthStencilAttachment(texture: depth, depthClearValue: 1)));
    final info = Float32List(20)
      ..setAll(0, matrix)
      ..setAll(16, row);
    pass
      ..bindPipeline(depthPipeline!)
      ..setDepthCompareOperation(gpu.CompareFunction.lessEqual)
      ..setDepthWriteEnable(true)
      ..setColorBlendEnable(false)
      ..bindVertexBuffer(_kept(e.solids))
      ..bindUniform(depthInfo!, host.emplace(ByteData.sublistView(info)))
      ..draw(e.count);
    commands.submit();
  }

  /// Small things that change every frame: cameras and lights.
  final gpu.HostBuffer host;

  /// Vertices on the GPU, the least recently drawn first.
  final _buffers = <_Buffer>[];
  static const _buffersKept = 24;

  /// Frames sent to the GPU, and the last of them it has finished.
  int _sent = 0;
  int _finished = 0;

  /// [data] on the GPU: sent once, then found there. A buffer is written
  /// again only when the GPU has finished every frame that read it.
  gpu.BufferView _kept(Float32List data) {
    var i = _buffers.indexWhere((b) => identical(b.data, data));
    if (i < 0) {
      final bytes = data.lengthInBytes;
      i = _buffers.indexWhere((b) =>
          b.lastFrame <= _finished &&
          b.buffer.sizeInBytes >= bytes &&
          b.buffer.sizeInBytes <= bytes * 4 &&
          _buffers.length >= _buffersKept ~/ 2);
      if (i < 0) {
        // A dropped buffer lives until the frames that use it are done.
        if (_buffers.length >= _buffersKept) _buffers.removeAt(0);
        _buffers.add(_Buffer(context.createDeviceBuffer(
            gpu.StorageMode.hostVisible, bytes + bytes ~/ 4 & ~3)));
        i = _buffers.length - 1;
      }
      final b = _buffers[i];
      if (!b.buffer.overwrite(ByteData.sublistView(data))) {
        _buffers.removeAt(i);
        throw StateError('$bytes bytes of vertices did not fit');
      }
      // The length is said: left out, it reaches OpenGL ES as -1, which
      // refuses the whole upload, and nothing is drawn.
      b.buffer.flush(lengthInBytes: data.lengthInBytes);
      b.data = data;
    }
    final b = _buffers.removeAt(i)..lastFrame = _sent + 1;
    _buffers.add(b);
    return gpu.BufferView(b.buffer,
        offsetInBytes: 0, lengthInBytes: data.lengthInBytes);
  }

  final gpu.Texture white;
  late int samples;

  /// What was drawn on last, latest last: one for the view at rest and one
  /// for the fewer pixels of a turning view, so neither is made anew when a
  /// finger comes or goes.
  final _targets = <_Target>[];

  _Target _target(int width, int height) {
    var i = _targets.indexWhere((t) => t.width == width && t.height == height);
    if (i < 0) {
      _targets.add(_Target(context, width, height, samples));
      i = _targets.length - 1;
    }
    final t = _targets.removeAt(i);
    // Not one much larger, such as a saved picture's, nor a third.
    _targets.removeWhere((o) => o.width * o.height > width * height * 2.4);
    if (_targets.length > 1) _targets.removeAt(0);
    _targets.add(t);
    return t;
  }

  @override
  ui.Image draw(GpuFrame frame, int width, int height) {
    final on = _target(width, height);
    final target = on.surface.acquireNextFrame();
    final msaa = on.multisample;
    try {
      final commands = context.createCommandBuffer();
      host.reset();
      final e = mapsUp == 0 || depthPipeline == null ? null : frame.effects;
      final light = Float32List(40);
      gpu.Texture? eyeMap;
      if (e != null) {
        if (e.sun > 0 &&
            (sunKey != e.lightKey || !identical(sunSolids, e.solids))) {
          sunMap ??= _map(gpuShadowMapSize, gpuShadowMapSize);
          sunDepth ??= _mapDepth(gpuShadowMapSize, gpuShadowMapSize);
          _distances(
              sunMap!,
              sunDepth!,
              e,
              e.light,
              Float32List.fromList(
                  [e.light[2], e.light[6], e.light[10], e.light[14]]));
          sunKey = e.lightKey;
          sunSolids = e.solids;
        }
        if (e.corners > 0) {
          // Half the size is plenty for what is a soft darkening.
          eyeMap = on.eyeMap ??= _map((width / 2).ceil(), (height / 2).ceil());
          on.eyeDepth ??= _mapDepth(eyeMap.width, eyeMap.height);
          _distances(eyeMap, on.eyeDepth!, e, e.camera, e.cameraRow);
        }
        final eye = frame.eye!;
        light
          ..setAll(0, e.light)
          ..setAll(16, [eye.x, eye.y, eye.z, e.far])
          ..setAll(20, [e.forward.x, e.forward.y, e.forward.z, e.corners])
          ..setAll(24, [e.right.x, e.right.y, e.right.z, e.sx])
          ..setAll(28, [e.up.x, e.up.y, e.up.z, e.sy])
          ..setAll(32, [e.sun, 1 / gpuShadowMapSize, mapsUp, e.bias])
          ..setAll(36, [gpuCornerReach, 0, 0, 0]);
      }
      final lightView = host.emplace(ByteData.sublistView(light));
      final sun = e != null && e.sun > 0 ? sunMap! : white;
      final corners = eyeMap ?? white;
      final ground = frame.ground;
      final behind = ground == null
          ? vm.Vector4.zero()
          : vm.Vector4(ground.sky.r, ground.sky.g, ground.sky.b, 1);
      final pass = commands.createRenderPass(gpu.RenderTarget.singleColor(
          msaa == null
              ? gpu.ColorAttachment(
                  texture: target.colorTexture, clearValue: behind)
              : gpu.ColorAttachment(
                  texture: msaa,
                  resolveTexture: target.colorTexture,
                  storeAction: gpu.StoreAction.multisampleResolve,
                  clearValue: behind),
          depthStencilAttachment: gpu.DepthStencilAttachment(
              texture: on.depth, depthClearValue: 1)));
      final camera = host.emplace(ByteData.sublistView(frame.info));
      void batches(List<GpuBatch> list) {
        for (final b in list) {
          if (b.count == 0) continue;
          pass
            ..clearBindings()
            ..bindVertexBuffer(_kept(b.vertices))
            ..bindUniform(frameInfo, camera)
            ..bindUniform(lightInfo, lightView)
            ..bindTexture(shadowMap, sun, sampler: _nearest)
            ..bindTexture(depthMap, corners, sampler: _nearest)
            ..draw(b.count);
        }
      }

      pass
        ..bindPipeline(pipeline)
        ..setDepthCompareOperation(gpu.CompareFunction.lessEqual)
        ..setDepthWriteEnable(true)
        ..setColorBlendEnable(false);
      batches(frame.opaque);
      if (ground != null) {
        // Behind it all, and after it: no pixel of it is worked out where
        // the house stands.
        pass
          ..clearBindings()
          ..bindPipeline(groundPipeline)
          ..setDepthWriteEnable(false)
          ..bindVertexBuffer(_kept(ground.batch.vertices))
          ..bindUniform(
              groundPlace, host.emplace(ByteData.sublistView(frame.mvp)))
          ..bindUniform(
              groundInfo, host.emplace(ByteData.sublistView(ground.info)))
          ..bindUniform(groundLight, lightView)
          ..bindTexture(groundShadow, sun, sampler: _nearest)
          ..draw(ground.batch.count)
          ..bindPipeline(pipeline);
      }
      // Glass and the like: over what is behind, hidden by what is in
      // front, and not hiding each other.
      pass
        ..setDepthWriteEnable(false)
        ..setColorBlendEnable(true)
        // Colours arrive with alpha multiplied in, which is what the
        // default equation blends: source + destination × (1 − alpha).
        ..setColorBlendEquation(gpu.ColorBlendEquation());
      // The edges lie on the faces they outline: drawn after every solid
      // face, so each is hidden only by what is truly in front of it.
      for (final edges in [frame.edges, frame.ghosts]) {
        if (edges == null) continue;
        pass
          ..clearBindings()
          ..bindPipeline(edgePipeline)
          ..bindVertexBuffer(_kept(edges.batch.vertices))
          ..bindUniform(
              edgeInfo, host.emplace(ByteData.sublistView(edges.info)))
          ..draw(edges.batch.count)
          ..bindPipeline(pipeline);
      }
      batches(frame.translucent);
      target.present(commands);
      final frameNumber = ++_sent;
      commands.submit(completionCallback: (_) {
        if (frameNumber > _finished) _finished = frameNumber;
        if (_finished == _sent) {
          _drawn?.complete();
          _drawn = null;
        }
      });
    } catch (_) {
      // Drops the frame and rethrows: the caller handles it.
      target.discard();
      rethrow;
    }
    return on.surface.currentImage!;
  }
}

/// Vertices kept on the GPU.
class _Buffer {
  _Buffer(this.buffer);
  final gpu.DeviceBuffer buffer;
  Float32List? data;

  /// The last frame that read it.
  int lastFrame = 0;
}

/// What a view of one size is drawn on.
class _Target {
  _Target(gpu.GpuContext context, this.width, this.height, int samples)
      : surface = context.createImageSurface(width, height,
            format: gpu.PixelFormat.r8g8b8a8UNormInt),
        depth = context.createTexture(
            gpu.StorageMode.deviceTransient, width, height,
            format: context.defaultDepthStencilFormat,
            sampleCount: samples,
            enableShaderReadUsage: false),
        multisample = samples == 1
            ? null
            : context.createTexture(
                gpu.StorageMode.deviceTransient, width, height,
                sampleCount: samples, enableShaderReadUsage: false);

  final int width;
  final int height;
  final gpu.GpuImageSurface surface;
  final gpu.Texture depth;
  final gpu.Texture? multisample;

  /// Distances from the eye at half the size, once corners are drawn.
  gpu.Texture? eyeMap;
  gpu.Texture? eyeDepth;
}
