import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'dart:ui' show Offset;
import 'package:sensors_plus/sensors_plus.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';

/// One reading of the phone's motion. Gyroscope rates are in rad/s about
/// the device's axes (x to the right, y to the top, z out of the screen);
/// the accelerometer, gravity included, in m/s². A missing reading is NaN.
@immutable
class TiltSample {
  const TiltSample({
    this.gx = double.nan,
    this.gy = double.nan,
    this.ax = double.nan,
    this.ay = double.nan,
    this.az = double.nan,
    required this.t,
  });
  final double gx;
  final double gy;
  final double ax;
  final double ay;
  final double az;
  final Duration t;

  bool get hasRate => !gx.isNaN && !gy.isNaN;
  bool get hasGravity => !ax.isNaN && !ay.isNaN && !az.isNaN;
}

/// Where tilt readings come from: the phone's sensors, or a test's script.
abstract class TiltSource {
  Stream<TiltSample> get samples;
}

/// The gyroscope and accelerometer at 50 Hz through `sensors_plus`. On a
/// platform without them the stream ends in an error, and the page falls
/// back to the pointer or an idle sway.
class SensorsTiltSource implements TiltSource {
  @override
  Stream<TiltSample> get samples {
    // Closed by its listener's cancel.
    // ignore: close_sinks
    late StreamController<TiltSample> out;
    StreamSubscription<GyroscopeEvent>? gyro;
    StreamSubscription<AccelerometerEvent>? accel;
    final clock = Stopwatch()..start();
    void fail(Object e) {
      if (!out.isClosed) out.addError(e);
    }

    out = StreamController<TiltSample>(
      onListen: () {
        try {
          gyro = gyroscopeEventStream(
                  samplingPeriod: SensorInterval.gameInterval)
              .listen(
                  (e) =>
                      out.add(TiltSample(gx: e.x, gy: e.y, t: clock.elapsed)),
                  onError: fail,
                  cancelOnError: true);
          accel = accelerometerEventStream(
                  samplingPeriod: SensorInterval.gameInterval)
              .listen(
                  (e) => out.add(
                      TiltSample(ax: e.x, ay: e.y, az: e.z, t: clock.elapsed)),
                  onError: (_) {},
                  cancelOnError: true);
        } on Object catch (e) {
          fail(e);
        }
      },
      onCancel: () async {
        await gyro?.cancel();
        await accel?.cancel();
      },
    );
    return out.stream;
  }
}

/// A source a test drives by hand.
class FakeTiltSource implements TiltSource {
  final _out = StreamController<TiltSample>.broadcast();
  int listeners = 0;
  Duration _t = Duration.zero;

  @override
  Stream<TiltSample> get samples {
    // Closed by its listener's cancel.
    // ignore: close_sinks
    late StreamController<TiltSample> one;
    StreamSubscription<TiltSample>? sub;
    one = StreamController<TiltSample>(onListen: () {
      listeners++;
      sub = _out.stream.listen(one.add);
    }, onCancel: () {
      listeners--;
      return sub?.cancel();
    });
    return one.stream;
  }

  /// A gyroscope reading [after] the last one.
  void rate(double gx, double gy,
      {Duration after = const Duration(milliseconds: 20)}) {
    _t += after;
    _out.add(TiltSample(gx: gx, gy: gy, t: _t));
  }

  /// An accelerometer reading [after] the last one.
  void gravity(double ax, double ay, double az,
      {Duration after = const Duration(milliseconds: 20)}) {
    _t += after;
    _out.add(TiltSample(ax: ax, ay: ay, az: az, t: _t));
  }
}

/// The phone's tilt, as two values in -1..1 that the scene reads.
///
/// Gyroscope rates are integrated to two angles from the pose held when
/// the page opened, leak back to centre with a 3 s time constant (so a
/// held tilt drifts home and gyro drift cannot build up), pass a soft
/// clamp at 14°, and are followed by a critically damped spring. Without
/// sensors the pointer or a slow sway stands in.
class IntroTilt extends ChangeNotifier {
  IntroTilt({this.signX = 1, this.signY = 1});

  /// Flip if an axis swims the wrong way on a device.
  final double signX;
  final double signY;

  double x = 0;
  double y = 0;
  double _vx = 0;
  double _vy = 0;

  /// The level in degrees (gravity seen across the screen), or null when
  /// the phone lies flat or there is no accelerometer.
  double? levelDeg;

  /// True once a gyroscope reading has come in.
  bool live = false;

  /// Where the pointer is, -1..1, when a mouse stands in for the sensors.
  Offset? pointer;

  double _rawX = 0;
  double _rawY = 0;
  Duration? _lastRate;
  Duration? _lastGravity;
  double _gx = 0;
  double _gy = 0;
  double _gz = 9.8;

  static const _degPerRad = 180 / math.pi;

  /// Takes one reading.
  void add(TiltSample s) {
    if (s.hasRate) {
      final dt = _lastRate == null
          ? 0.0
          : ((s.t - _lastRate!).inMicroseconds / 1e6).clamp(0.0, 0.05);
      _lastRate = s.t;
      live = true;
      var rx = s.gy * _degPerRad;
      var ry = s.gx * _degPerRad;
      if (rx.abs() < IntroDims.deadZoneDegPerSec) rx = 0;
      if (ry.abs() < IntroDims.deadZoneDegPerSec) ry = 0;
      final leak = math.exp(-dt / IntroDims.recenterSeconds);
      _rawX = (_rawX + rx * dt * signX) * leak;
      _rawY = (_rawY + ry * dt * signY) * leak;
    }
    if (s.hasGravity) {
      final dt = _lastGravity == null
          ? 1.0
          : ((s.t - _lastGravity!).inMicroseconds / 1e6).clamp(0.0, 0.2);
      _lastGravity = s.t;
      final k = 1 - math.exp(-dt / IntroDims.gravityTau);
      _gx += (s.ax - _gx) * k;
      _gy += (s.ay - _gy) * k;
      _gz += (s.az - _gz) * k;
      levelDeg = _gz.abs() < 8.5
          ? (math.atan2(_gx, _gy) * _degPerRad).clamp(-20.0, 20.0)
          : null;
    }
  }

  /// Starts again from centre, as after the app comes back.
  void recenter() {
    _rawX = _rawY = 0;
    _lastRate = null;
  }

  /// Where the follower is heading.
  Offset target(double seconds, {required bool sway}) {
    if (live) {
      return Offset(_tanh(_rawX / IntroDims.fullScaleDeg),
          _tanh(_rawY / IntroDims.fullScaleDeg));
    }
    if (pointer case final p?) return p;
    if (!sway) return Offset.zero;
    return Offset(.35 * math.sin(2 * math.pi * seconds / 7.0),
        .25 * math.sin(2 * math.pi * seconds / 9.0 + 1.3));
  }

  /// Moves the follower [dt] seconds toward [goal]; true while it moves.
  bool step(double dt, Offset goal) {
    var left = dt.clamp(0.0, 0.1);
    while (left > 0) {
      final h = math.min(left, 1 / 120);
      left -= h;
      _vx += (IntroDims.followStiffness * (goal.dx - x) -
              IntroDims.followDamping * _vx) *
          h;
      _vy += (IntroDims.followStiffness * (goal.dy - y) -
              IntroDims.followDamping * _vy) *
          h;
      x += _vx * h;
      y += _vy * h;
    }
    notifyListeners();
    return (goal.dx - x).abs() > 1e-3 ||
        (goal.dy - y).abs() > 1e-3 ||
        _vx.abs() > 1e-3 ||
        _vy.abs() > 1e-3;
  }

  /// Offset of a depth layer whose full-scale horizontal shift is [full].
  Offset layer(double full) =>
      Offset(x * full, y * full * IntroDims.verticalFactor);

  static double _tanh(double v) {
    final e = math.exp(2 * v);
    return (e - 1) / (e + 1);
  }
}
