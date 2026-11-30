// Soft aquarium doodles — same theme assets; gravity follows device tilt.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../../core/theme/editor_home_theme.dart';

/// Floating unique SVG doodles behind home content (tilt-aware soft physics).
class EditorHomeBackground extends StatefulWidget {
  /// Creates the animated background layer.
  const EditorHomeBackground({super.key});

  @override
  State<EditorHomeBackground> createState() => _EditorHomeBackgroundState();
}

class _EditorHomeBackgroundState extends State<EditorHomeBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  /// Tilt gravity off for now — doodles only do normal float.
  static const _gravityEnabled = false;

  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  Duration _throttleAccum = Duration.zero;
  StreamSubscription<AccelerometerEvent>? _accelSub;

  /// Drives Positioned/Transform only — SVG children stay stable instances.
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);

  /// Smoothed unit gravity in screen space (y+ = down). Default: sink down.
  Offset _gravity = const Offset(0, 1);
  double _calmSeconds = 0;
  bool _floating = true;

  Size _tank = Size.zero;
  double _baseSize = 44;
  double _animationSeconds = 6;
  double _driftAmount = 16;
  Color _doodleColor = const Color(0x00000000);
  final List<_DoodleParticle> _particles = [];
  final List<Widget> _spriteWidgets = [];
  double _simTime = 0;

  /// Two copies keep the look dense without 42 SVG rebuilds every frame.
  static const _copiesPerDoodle = 2;

  /// Cap simulation + notify rate (~30fps) so scroll stays smooth.
  static const _minStep = Duration(milliseconds: 33);

  /// Spawn seeds — one layout per unique asset; each is spawned [_copiesPerDoodle]×.
  static const _seeds = <({
    double x,
    double y,
    double scale,
    double phase,
    double rotation,
  })>[
    (x: 0.05, y: 0.04, scale: 1.12, phase: 0.0, rotation: -0.15),
    (x: 0.84, y: 0.06, scale: 1.0, phase: 1.2, rotation: 0.2),
    (x: 0.42, y: 0.12, scale: 0.94, phase: 2.4, rotation: 0.1),
    (x: 0.10, y: 0.22, scale: 1.08, phase: 0.7, rotation: -0.25),
    (x: 0.78, y: 0.26, scale: 1.14, phase: 3.1, rotation: 0.18),
    (x: 0.48, y: 0.34, scale: 0.96, phase: 1.9, rotation: -0.1),
    (x: 0.06, y: 0.42, scale: 1.06, phase: 4.3, rotation: 0.3),
    (x: 0.88, y: 0.46, scale: 1.1, phase: 2.6, rotation: -0.2),
    (x: 0.30, y: 0.54, scale: 0.98, phase: 5.0, rotation: 0.12),
    (x: 0.70, y: 0.60, scale: 1.08, phase: 0.4, rotation: -0.18),
    (x: 0.08, y: 0.70, scale: 1.02, phase: 3.7, rotation: 0.22),
    (x: 0.82, y: 0.76, scale: 1.16, phase: 1.5, rotation: -0.12),
    (x: 0.22, y: 0.86, scale: 0.98, phase: 4.9, rotation: 0.16),
    (x: 0.62, y: 0.90, scale: 1.12, phase: 2.2, rotation: -0.28),
  ];

  /// Extra offsets for the 2nd / 3rd copy of each doodle.
  static const _copyJitter = <({double dx, double dy, double scaleMul, double phaseAdd})>[
    (dx: 0.0, dy: 0.0, scaleMul: 1.0, phaseAdd: 0.0),
    (dx: 0.12, dy: -0.08, scaleMul: 0.88, phaseAdd: 2.1),
    (dx: -0.10, dy: 0.10, scaleMul: 0.78, phaseAdd: 4.0),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick)..start();
    if (_gravityEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _listenAccel());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final paused = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;
    _ticker.muted = paused;
    if (!_gravityEnabled) return;
    if (state == AppLifecycleState.resumed) {
      _listenAccel();
    } else if (paused) {
      _accelSub?.cancel();
      _accelSub = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final home = context.editorHomeTheme;
    _baseSize = home.doodleBaseSize;
    _animationSeconds = home.doodleAnimationSeconds;
    _driftAmount = home.doodleDriftAmount;
    _doodleColor = home.doodleColor.withValues(alpha: home.doodleOpacity);
    _ensureParticles(MediaQuery.sizeOf(context), _baseSize);
    _rebuildSprites();
  }

  void _rebuildSprites() {
    _spriteWidgets
      ..clear()
      ..addAll(
        _particles.map(
          (p) => RepaintBoundary(
            child: SvgPicture.asset(
              p.asset,
              width: p.size,
              height: p.size,
              colorFilter: ColorFilter.mode(_doodleColor, BlendMode.srcIn),
            ),
          ),
        ),
      );
  }

  void _listenAccel() {
    if (!mounted) return;
    _accelSub?.cancel();
    try {
      _accelSub = accelerometerEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        _onAccel,
        onError: (_) {
          // Emulator / desktop: keep default downward gravity.
        },
        cancelOnError: false,
      );
    } catch (_) {
      // sensors unavailable — fixed down gravity.
    }
  }

  void _onAccel(AccelerometerEvent event) {
    // Accelerometer includes gravity and points "up" (opposite of fall).
    // Screen fall direction (y+ down): (-x, y) — same as sensors_plus snake demo.
    final raw = Offset(-event.x, event.y);
    final mag = raw.distance;
    // Flat on table: xy ~0 — keep last direction instead of zeroing.
    if (mag < 0.6) return;
    final sample = raw / mag;
    final next = Offset.lerp(_gravity, sample, 0.45)!;
    // Unstick settled doodles when tilt direction changes a lot.
    if ((next - _gravity).distance > 0.12) {
      for (final p in _particles) {
        p.vel += next * 40;
      }
      _calmSeconds = 0;
      _floating = false;
    }
    _gravity = next;
  }

  void _ensureParticles(Size tank, double baseSize) {
    if (tank.width < 1 || tank.height < 1) return;

    const assets = EditorHomeTheme.doodleAssets;
    final expected = assets.length * _copiesPerDoodle;

    if (_particles.length == expected && _tank == tank) {
      for (final p in _particles) {
        final next = baseSize * p.scale;
        if ((p.size - next).abs() > 0.5) {
          p.size = next;
          p.radius = next * 0.42;
        }
      }
      return;
    }

    final oldTank = _tank;
    final hadParticles = _particles.length == expected;
    _tank = tank;

    if (!hadParticles) {
      _particles.clear();
      for (var i = 0; i < assets.length; i++) {
        final seed = _seeds[i];
        for (var c = 0; c < _copiesPerDoodle; c++) {
          final jitter = _copyJitter[c];
          final scale = seed.scale * jitter.scaleMul;
          final size = baseSize * scale;
          final x = (seed.x + jitter.dx).clamp(0.02, 0.90);
          final y = (seed.y * 0.45 + jitter.dy + c * 0.04).clamp(0.02, 0.75);
          // Spread float homes across the whole screen (normal bob layout).
          final homeX = (seed.x + jitter.dx * 0.85).clamp(0.04, 0.88);
          final homeY = (seed.y * 0.92 + c * 0.03 + jitter.dy * 0.5)
              .clamp(0.04, 0.88);
          final home = Offset(tank.width * homeX, tank.height * homeY);
          _particles.add(
            _DoodleParticle(
              asset: assets[i],
              scale: scale,
              size: size,
              radius: size * 0.42,
              // Start at float homes when gravity is off.
              pos: _gravityEnabled
                  ? Offset(tank.width * x, tank.height * y)
                  : home,
              floatHome: home,
              vel: Offset.zero,
              angle: seed.rotation + c * 0.35,
              phase: seed.phase + jitter.phaseAdd,
            ),
          );
        }
      }
      return;
    }

    if (oldTank.width > 0 && oldTank.height > 0) {
      final sx = tank.width / oldTank.width;
      final sy = tank.height / oldTank.height;
      for (final p in _particles) {
        p.size = baseSize * p.scale;
        p.radius = p.size * 0.42;
        p.pos = Offset(p.pos.dx * sx, p.pos.dy * sy);
        p.floatHome = Offset(p.floatHome.dx * sx, p.floatHome.dy * sy);
        p.clampToTank(tank);
      }
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted) return;
    // Honour the OS "Reduce Motion" setting and off-screen tickers: no
    // particle updates, no repaints.
    if (!TickerMode.valuesOf(context).enabled ||
        MediaQuery.disableAnimationsOf(context)) {
      _lastElapsed = elapsed;
      _throttleAccum = Duration.zero;
      return;
    }

    final tank = _tank;
    if (tank.width < 1 || _particles.isEmpty) {
      _lastElapsed = elapsed;
      return;
    }

    final rawDelta = elapsed - _lastElapsed;
    _lastElapsed = elapsed;
    if (rawDelta <= Duration.zero) return;
    _throttleAccum += rawDelta;
    if (_throttleAccum < _minStep) return;

    var dt = _throttleAccum.inMicroseconds / 1e6;
    _throttleAccum = Duration.zero;
    dt = dt.clamp(1 / 120, 1 / 15);
    _simTime += dt;

    final wobble = _driftAmount;
    const pad = 8.0;

    if (!_gravityEnabled) {
      _stepFloat(dt: dt, tank: tank, pad: pad);
      _frame.value++;
      return;
    }

    // Phone mostly upright + still → float mode (spread out, normal bob).
    final upright = _gravity.dy > 0.72 && _gravity.dx.abs() < 0.35;
    if (upright) {
      _calmSeconds = (_calmSeconds + dt).clamp(0.0, 3.0);
    } else {
      _calmSeconds = 0;
      _floating = false;
    }
    if (!_floating && _calmSeconds > 0.85) {
      _floating = true;
    }

    if (_floating) {
      _stepFloat(dt: dt, tank: tank, pad: pad);
    } else {
      _stepPhysics(dt: dt, tank: tank, wobble: wobble, pad: pad);
    }

    _frame.value++;
  }

  /// Cruise speed for corner-to-corner bounce (px/s) — same gentle feel as old float.
  static const _bounceSpeed = 36.0;

  void _ensureBounceVelocity(_DoodleParticle p) {
    if (p.vel.distance >= _bounceSpeed * 0.5) return;
    // Deterministic direction from phase so each doodle differs.
    final angle = p.phase * 1.7 + p.scale * 2.3;
    p.vel = Offset(math.cos(angle), math.sin(angle)) * _bounceSpeed;
  }

  void _stepFloat({
    required double dt,
    required Size tank,
    required double pad,
  }) {
    // No settle — keep drifting and bouncing corner ↔ corner at constant speed.
    for (final p in _particles) {
      _ensureBounceVelocity(p);
      // Lock speed so bounce never slows down.
      final speed = p.vel.distance;
      if (speed > 0.01) {
        p.vel = p.vel * (_bounceSpeed / speed);
      }
      p.pos += p.vel * dt;
      p.angle += (p.vel.dx * 0.004) * dt;

      final minX = -p.size * 0.15;
      final maxX = tank.width - p.size * 0.85;
      final minY = pad;
      final maxY = math.max(pad, tank.height - p.size - pad);

      if (p.pos.dx < minX) {
        p.pos = Offset(minX, p.pos.dy);
        p.vel = Offset(p.vel.dx.abs(), p.vel.dy);
      } else if (p.pos.dx > maxX) {
        p.pos = Offset(maxX, p.pos.dy);
        p.vel = Offset(-p.vel.dx.abs(), p.vel.dy);
      }
      if (p.pos.dy < minY) {
        p.pos = Offset(p.pos.dx, minY);
        p.vel = Offset(p.vel.dx, p.vel.dy.abs());
      } else if (p.pos.dy > maxY) {
        p.pos = Offset(p.pos.dx, maxY);
        p.vel = Offset(p.vel.dx, -p.vel.dy.abs());
      }
    }

    // Soft push apart without killing cruise speed.
    _separate(preferredGap: 1.15, bounce: 0.4);
    for (final p in _particles) {
      final speed = p.vel.distance;
      if (speed > 0.01) {
        p.vel = p.vel * (_bounceSpeed / speed);
      } else {
        _ensureBounceVelocity(p);
      }
      p.clampToTank(tank);
    }
  }

  void _stepPhysics({
    required double dt,
    required Size tank,
    required double wobble,
    required double pad,
  }) {
    final sinkScale = 6.0 / _animationSeconds.clamp(1.5, 20);
    const baseGravity = 52.0;
    final gravityStrength = baseGravity * sinkScale;
    const drag = 0.85;
    const restitution = 0.62;
    final accel = _gravity * gravityStrength;

    for (final p in _particles) {
      p.vel += accel * dt;
      p.vel *= math.max(0.0, 1.0 - drag * dt);
      p.pos += p.vel * dt;

      final spin = (p.vel.dx * 0.003 - p.vel.dy * 0.002).clamp(-2.0, 2.0);
      p.angle += spin * dt;

      final minX = -p.size * 0.15;
      final maxX = tank.width - p.size * 0.85;
      final minY = pad;
      final maxY = math.max(pad, tank.height - p.size - pad);

      if (p.pos.dx < minX) {
        p.pos = Offset(minX, p.pos.dy);
        p.vel = Offset(-p.vel.dx * restitution, p.vel.dy * 0.95);
      } else if (p.pos.dx > maxX) {
        p.pos = Offset(maxX, p.pos.dy);
        p.vel = Offset(-p.vel.dx * restitution, p.vel.dy * 0.95);
      }
      if (p.pos.dy < minY) {
        p.pos = Offset(p.pos.dx, minY);
        p.vel = Offset(p.vel.dx * 0.95, -p.vel.dy * restitution);
      } else if (p.pos.dy > maxY) {
        p.pos = Offset(p.pos.dx, maxY);
        p.vel = Offset(p.vel.dx * 0.95, -p.vel.dy * restitution);
      }
    }

    _separate(preferredGap: 1.0, bounce: 0.72);

    for (final p in _particles) {
      if (p.vel.distance < 14) {
        final w = math.sin(_simTime * 1.6 + p.phase) * wobble * 0.28;
        p.pos = Offset(p.pos.dx + w * dt * 10, p.pos.dy);
        p.angle += math.cos(_simTime * 1.2 + p.phase) * 0.12 * dt;
      }
      p.clampToTank(tank);
    }
  }

  void _separate({required double preferredGap, required double bounce}) {
    for (var i = 0; i < _particles.length; i++) {
      for (var j = i + 1; j < _particles.length; j++) {
        final a = _particles[i];
        final b = _particles[j];
        final ca = a.center;
        final cb = b.center;
        var delta = cb - ca;
        var dist = delta.distance;
        final minDist = (a.radius + b.radius) * preferredGap;
        if (dist < 0.001) {
          delta = Offset(0.01 + (i + j) * 0.001, 0.01);
          dist = delta.distance;
        }
        if (dist >= minDist) continue;

        final n = delta / dist;
        final overlap = minDist - dist;
        final push = n * (overlap * 0.5 * 0.9);
        a.pos -= push;
        b.pos += push;

        final rel = b.vel - a.vel;
        final vn = rel.dx * n.dx + rel.dy * n.dy;
        if (vn < 0) {
          final impulse = n * (vn * bounce);
          a.vel += impulse;
          b.vel -= impulse;
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accelSub?.cancel();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: home.pageGradient),
          ),
        ),
        RepaintBoundary(
          child: ListenableBuilder(
            listenable: _frame,
            builder: (context, _) {
              final count = math.min(_particles.length, _spriteWidgets.length);
              return Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < count; i++)
                    Positioned(
                      left: _particles[i].pos.dx,
                      top: _particles[i].pos.dy,
                      child: Transform.rotate(
                        angle: _particles[i].angle,
                        child: _spriteWidgets[i],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DoodleParticle {
  _DoodleParticle({
    required this.asset,
    required this.scale,
    required this.size,
    required this.radius,
    required this.pos,
    required this.floatHome,
    required this.vel,
    required this.angle,
    required this.phase,
  });

  final String asset;
  final double scale;
  double size;
  double radius;
  Offset pos;
  Offset floatHome;
  Offset vel;
  double angle;
  final double phase;

  Offset get center => pos + Offset(size / 2, size / 2);

  void clampToTank(Size tank) {
    const pad = 8.0;
    final minX = -size * 0.15;
    final maxX = tank.width - size * 0.85;
    const minY = pad;
    final maxY = math.max(pad, tank.height - size - pad);
    pos = Offset(
      pos.dx.clamp(minX, maxX),
      pos.dy.clamp(minY, maxY),
    );
  }
}
