import 'dart:math';
import 'dart:ui' as ui;
import 'dart:ui' show PathMetric, Tangent;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'store.dart';
import 'ui.dart';

/// Santa flies in when the app opens and waits at the side as a small button.
/// A tap sends him on another flight to the other side. Hold him and drop him on the cross to send him away.
/// Nothing here takes touches while he flies, so the app can be used all the time.
class SantaLayer extends StatefulWidget {
  const SantaLayer({super.key});
  @override
  State<SantaLayer> createState() => SantaLayerState();
}

/// The flights, in the order they come. The first is only for opening the app.
enum Flight { arrive, gifts, toss, roll, hello }

class SantaLayerState extends State<SantaLayer> with SingleTickerProviderStateMixin {
  static const bubble = 58.0;
  late final _ctl = AnimationController(vsync: this)..addStatusListener(_landed);
  Flight _act = Flight.arrive;
  bool _flying = false, _right = true;

  /// Height of the button, as a part of the screen.
  double _y = .7;
  Offset? _drag;
  bool _overCross = false, _on = false;

  Flight get act => _act;
  bool get flying => _flying;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = context.store.santa;
    if (on == _on) return;
    _on = on;
    if (on) {
      _right = false;
      // Starts once his pictures are ready.
      SantaArt.load().then((_) {
        if (mounted && _on && !_flying) setState(() => _fly(Flight.arrive));
      }, onError: (_) {});
    } else {
      _ctl.stop();
      _flying = false;
      _drag = null;
    }
  }

  void _fly(Flight f) {
    _act = f;
    if (MediaQuery.disableAnimationsOf(context)) {
      _right = !_right;
      return;
    }
    _flying = true;
    _ctl.duration = Duration(milliseconds: f == Flight.arrive ? 4600 : 6200);
    _ctl.forward(from: 0);
  }

  void _landed(AnimationStatus s) {
    if (s != AnimationStatus.completed || !mounted) return;
    setState(() {
      _flying = false;
      _right = !_right;
      _y = _act == Flight.arrive ? .74 : .62;
    });
  }

  void _tap() {
    HapticFeedback.lightImpact();
    setState(() => _fly(Flight.values[_act.index % (Flight.values.length - 1) + 1]));
  }

  void _drop(Size s) {
    final d = _drag;
    setState(() {
      _drag = null;
      if (d != null) {
        _right = d.dx > s.width / 2;
        _y = (d.dy / s.height).clamp(.12, .9);
      }
    });
    if (!_overCross) return;
    _overCross = false;
    context.read.setSanta(false);
    toast(context, 'Santa has gone. Call him back in Account.');
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = SantaArt.ready;
    if (!context.store.santa || art == null) return const SizedBox();
    return LayoutBuilder(builder: (context, box) {
      final s = box.biggest;
      if (_flying) {
        return IgnorePointer(child: RepaintBoundary(child: CustomPaint(size: s, painter: _FlightPainter(_ctl, _act, art, from: Offset(_right ? s.width - 36 : 36, _y * s.height), right: _right))));
      }
      final cross = Offset(s.width / 2, s.height - 62), at = _drag ?? Offset(_right ? s.width - 36 : 36, _y * s.height);
      return Stack(children: [
        if (_drag != null)
          Positioned(
            left: cross.dx - 34,
            top: cross.dy - 34,
            child: AnimatedScale(
              scale: _overCross ? 1.25 : 1,
              duration: const Duration(milliseconds: 160),
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(color: _overCross ? Palette.light.bad : const Color(0xE6202020), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                child: const Icon(Icons.close_rounded, color: Colors.white, size: 32),
              ),
            ),
          ),
        Positioned(
          left: at.dx - bubble / 2,
          top: at.dy - bubble / 2,
          child: Semantics(
            button: true,
            label: 'Santa. Tap to fly, hold and drag to the cross to remove',
            onDismiss: () => context.read.setSanta(false),
            child: GestureDetector(
              onTap: _tap,
              onLongPressStart: (_) {
                HapticFeedback.mediumImpact();
                setState(() => _drag = at);
              },
              onLongPressMoveUpdate: (d) {
                final p = (context.findRenderObject()! as RenderBox).globalToLocal(d.globalPosition), over = (p - cross).distance < 62;
                if (over && !_overCross) HapticFeedback.selectionClick();
                setState(() {
                  _drag = p;
                  _overCross = over;
                });
              },
              onLongPressEnd: (_) => _drop(s),
              onLongPressCancel: () => setState(() => _drag = null),
              child: const SizedBox.square(dimension: bubble, child: SantaFace()),
            ),
          ),
        ),
      ]);
    });
  }
}

const _gold = Color(0xFFFFC043), _snow = Color(0xFFFFFFFF);

/// Santa's face in a round button.
class SantaFace extends StatelessWidget {
  const SantaFace({super.key});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFFFF1D0),
          border: Border.all(color: const Color(0xFFDC1631), width: 2.4),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 7, offset: Offset(0, 2))],
        ),
        child: ClipOval(child: Transform.scale(scale: 1.16, alignment: const Alignment(.1, -.6), child: Image.asset('assets/santa/face.webp', fit: BoxFit.cover, cacheWidth: 200, excludeFromSemantics: true, filterQuality: FilterQuality.medium))),
      );
}

/// The rendered pictures: the team at a gallop in 14 steps, and three gifts. Loaded only when Santa is on.
class SantaArt {
  SantaArt._(this.team, this.gifts);
  final ui.Image team, gifts;
  static const steps = 14, columns = 2, w = 560.0, h = 237.0, gift = 110.0;
  static SantaArt? ready;
  static Future<void>? _loading;
  static Future<void> load() => _loading ??= () async {
        Future<ui.Image> one(String n) async => (await (await ui.instantiateImageCodec((await rootBundle.load('assets/santa/$n.webp')).buffer.asUint8List())).getNextFrame()).image;
        ready = SantaArt._(await one('team'), await one('gifts'));
      }();
}

Path _star(Offset c, double r) {
  final p = Path();
  for (var i = 0; i < 8; i++) {
    final a = i * pi / 4 - pi / 2, d = i.isEven ? r : r * .36;
    i == 0 ? p.moveTo(c.dx + cos(a) * d, c.dy + sin(a) * d) : p.lineTo(c.dx + cos(a) * d, c.dy + sin(a) * d);
  }
  return p..close();
}

class _FlightPainter extends CustomPainter {
  _FlightPainter(this.t, this.act, this.art, {required this.from, required this.right}) : super(repaint: t);
  final Animation<double> t;
  final Flight act;
  final SantaArt art;

  /// Where he sets off, and whether that is on the right side.
  final Offset from;
  final bool right;
  Size? _for;
  late PathMetric _way;
  double get _dir => right ? -1 : 1;

  /// Up the side, along the top edge, and down to the button on the other side. The middle stays free.
  void _plan(Size s) {
    if (_for == s) return;
    _for = s;
    final w = s.width, h = s.height;
    double x(double part) => right ? w * (1 - part) : w * part;
    final end = Offset(x(1) - 36 * _dir, h * (act == Flight.arrive ? .74 : .62)), p = Path();
    act == Flight.arrive ? p.moveTo(x(-.45), h * .2) : (p..moveTo(from.dx, from.dy)..cubicTo(x(-.35), h * .4, x(-.5), h * .16, x(-.05), h * .15));
    switch (act) {
      case Flight.arrive:
        p.cubicTo(x(.1), h * .13, x(.45), h * .12, x(.74), h * .19);
      case Flight.gifts:
        p.cubicTo(x(.3), h * .15, x(.55), h * .13, x(.78), h * .16);
      case Flight.toss:
        p
          ..cubicTo(x(.15), h * .1, x(.25), h * .24, x(.42), h * .2)
          ..cubicTo(x(.56), h * .16, x(.62), h * .1, x(.8), h * .17);
      case Flight.roll:
        p.cubicTo(x(.3), h * .17, x(.6), h * .17, x(.8), h * .17);
      case Flight.hello:
        p.cubicTo(x(.25), h * .14, x(.6), h * .14, x(.8), h * .16);
    }
    p.cubicTo(x(1.02), h * .23, x(1.08), h * .42, end.dx, end.dy);
    _way = p.computeMetrics().first;
  }

  Tangent _at(double v) => _way.getTangentForOffset(_way.length * Curves.easeInOutSine.transform(v.clamp(0, 1)))!;

  /// Small at the button, full size along the top.
  double _size(double v) {
    final up = act == Flight.arrive ? 1.0 : Curves.easeOut.transform((v / .2).clamp(0, 1)), down = Curves.easeInOut.transform(((1 - v) / .2).clamp(0, 1));
    return .16 + .84 * min(up, down);
  }

  double _roll(double v) => act == Flight.roll ? Curves.easeInOut.transform(((v - .4) / .24).clamp(0, 1)) : 0;

  @override
  void paint(Canvas canvas, Size s) {
    _plan(s);
    final v = t.value, p = Paint(), k = min(s.width / 392, 1.3);
    if (act != Flight.arrive) _sky(canvas, p, s, v, k);
    _dust(canvas, p, v, k);
    switch (act) {
      case Flight.gifts:
        _parachutes(canvas, p, s, v, k);
      case Flight.toss:
        _toss(canvas, p, s, v, k);
      case Flight.roll:
        _snowfall(canvas, p, s, v, k);
      case Flight.hello:
        _hello(canvas, s, v, k);
      case Flight.arrive:
        break;
    }
    final at = _at(v), w = min(s.width * .7, 340.0) * _size(v), h = w * SantaArt.h / SantaArt.w, roll = _roll(v), step = (v * (act == Flight.arrive ? 7 : 9.5) * SantaArt.steps).floor() % SantaArt.steps;
    canvas.save();
    // The roll is a small loop up against the edge.
    canvas.translate(at.position.dx, at.position.dy - (1 - cos(roll * 2 * pi)) * s.height * .035);
    // The pictures look right, so on the way left they are mirrored.
    canvas.scale(_dir, 1);
    final slope = atan2(at.vector.dy, at.vector.dx * _dir);
    canvas.rotate(slope.clamp(-.42, .5) - roll * 2 * pi);
    canvas.drawImageRect(art.team, Rect.fromLTWH(step % SantaArt.columns * SantaArt.w, step ~/ SantaArt.columns * SantaArt.h, SantaArt.w, SantaArt.h), Rect.fromCenter(center: Offset.zero, width: w, height: h), Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  /// Night at the top of the screen, fading out before the middle.
  void _sky(Canvas canvas, Paint p, Size s, double v, double k) {
    final on = min(1.0, min(v / .14, (1 - v) / .16)).clamp(0.0, 1.0), h = s.height * .5;
    canvas.drawRect(Rect.fromLTWH(0, 0, s.width, h), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0xFF1C0F1F).withValues(alpha: .86 * on), const Color(0xFF1C0F1F).withValues(alpha: .62 * on), const Color(0x001C0F1F)], stops: const [0, .5, 1]).createShader(Rect.fromLTWH(0, 0, s.width, h)));
    for (var i = 0; i < 38; i++) {
      final deep = 1 + i % 3, x = ((i * 73 % 101) / 101 - _dir * v * .4 * deep) % 1 * s.width, y = (i * 41 % 97) / 97 * h * .78, b = .45 + .55 * sin(v * 26 + i * 2.1).abs();
      p.color = (i % 5 == 0 ? _gold : _snow).withValues(alpha: on * b * (1 - y / h));
      canvas.drawPath(_star(Offset(x, y), (1.4 + deep * 1.2) * k), p);
    }
  }

  /// Gold dust behind the sleigh.
  void _dust(Canvas canvas, Paint p, double v, double k) {
    for (var i = 1; i < 40; i++) {
      final back = v - .012 - i * .0055;
      if (back <= 0) break;
      final at = _at(back), fade = 1 - i / 40, size = _size(back), tail = at.position - Offset(at.vector.dx, at.vector.dy) * 110 * k * size;
      p.color = [_gold, _snow, const Color(0xFFFFE3A0)][i % 3].withValues(alpha: fade * .85);
      canvas.drawPath(_star(tail + Offset(sin(i * 5.3) * 16, 14 + cos(i * 3.7) * 12 + i * .8) * k * size, (1.4 + fade * 4) * k), p);
    }
  }

  void _gift(Canvas canvas, int n, Offset at, double side, double turn, [double alpha = 1]) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(turn);
    canvas.drawImageRect(art.gifts, Rect.fromLTWH(n % 3 * SantaArt.gift, 0, SantaArt.gift, SantaArt.gift), Rect.fromCenter(center: Offset.zero, width: side, height: side), Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, alpha));
    canvas.restore();
  }

  /// Gifts float down under small parachutes.
  void _parachutes(Canvas canvas, Paint p, Size s, double v, double k) {
    for (var i = 0; i < 7; i++) {
      final from = .24 + i * .06, life = (v - from) / .46;
      if (life <= 0 || life >= 1) continue;
      final open = Curves.easeOutBack.transform((life / .16).clamp(0, 1)), a = min(1.0, (1 - life) * 5), swing = sin(life * 9 + i) * .2;
      final at = _at(from).position + Offset(-_dir * 60 * k + sin(life * 6 + i) * 18, 26 * k + life * s.height * (.52 + i % 3 * .1));
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(swing);
      canvas.scale(k);
      final cloth = [const Color(0xFFDC1631), const Color(0xFF14713A), const Color(0xFFD98B12)][(i + 1) % 3];
      final dome = Rect.fromCenter(center: const Offset(0, -40), width: 62 * open, height: 50 * open);
      canvas.drawArc(dome, pi, pi, true, p..color = cloth.withValues(alpha: a));
      canvas.drawArc(dome, pi * 1.08, pi * .24, true, p..color = Colors.white.withValues(alpha: .3 * a));
      canvas.drawArc(Rect.fromCenter(center: const Offset(0, -40), width: 24 * open, height: 50 * open), pi, pi, true, p..color = Colors.white.withValues(alpha: .85 * a));
      p
        ..color = const Color(0xFFEFE6D6).withValues(alpha: a)
        ..strokeWidth = 1;
      for (final x in [-31.0, -12.0, 12.0, 31.0]) {
        canvas.drawLine(Offset(x * open, -40), Offset(x * .3, -12), p);
      }
      _gift(canvas, i, Offset.zero, 34, 0, a);
      canvas.restore();
    }
  }

  /// He throws gifts in wide curves; each bursts into stars.
  void _toss(Canvas canvas, Paint p, Size s, double v, double k) {
    for (var i = 0; i < 9; i++) {
      final from = .22 + i * .052, life = (v - from) / .3;
      if (life <= 0 || life >= 1) continue;
      final start = _at(from).position + Offset(-_dir * 55 * k, 0), side = (i.isEven ? 1 : -1) * (30 + i * 23 % 60) * k;
      Offset fall(double u) => start + Offset(side * u, -60 * k * sin(u * pi * .5) * (1 - u) + s.height * (.2 + i % 4 * .07) * u * u);
      if (life < .6) {
        final u = life / .6;
        _gift(canvas, i, fall(u), (26 + 14 * u) * k, u * 7 * (i.isEven ? 1 : -1));
      } else {
        final u = (life - .6) / .4, out = Curves.easeOutCubic.transform(u) * 58 * k, c = fall(1);
        for (var j = 0; j < 14; j++) {
          final a = j * 2 * pi / 14 + i, r = out * (j.isEven ? 1 : .6);
          canvas.drawPath(_star(c + Offset(cos(a) * r, sin(a) * r + u * u * 16), (1 - u) * 6 * k + .5), p..color = [_gold, const Color(0xFFDC1631), const Color(0xFF2FA35A)][(i + j) % 3].withValues(alpha: 1 - u * u));
        }
      }
    }
  }

  /// Snow shaken loose from the top edge.
  void _snowfall(Canvas canvas, Paint p, Size s, double v, double k) {
    final on = min((v - .1) / .12, (.96 - v) / .16).clamp(0.0, 1.0);
    if (on <= 0) return;
    for (var i = 0; i < 90; i++) {
      final fall = (v * (1.1 + i % 5 * .22) + i / 90) % 1, r = (1.4 + i % 5 * .8) * k, at = Offset((i * 59 % 101) / 101 * s.width + sin(fall * 9 + i) * 12, fall * s.height * .82);
      canvas.drawCircle(at, r + .8, p..color = const Color(0x22405060).withValues(alpha: .13 * on * (1 - fall)));
      canvas.drawCircle(at, r, p..color = _snow.withValues(alpha: on * (1 - fall * fall)));
    }
  }

  void _hello(Canvas canvas, Size s, double v, double k) {
    final on = min((v - .3) / .12, (.86 - v) / .1).clamp(0.0, 1.0);
    if (on <= 0) return;
    final up = Curves.easeOutBack.transform(on);
    for (final (text, size, y, c) in [('Merry Christmas', 34.0, .275, _gold), ('from Hyderabadi Rentals', 14.0, .32, _snow)]) {
      final w = TextPainter(text: TextSpan(text: text, style: TextStyle(fontFamily: 'Hanken', fontSize: size * k, fontWeight: FontWeight.w700, color: c.withValues(alpha: on), shadows: [Shadow(color: Colors.black.withValues(alpha: .7 * on), blurRadius: 10)])), textDirection: TextDirection.ltr)..layout();
      canvas.save();
      canvas.translate(s.width / 2, s.height * y);
      canvas.scale(.6 + .4 * up);
      w.paint(canvas, Offset(-w.width / 2, -w.height / 2));
      canvas.restore();
      w.dispose();
    }
  }

  @override
  bool shouldRepaint(_FlightPainter old) => old.act != act || old.from != from || old.right != right;
}
