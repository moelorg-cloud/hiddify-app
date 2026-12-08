
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

enum EclipseLook { idle, starting, waiting, connected, stopping, error }

class EclipseFrame {
  const EclipseFrame({
    required this.look,
    required this.previous,
    required this.since,
    required this.time,
    required this.color,
    required this.previousColor,
  });

  final EclipseLook look;
  final EclipseLook previous;
  final double since;
  final double time;
  final Color color;
  final Color previousColor;

  Color get logoColor => Color.lerp(previousColor, color, _easeInOut(since / .45))!;

  EclipseFrame get _before => EclipseFrame(
        look: previous,
        previous: previous,
        since: 3 + since,
        time: time,
        color: previousColor,
        previousColor: previousColor,
      );
}

class EclipseTraffic {
  const EclipseTraffic({this.down = 0, this.up = 0});

  final double down;
  final double up;

  double get total => math.max(down, up);

  @override
  bool operator ==(Object other) =>
      other is EclipseTraffic && other.down == down && other.up == up;

  @override
  int get hashCode => Object.hash(down, up);

  static const _steps = [
    (200.0, .2),
    (500.0, .5),
    (1024.0, .65),
    (10 * 1024.0, .8),
    (100 * 1024.0, 1.0),
  ];

  static double level(num bytesPerSecond) {
    final b = bytesPerSecond.toDouble();
    if (b <= 0) return 0;

    var (from, fromLevel) = _steps.first;

    if (b <= from) return fromLevel * b / from;

    for (final (to, toLevel) in _steps.skip(1)) {
      if (b <= to) {
        return fromLevel +
            (toLevel - fromLevel) *
                math.log(b / from) /
                math.log(to / from);
      }
      (from, fromLevel) = (to, toLevel);
    }

    return 1;
  }
}

class EclipseButtonPainter extends CustomPainter {
  EclipseButtonPainter({
    required this.frame,
    required this.radius,
    required this.traffic,
    required this.dark,
    this.drawLogo = true,
    this.logoOpacity = 1,
    this.pixelRatio = 1,
    this.simple = false,
    super.repaint,
  });

  final EclipseFrame frame;
  final double radius;
  final EclipseTraffic traffic;
  final bool dark;
  final bool drawLogo;
  final double logoOpacity;
  final double pixelRatio;
  final bool simple;

  static const _fade = .35;

  static Rect errorBadgeRect(Offset center, double radius) =>
      Rect.fromCircle(
        center: center + Offset.fromDirection(math.pi / 4, radius * .74),
        radius: radius * .22,
      );

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame;

    _Ctx ctx(EclipseFrame frame) =>
        _Ctx(this, canvas, size.center(Offset.zero), frame);

    if (f.since >= _fade || f.previous == f.look) {
      return _paintLook(ctx(f));
    }

    final a = _easeInOut(f.since / _fade);
    final bounds = Offset.zero & size;

    ctx(f).disc();

    canvas.saveLayer(
      bounds,
      Paint()..color = Color.fromRGBO(0, 0, 0, 1 - a),
    );
    _paintLook(ctx(f._before));
    canvas.restore();

    canvas.saveLayer(
      bounds,
      Paint()..color = Color.fromRGBO(0, 0, 0, a),
    );
    _paintLook(ctx(f));
    canvas.restore();
  }

  @override
  bool shouldRepaint(EclipseButtonPainter old) =>
      old.frame.look != frame.look ||
      old.frame.previous != frame.previous ||
      old.frame.since != frame.since ||
      old.frame.time != frame.time ||
      old.frame.color != frame.color ||
      old.frame.previousColor != frame.previousColor ||
      old.traffic != traffic ||
      old.dark != dark ||
      old.radius != radius ||
      old.drawLogo != drawLogo ||
      old.logoOpacity != logoOpacity ||
      old.pixelRatio != pixelRatio ||
      old.simple != simple;
}

void _paintLook(_Ctx x) {
  switch (x.f.look) {
    case EclipseLook.idle:
      x.disc();
      x.logo();
    case EclipseLook.starting:
      x.disc();
      _barsWave(x);
    case EclipseLook.waiting:
      x.disc();
      _radar(x);
      _barsWave(x);
    case EclipseLook.connected:
      _connected(x);
    case EclipseLook.stopping:
      x.disc();
      _barsWave(x, backwards: true);
    case EclipseLook.error:
      _error(x);
  }
}

// ---------------------------------------------------------------------------------------------
// Logo animation

const Color _moelGold = Color(0xFFC7A34B);

void _barsWave(_Ctx x, {bool backwards = false}) {
  if (!x.p.drawLogo) return;

  final color = _alpha(_moelGold, x.p.logoOpacity);

  double rank(int part) => backwards
      ? _MoelLogo.rank.last - _MoelLogo.rank[part]
      : _MoelLogo.rank[part];

  final shade = [
    for (var i = 0; i < 4; i++)
      _alpha(
        color,
        .4 + .6 * _bump((x.f.time - rank(i) * .3) % 1.6),
      ),
  ];

  x.logoSpace((c) {
    // Shield outline behind the M.
    c.drawPath(
      _MoelLogo.shield,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = _alpha(color, .7),
    );

    // Four animated sections of the M.
    for (var i = 0; i < 4; i++) {
      c.save();
      c.clipRect(_MoelLogo.clipOf(i), doAntiAlias: false);
      c.drawPath(
        _MoelLogo.all,
        Paint()..color = shade[i],
      );
      c.restore();
    }
  });
}

void _radar(_Ctx x) {
  final c = x.c;

  c.drawCircle(
    x.center,
    x.r - .5,
    Paint()
      ..shader = SweepGradient(
        colors: [_alpha(x.col, 0), _alpha(x.col, .14)],
        stops: const [.72, 1],
        transform: GradientRotation(2 * math.pi * x.f.time / 3.6),
      ).createShader(
        Rect.fromCircle(center: x.center, radius: x.r),
      ),
  );

  for (final g in [.45, .75]) {
    c.drawCircle(
      x.center,
      x.r * g,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = _alpha(x.col, .07),
    );
  }

  if (x.p.drawLogo) {
    x.logoSpace((c) {
      // Keep the radar behind the M and shield.
      c.drawPath(
        _MoelLogo.shield,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      );

      c.drawPath(
        _MoelLogo.all,
        Paint()..color = Colors.white,
      );
    });
  }
}

void _error(_Ctx x) {
  final s = x.f.since;
  x.disc();

  const weak = [.72, .58, .44, .32];
  final settled = _easeOut((s - .7) / .6);

  x.logo(
    ghost: _alpha(_moelGold, .16),
    dx: _shake(s),
    parts: _each((i) {
      final bar = _MoelLogo.bar[i];
      final drop = _easeOut((s - (3 - bar) * .1) / .55);
      final waver =
          .06 * math.sin(x.f.time * 2.3 + bar * 1.7) * settled;
      final fade =
          bar == 3 ? 1 - .4 * _osc(x.f.time, 2.2) * settled : 1.0;

      return _Part(
        fill: _lerp(1, weak[bar], drop) + waver,
        opacity: fade,
      );
    }),
  );

  final badge = EclipseButtonPainter.errorBadgeRect(x.center, x.r);
  final p = ((s - .9) % 1.8) / 1.8;

  if (s > .9) {
    x.c.drawCircle(
      badge.center,
      badge.width / 2 + 2.5 + 12 * _easeOut(p),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * (1 - p) + .5
        ..color = _alpha(x.col, .55 * (1 - p)),
    );
  }

  x.badge(_spring((s - .1) * 1.4) *
      (1 + .05 * _osc(s - .9, 1.8) * settled));
}

void _connected(_Ctx x) {
  final s = x.f.since;
  final t = x.p.traffic;
  final appear = _easeOut((s - .6) / 1.4);

  final down = t.down * appear;
  final up = t.up * appear;

  final downColor =
      x.p.dark ? const Color(0xFFFFB020) : const Color(0xFFF59E0B);
  final upColor =
      x.p.dark ? const Color(0xFF3F7BFF) : const Color(0xFF2563EB);

  _Light.sun.paint(x, downColor, down, additive: x.p.dark);
  _Light.plasma.paint(x, upColor, up, additive: false);

  x.ripple(s, x.col, duration: 1.4);
  x.disc();

  x.ring(
    x.r - .5,
    _alpha(
      Color.lerp(
        downColor,
        upColor,
        up / (down + up + 1e-6),
      )!,
      .55 * math.max(down, up),
    ),
    1.6,
  );

  final alive = _easeInOut((s - 1.2) / 1.2);
  final motion = x.p.simple ? 0.0 : alive;

  final h = [
    for (var b = 0; b < 4; b++)
      .75 + .25 * _spring(s * 1.1 - b * .12),
  ];

  double breathe(int bar) =>
      1 - motion *
          (.035 * _osc(x.f.time, 3.2, -bar * .12) - .03 * t.total);

  x.logo(
    parts: [
      for (var i = 0; i < 4; i++)
        _Part(scaleY: h[i] * breathe(i)),
    ],
  );

  x.star(
    x.toPx(const Offset(67, -2)),
    6 * _bump((s - .5) / .9),
  );

  if (alive <= 0 || !x.p.drawLogo) return;

  x.logoSpace((c) {
    c.clipRect(const Rect.fromLTRB(-2, -2, 66, 66));

    c.drawRect(
      const Rect.fromLTRB(-2, -2, 66, 66),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: .16 * alive),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(
          const Rect.fromLTRB(0, 0, 64, 64),
        ),
    );

    final p = ((s - 1.5) % 6) / 1.6;
    if (p <= 0 || p >= 1) return;

    final cx = _lerp(-30, 94, _easeInOut(p));

    c.translate(32, 32);
    c.rotate(.35);
    c.translate(-32, -32);

    final band = Rect.fromLTWH(cx - 12, -30, 24, 124);

    c.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: .28 * alive),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(band),
    );
  });
}

// ---------------------------------------------------------------------------------------------
// Light

class _Light {
  _Light({
    required this.reach,
    required this.flareReach,
    required this.curled,
    required int rays,
    required int raySeed,
    required this.seed,
  })  : _angle = Float64List.fromList([
          for (var i = 0; i < rays; i++)
            2 * math.pi * _hash(i, raySeed),
        ]),
        _turn = Float64List.fromList([
          for (var i = 0; i < rays; i++)
            if (_hash(i, raySeed + 1) > .5) 1 else -1,
        ]),
        _length = Float64List.fromList([
          for (var i = 0; i < rays; i++)
            .45 + .55 * _hash(i, raySeed + 2),
        ]),
        _flarePhase = Float64List.fromList([
          for (var k = 0; k < _flares; k++)
            _hash(k, seed),
        ]),
        _sparkSpeed = Float64List.fromList([
          for (var i = 0; i < _sparks; i++)
            .18 + .1 * _hash(i, seed + 4),
        ]),
        _sparkPhase = Float64List.fromList([
          for (var i = 0; i < _sparks; i++)
            _hash(i, seed + 5),
        ]),
        _sparkX = Float64List.fromList([
          for (var i = 0; i < _sparks; i++)
            math.cos(2 * math.pi * _hash(i, seed + 6)),
        ]),
        _sparkY = Float64List.fromList([
          for (var i = 0; i < _sparks; i++)
            math.sin(2 * math.pi * _hash(i, seed + 6)),
        ]);

  static final sun = _Light(
    reach: .6,
    flareReach: .75,
    curled: false,
    rays: 32,
    raySeed: 10,
    seed: 60,
  );

  static final plasma = _Light(
    reach: .95,
    flareReach: 1.05,
    curled: true,
    rays: 52,
    raySeed: 40,
    seed: 80,
  );

  static const _flares = 7;
  static const _sparks = 16;

  final double reach;
  final double flareReach;
  final bool curled;
  final int seed;

  final Float64List _angle;
  final Float64List _turn;
  final Float64List _length;
  final Float64List _flarePhase;
  final Float64List _sparkSpeed;
  final Float64List _sparkPhase;
  final Float64List _sparkX;
  final Float64List _sparkY;

  void paint(
    _Ctx x,
    Color color,
    double level, {
    required bool additive,
  }) {
    if (level <= .01) return;

    if (!additive) _halo(x, color, level, BlendMode.srcOver);

    _strokes(x, color, level);

    if (additive) _halo(x, color, level, BlendMode.plus);
  }

  void _halo(_Ctx x, Color color, double level, BlendMode blend) {
    final mesh = _Mesh.shared;
    final r = x.r;
    final outer = r * (1.04 + reach * level);
    final inner = r * .98;
    final peak = curled ? inner + (outer - inner) * .35 : inner;

    mesh.begin(x.center, color);
    mesh.rings([
      if (curled) (inner, 0.0),
      (peak, .3 * level),
      (peak + (outer - peak) * .35, .1 * level),
      (outer, 0.0),
    ]);
    mesh.draw(x.c, blend, textured: false);
  }

  void _strokes(_Ctx x, Color color, double level) {
    final mesh = _Mesh.shared;
    final r = x.r;
    final time = x.f.time;

    mesh.begin(x.center, color);

    final soft = curled ? _Soft.filament : _Soft.ray;
    final from = r - 2 + (curled ? r * .12 : 0);
    final drift = time * (curled ? .04 : .025);

    for (var i = 0; i < _angle.length; i++) {
      final len =
          r * reach * 1.2 * level * _length[i] *
              (.7 + .3 * math.sin(time * .35 + i));

      mesh.stroke(
        soft,
        r,
        angle: _angle[i] + drift * _turn[i],
        from: from,
        span: r + len - from,
        bent: curled ? len * .18 * math.sin(time * .5 + i * 1.7) : 0,
        lead: 0,
        opacity: .45 * level,
        curved: curled,
      );
    }

    for (var k = 0; k < _flares; k++) {
      final clock = time / 3.4 + _flarePhase[k];
      final round = clock.floor();
      final p = clock - round;
      final fade = _soft(p);

      final len = r *
          flareReach *
          level *
          (.6 + .4 * _hash(round * 7 + k, seed + 2)) *
          _easeOut(p / .6);

      if (fade <= 0 || len <= 0) continue;

      mesh.stroke(
        _Soft.flare,
        r,
        angle: 2 * math.pi * _hash(round * 7 + k, seed + 1),
        from: r - 1,
        span: len + 1,
        bent: len * .25 * (_hash(round, seed + 3) - .5),
        lead: .1,
        opacity: level * fade,
        curved: true,
      );
    }

    final fine = x.p.pixelRatio > 2;

    for (var i = 0; i < _sparks; i++) {
      final p = _fract(time * _sparkSpeed[i] + _sparkPhase[i]);
      final alpha = .7 * level * _bump(p);

      if (alpha <= 0) continue;

      final out = r + 3 + p * r * flareReach * level;

      mesh.dot(
        x.center.dx + _sparkX[i] * out,
        x.center.dy + _sparkY[i] * out,
        1.6,
        alpha,
        fine: fine,
      );
    }

    mesh.draw(x.c, BlendMode.srcOver, textured: true);
  }
}

// ---------------------------------------------------------------------------------------------
// Button body

class _Body {
  _Body._(
    this._center,
    this._r,
    this._dark,
    this._shadow,
    this._bevel,
  );

  static _Body? _kept;

  final Offset _center;
  final double _r;
  final bool _dark;
  final ui.Vertices _shadow;
  final ui.Vertices _bevel;

  static const _shade = [
    (-.75, .773),
    (-.25, .599),
    (.25, .401),
    (.75, .227),
    (1.25, .106),
    (1.75, .04),
    (2.4, .008),
    (3.2, 0.0),
  ];

  factory _Body(Offset center, double r, bool dark) {
    final kept = _kept;

    if (kept != null &&
        kept._center == center &&
        kept._r == r &&
        kept._dark == dark) {
      return kept;
    }

    kept?._shadow.dispose();
    kept?._bevel.dispose();

    final mesh = _Mesh.shared;

    mesh.begin(center.translate(0, 3), Colors.black);
    mesh.rings([
      for (final (at, share) in _shade)
        (r + at * 6, (dark ? .45 : .18) * share),
    ]);

    final shadow = mesh.vertices(textured: false);

    mesh.begin(center, Colors.black);
    mesh.rings([
      (r * .8, 0.0),
      (r, .07),
    ]);

    mesh.arc(
      _Soft.shade,
      radius: r - 4,
      start: math.pi * .1,
      sweep: math.pi * .55,
      opacity: .045,
    );

    mesh.paintIn(Colors.white);

    mesh.arc(
      _Soft.shine,
      radius: r - 2.5,
      start: math.pi * 1.1,
      sweep: math.pi * .5,
      opacity: .8,
      cap: _Soft.shine.cap,
    );

    return _kept = _Body._(
      center,
      r,
      dark,
      shadow,
      mesh.vertices(textured: true),
    );
  }

  void paint(Canvas canvas) {
    _Mesh.paint(
      canvas,
      _shadow,
      BlendMode.srcOver,
      textured: false,
    );

    canvas.drawCircle(
      _center,
      _r,
      Paint()..color = Colors.white,
    );

    _Mesh.paint(
      canvas,
      _bevel,
      BlendMode.srcOver,
      textured: true,
    );
  }
}

// ---------------------------------------------------------------------------------------------
// Soft strokes

class _Soft {
  _Soft(
    this._column, {
    required this.sigma,
    required this.widths,
  }) : assert(widths.length <= 2) {
    final (wide, under) = widths.first;
    final (narrow, over) = widths.last;
    final stacked = widths.length == 2;

    half = wide / 2 + 2.5 * sigma;
    _shape = [
      (wide, under),
      if (stacked) (narrow, over - .5 * under * over),
    ];

    _floor = _at(half);
    _centre = _at(0);
    _linear =
        under * _blurred(0, wide) +
            (stacked ? over * _blurred(0, narrow) : 0);
    _hidden = stacked
        ? under * over * _blurred(0, narrow)
        : 0;

    cap = math.pi /
        8 *
        (stacked
            ? (wide * under + narrow * over) / (under + over)
            : wide);
  }

  final int _column;
  final double sigma;
  final List<(double width, double strength)> widths;

  late final double half;
  late final double cap;
  late final List<(double, double)> _shape;
  late final double _floor;
  late final double _centre;
  late final double _linear;
  late final double _hidden;

  double get u => _Atlas.columnWidth * (_column + .5);

  double _blurred(double v, double width) {
    final k = 1 / (sigma * math.sqrt2);
    return .5 *
        (_erf((v + width / 2) * k) -
            _erf((v - width / 2) * k));
  }

  double _at(double v) =>
      _shape.fold(0, (sum, w) => sum + w.$2 * _blurred(v, w.$1));

  double profile(double v) =>
      (_at(v) - _floor) / (_centre - _floor);

  double strength(double opacity) =>
      opacity * (_linear - _hidden * opacity);

  static final ray = _Soft(
    0,
    sigma: 4,
    widths: const [(3.5, 1)],
  );

  static final filament = _Soft(
    1,
    sigma: 2.5,
    widths: const [(2.2, 1)],
  );

  static final flare = _Soft(
    2,
    sigma: 4,
    widths: const [(7, .35), (2.4, .7)],
  );

  static final shade = _Soft(
    3,
    sigma: 4,
    widths: const [(6, 1)],
  );

  static final shine = _Soft(
    4,
    sigma: 1.5,
    widths: const [(2, 1)],
  );

  static final all = [
    ray,
    filament,
    flare,
    shade,
    shine,
  ];
}

// ---------------------------------------------------------------------------------------------
// Texture atlas

abstract final class _Atlas {
  static const columnWidth = 4.0;
  static const height = 64.0;
  static const _white = 5;

  static const whiteU = columnWidth * (_white + .5);
  static const whiteV = height / 2;

  static const fineDot = Rect.fromLTWH(26, 0, 16, 16);
  static const coarseDot = Rect.fromLTWH(26, 18, 8, 8);
  static const _width = 44;

  static const _keep = Duration(seconds: 30);
  static final _age = Stopwatch();
  static ui.ImageShader? _shader;

  static ui.ImageShader get shader {
    final kept = _shader;

    if (kept != null && _age.elapsed < _keep) return kept;

    kept?.dispose();

    _age
      ..reset()
      ..start();

    return _shader = _bake();
  }

  static ui.ImageShader _bake() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final texel = Paint()
      ..blendMode = BlendMode.src
      ..isAntiAlias = false;

    for (final soft in _Soft.all) {
      for (var row = 0; row < height; row++) {
        final v = ((row + .5) / height * 2 - 1) * soft.half;

        canvas.drawRect(
          Rect.fromLTWH(
            soft._column * columnWidth,
            row.toDouble(),
            columnWidth,
            1,
          ),
          texel..color = Colors.white.withValues(
              alpha: _c01(soft.profile(v)),
            ),
        );
      }
    }

    canvas.drawRect(
      const Rect.fromLTWH(
        _white * columnWidth,
        0,
        columnWidth,
        height,
      ),
      texel..color = Colors.white,
    );

    for (final dot in [fineDot, coarseDot]) {
      canvas.drawCircle(
        dot.center,
        dot.width * .4,
        Paint()..color = Colors.white,
      );
    }

    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      _width,
      height.toInt(),
    );

    picture.dispose();

    final shader = ui.ImageShader(
      image,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.low,
    );

    image.dispose();

    return shader;
  }
}

// ---------------------------------------------------------------------------------------------
// Mesh

class _Mesh {
  _Mesh._();

  static final shared = _Mesh._();

  static const _room = 1280;
  static const _round = 64;

  static final _cos = Float64List.fromList([
    for (var k = 0; k < _round; k++)
      math.cos(2 * math.pi * k / _round),
  ]);

  static final _sin = Float64List.fromList([
    for (var k = 0; k < _round; k++)
      math.sin(2 * math.pi * k / _round),
  ]);

  final _positions = Float32List(_room * 2);
  final _texture = Float32List(_room * 2);
  final _colors = Int32List(_room);
  final _indices = Uint16List(_room * 4);

  var _corners = 0;
  var _used = 0;
  var _cx = 0.0;
  var _cy = 0.0;
  var _rgb = 0;

  final _ts = Float64List(8);
  final _as = Float64List(8);

  void begin(Offset center, Color color) {
    _corners = 0;
    _used = 0;
    _cx = center.dx;
    _cy = center.dy;
    paintIn(color);
  }

  void paintIn(Color color) {
    _rgb = color.toARGB32() & 0xFFFFFF;
  }

  ui.Vertices vertices({required bool textured}) {
    assert(_corners <= _room);

    return ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(
        _positions,
        0,
        _corners * 2,
      ),
      textureCoordinates: textured
          ? Float32List.sublistView(
              _texture,
              0,
              _corners * 2,
            )
          : null,
      colors: Int32List.sublistView(
        _colors,
        0,
        _corners,
      ),
      indices: Uint16List.sublistView(
        _indices,
        0,
        _used,
      ),
    );
  }

  void draw(
    Canvas canvas,
    BlendMode blend, {
    required bool textured,
  }) {
    if (_used == 0) return;

    final mesh = vertices(textured: textured);

    paint(
      canvas,
      mesh,
      blend,
      textured: textured,
    );

    mesh.dispose();
  }

  static void paint(
    Canvas canvas,
    ui.Vertices vertices,
    BlendMode blend, {
    required bool textured,
  }) {
    final paint = Paint()..blendMode = blend;

    if (textured) paint.shader = _Atlas.shader;

    canvas.drawVertices(
      vertices,
      textured ? BlendMode.modulate : BlendMode.dst,
      paint,
    );
  }

  int _shade(double alpha) =>
      ((alpha <= 0
                  ? 0
                  : (alpha >= 1
                      ? 255
                      : (alpha * 255 + .5).toInt()))
              << 24) |
          _rgb;

  int _corner(
    double x,
    double y,
    double u,
    double v,
    int color,
  ) {
    final n = _corners++;

    _positions[2 * n] = x;
    _positions[2 * n + 1] = y;
    _texture[2 * n] = u;
    _texture[2 * n + 1] = v;
    _colors[n] = color;

    return n;
  }

  void _quad(int a, int b, int c, int d) {
    final i = _used;

    _indices[i] = a;
    _indices[i + 1] = b;
    _indices[i + 2] = c;
    _indices[i + 3] = b;
    _indices[i + 4] = d;
    _indices[i + 5] = c;

    _used = i + 6;
  }

  void rings(List<(double radius, double alpha)> rings) {
    final first = _corners;

    for (final (radius, alpha) in rings) {
      final color = _shade(alpha);

      for (var k = 0; k < _round; k++) {
        _corner(
          _cx + _cos[k] * radius,
          _cy + _sin[k] * radius,
          _Atlas.whiteU,
          _Atlas.whiteV,
          color,
        );
      }
    }

    for (var ring = 0; ring + 1 < rings.length; ring++) {
      final a = first + ring * _round;

      for (var k = 0; k < _round; k++) {
        final next = (k + 1) % _round;

        _quad(
          a + k,
          a + next,
          a + _round + k,
          a + _round + next,
        );
      }
    }
  }

  void stroke(
    _Soft soft,
    double r, {
    required double angle,
    required double from,
    required double span,
    required double bent,
    required double lead,
    required double opacity,
    required bool curved,
  }) {
    if (span <= .5) return;

    final tightest = .2 * span * span / soft.half;
    final bend = bent.clamp(-tightest, tightest);

    final dx = math.cos(angle);
    final dy = math.sin(angle);

    final ts = _ts;
    final as = _as;

    final speed = span * (1 + lead);
    final start = -soft.cap / speed;
    final soften = 1.5 * soft.sigma / speed;
    final full = math.min(start + soften, curved ? .2 : .5);

    ts[0] = start - soften;
    as[0] = 0;

    ts[1] = start;
    as[1] = .5 * soft.strength(opacity);

    ts[2] = full;

    final rise =
        .5 + .5 * math.min(1.0, (full - start) / soften);

    as[2] = rise *
        soft.strength(
          opacity * (1 - (1 + lead) * full + lead * full * full),
        );

    var n = 3;

    if (curved) {
      for (var t = .4; t < .9; t += .2) {
        ts[n] = t;
        as[n++] = soft.strength(
          opacity * (1 - (1 + lead) * t + lead * t * t),
        );
      }
    }

    ts[n] = 1;
    as[n++] = 0;

    final edge = (r - 1 - from) / speed;
    var first = 0;

    while (first + 2 < n && ts[first + 1] <= edge) {
      first++;
    }

    if (ts[first] < edge) {
      final f = math.min(
        1.0,
        (edge - ts[first]) / (ts[first + 1] - ts[first]),
      );

      as[first] += (as[first + 1] - as[first]) * f;
      ts[first] = edge;
    }

    var before = -1;

    for (var s = first; s < n; s++) {
      final t = ts[s];
      final curve = t > 0;

      final out = from +
          (curve
              ? span * ((1 + lead) * t - lead * t * t)
              : speed * t);

      final side = 2 * bend * (curve ? t * (1 - t) : t);
      final ahead =
          curve ? span * (1 + lead - 2 * lead * t) : speed;
      final aside = 2 * bend * (curve ? 1 - 2 * t : 1);
      final k =
          soft.half / math.sqrt(ahead * ahead + aside * aside);

      final tx = (dx * ahead - dy * aside) * k;
      final ty = (dy * ahead + dx * aside) * k;

      final x = _cx + dx * out - dy * side;
      final y = _cy + dy * out + dx * side;

      final color = _shade(as[s]);

      final a = _corner(
        x - ty,
        y + tx,
        soft.u,
        0,
        color,
      );

      _corner(
        x + ty,
        y - tx,
        soft.u,
        _Atlas.height,
        color,
      );

      if (before >= 0) {
        _quad(before, before + 1, a, a + 1);
      }

      before = a;
    }
  }

  void arc(
    _Soft soft, {
    required double radius,
    required double start,
    required double sweep,
    required double opacity,
    double cap = 0,
  }) {
    final peak = soft.strength(opacity);
    final soften = 1.5 * soft.sigma / radius;
    final from = start - cap / radius;
    final to = start + sweep + cap / radius;

    var before = -1;

    void section(double angle, double alpha) {
      final x = math.cos(angle);
      final y = math.sin(angle);
      final color = _shade(alpha);

      final a = _corner(
        _cx + x * (radius - soft.half),
        _cy + y * (radius - soft.half),
        soft.u,
        0,
        color,
      );

      _corner(
        _cx + x * (radius + soft.half),
        _cy + y * (radius + soft.half),
        soft.u,
        _Atlas.height,
        color,
      );

      if (before >= 0) {
        _quad(before, before + 1, a, a + 1);
      }

      before = a;
    }

    section(from - soften, 0);
    section(from, .5 * peak);

    final inside = to - from - 2 * soften;
    final steps = math.max(
      1,
      (inside / (math.pi / 20)).ceil(),
    );

    for (var s = 0; s <= steps; s++) {
      section(
        from + soften + inside * s / steps,
        peak,
      );
    }

    section(to, .5 * peak);
    section(to + soften, 0);
  }

  void dot(
    double x,
    double y,
    double radius,
    double alpha, {
    required bool fine,
  }) {
    final square = fine ? _Atlas.fineDot : _Atlas.coarseDot;
    final half = radius / .8;
    final color = _shade(alpha);

    final a = _corner(
      x - half,
      y - half,
      square.left,
      square.top,
      color,
    );

    _corner(
      x + half,
      y - half,
      square.right,
      square.top,
      color,
    );

    _corner(
      x - half,
      y + half,
      square.left,
      square.bottom,
      color,
    );

    _corner(
      x + half,
      y + half,
      square.right,
      square.bottom,
      color,
    );

    _quad(a, a + 1, a + 2, a + 3);
  }
}

// ---------------------------------------------------------------------------------------------
// Canvas context

class _Ctx {
  _Ctx(this.p, this.c, this.center, this.f) : r = p.radius;

  final EclipseButtonPainter p;
  final Canvas c;
  final Offset center;
  final EclipseFrame f;
  final double r;

  Color get col => f.logoColor;

  Rect get logoRect => Rect.fromCenter(
        center: center.translate(0, -r * .02),
        width: r,
        height: r,
      );

  double get k => r / 64;

  Offset toPx(Offset logoPoint) =>
      logoRect.topLeft + logoPoint * k;

  void disc() => _Body(center, r, p.dark).paint(c);

  void logo({
    List<_Part>? parts,
    Color? ghost,
    double dx = 0,
  }) {
    if (!p.drawLogo) return;

    c.save();
    c.translate(dx * k, 0);

    _paintLogo(
      c,
      logoRect,
      color: _alpha(_moelGold, p.logoOpacity),
      parts: parts,
      ghost: ghost,
    );

    c.restore();
  }

  void logoSpace(void Function(Canvas c) paint) {
    c.save();
    c.translate(logoRect.left, logoRect.top);
    c.scale(k);
    paint(c);
    c.restore();
  }

  void ring(double radius, Color color, double width) {
    if (color.a <= 0) return;

    c.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  void ripple(
    double since,
    Color color, {
    double duration = 1,
  }) {
    final p = since / duration;

    if (p < 0 || p >= 1) return;

    ring(
      r * (1 + .45 * _easeOut(p)),
      _alpha(color, .6 * (1 - p)),
      3 * (1 - p) + .5,
    );
  }

  void badge(double appear) {
    if (appear <= 0) return;

    final rect = EclipseButtonPainter.errorBadgeRect(center, r);
    final at = rect.center;
    final br = rect.width / 2 * appear;

    c.drawCircle(
      at,
      br + 2.5,
      Paint()..color = Colors.white,
    );

    c.drawCircle(
      at,
      br,
      Paint()..color = col,
    );

    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = br * .22
      ..strokeCap = StrokeCap.round;

    c.drawLine(
      at.translate(0, -br * .45),
      at.translate(0, br * .1),
      stroke,
    );

    c.drawCircle(
      at.translate(0, br * .42),
      br * .12,
      Paint()..color = Colors.white,
    );
  }

  void star(Offset at, double size) {
    if (size <= 0) return;

    final path = Path()
      ..moveTo(at.dx, at.dy - size)
      ..quadraticBezierTo(
        at.dx,
        at.dy,
        at.dx + size,
        at.dy,
      )
      ..quadraticBezierTo(
        at.dx,
        at.dy,
        at.dx,
        at.dy + size,
      )
      ..quadraticBezierTo(
        at.dx,
        at.dy,
        at.dx - size,
        at.dy,
      )
      ..quadraticBezierTo(
        at.dx,
        at.dy,
        at.dx,
        at.dy - size,
      )
      ..close();

    c.drawPath(
      path,
      Paint()..color = col,
    );
  }
}

// ---------------------------------------------------------------------------------------------
// MO.EL VPN logo
//
// The shield outline and the M are drawn in 64 × 64 logo units.
// The M is split into four vertical sections for the animations.

Path _svgPath(String d) {
  final path = Path();

  final tokens = RegExp(r'[MCLVHZ]|-?\d*\.?\d+')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();

  var i = 0;
  var cmd = '';
  var x = 0.0;
  var y = 0.0;

  double n() => double.parse(tokens[i++]);

  while (i < tokens.length) {
    if (RegExp('[A-Z]').hasMatch(tokens[i])) {
      cmd = tokens[i++];
    }

    switch (cmd) {
      case 'M':
        x = n();
        y = n();
        path.moveTo(x, y);
        cmd = 'L';

      case 'L':
        x = n();
        y = n();
        path.lineTo(x, y);

      case 'H':
        x = n();
        path.lineTo(x, y);

      case 'V':
        y = n();
        path.lineTo(x, y);

      case 'C':
        final x1 = n();
        final y1 = n();
        final x2 = n();
        final y2 = n();
        x = n();
        y = n();
        path.cubicTo(x1, y1, x2, y2, x, y);

      case 'Z':
        path.close();
    }
  }

  return path;
}

abstract final class _MoelLogo {
  // Outer shield outline.
  static final shield = _svgPath(
    'M32 4 '
    'L54 12 '
    'L54 29 '
    'C54 43 45 54 32 60 '
    'C19 54 10 43 10 29 '
    'L10 12 '
    'Z',
  );

  // Golden M inside the shield.
  static final all = _svgPath(
    'M18 43 '
    'L18 21 '
    'L24 21 '
    'L32 33 '
    'L40 21 '
    'L46 21 '
    'L46 43 '
    'L40 43 '
    'L40 30 '
    'L32 42 '
    'L24 30 '
    'L24 43 '
    'Z',
  );

  static Path pathOf(int part) => all;

  static Rect clipOf(int part) => switch (part) {
        0 => const Rect.fromLTRB(16, 18, 26, 46),
        1 => const Rect.fromLTRB(26, 18, 32, 46),
        2 => const Rect.fromLTRB(32, 18, 38, 46),
        _ => const Rect.fromLTRB(38, 18, 48, 46),
      };

  static const tops = [21.0, 21.0, 21.0, 21.0];
  static const bottoms = [43.0, 43.0, 43.0, 43.0];

  static const centersX = [
    21.0,
    29.0,
    35.0,
    43.0,
  ];

  static const bar = [0, 1, 2, 3];

  static const rank = [
    0.0,
    1.0,
    2.0,
    3.0,
  ];
}

// ---------------------------------------------------------------------------------------------
// Logo parts

class _Part {
  const _Part({
    this.fill = 1,
    this.opacity = 1,
    this.dy = 0,
    this.scaleY = 1,
  });

  final double fill;
  final double opacity;
  final double dy;
  final double scaleY;
}

List<_Part> _each(_Part Function(int part) style) => [
      for (var i = 0; i < 4; i++) style(i),
    ];

void _paintLogo(
  Canvas c,
  Rect r, {
  required Color color,
  List<_Part>? parts,
  Color? ghost,
}) {
  c.save();
  c.translate(r.left, r.top);
  c.scale(r.width / 64);

  // Draw the shield first, behind the M.
  c.drawPath(
    _MoelLogo.shield,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = ghost ?? color,
  );

  // Draw the four animated M sections.
  for (var i = 0; i < 4; i++) {
    final s = parts?[i] ?? const _Part();

    final top = _MoelLogo.tops[i];
    final bottom = _MoelLogo.bottoms[i];
    final centerX = _MoelLogo.centersX[i];

    c.save();

    c.translate(0, s.dy);

    if (s.scaleY != 1) {
      c.translate(centerX, bottom);
      c.scale(1, s.scaleY);
      c.translate(-centerX, -bottom);
    }

    c.clipRect(
      _MoelLogo.clipOf(i),
      doAntiAlias: false,
    );

    final path = _MoelLogo.pathOf(i);

    if (ghost != null) {
      c.drawPath(
        path,
        Paint()..color = ghost,
      );
    }

    if (s.fill > 0 && s.opacity > 0) {
      if (s.fill < 1) {
        c.clipRect(
          Rect.fromLTRB(
            -2,
            bottom - s.fill * (bottom - top),
            66,
            66,
          ),
        );
      }

      c.drawPath(
        path,
        Paint()..color = _alpha(color, s.opacity),
      );
    }

    c.restore();
  }

  c.restore();
}

// ---------------------------------------------------------------------------------------------
// Easing

double _c01(double x) => x.clamp(0.0, 1.0);

double _easeOut(double x) =>
    Curves.easeOutCubic.transform(_c01(x));

double _easeInOut(double x) =>
    Curves.easeInOutCubic.transform(_c01(x));

double _lerp(double a, double b, double t) =>
    a + (b - a) * t;

double _osc(
  double t,
  double period, [
  double phase = 0,
]) =>
    .5 - .5 * math.cos(2 * math.pi * (t / period + phase));

double _bump(double x) =>
    x <= 0 || x >= 1 ? 0 : math.sin(math.pi * x);

double _soft(double x) =>
    x <= 0 || x >= 1 ? 0 : .5 - .5 * math.cos(2 * math.pi * x);

double _spring(double x) =>
    x <= 0 ? 0 : 1 - math.exp(-6 * x) * math.cos(9 * x);

double _shake(double s) =>
    math.sin(s * 38) * math.exp(-s * 6) * 3;

double _fract(double x) => x - x.floorToDouble();

double _hash(int i, int salt) =>
    _fract(math.sin(i * 12.9898 + salt * 78.233) * 43758.5453);

double _erf(double x) {
  final t = 1 / (1 + .3275911 * x.abs());

  final y = 1 -
      (((((1.061405429 * t - 1.453152027) * t) +
                      1.421413741) *
                  t -
              .284496736) *
          t +
      .254829592) *
          t *
          math.exp(-x * x);

  return x < 0 ? -y : y;
}

Color _alpha(Color c, double a) =>
    c.withValues(alpha: c.a * _c01(a));
