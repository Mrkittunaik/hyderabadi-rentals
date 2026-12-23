import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'ui.dart';

const _blue = Color(0xFF1560F0), _red = Color(0xFFDC1631), _lamp = Color(0xFFFFC043);
double _part(double t, double from, double length, [Curve c = Curves.easeOutCubic]) => c.transform(((t - from) / length).clamp(0.0, 1.0));

/// Hyderabad's skyline for the login page: it rises on opening, then windows blink on and off.
class Skyline extends StatefulWidget {
  const Skyline({super.key, this.height = 170});
  final double height;
  @override
  State<Skyline> createState() => _SkylineState();
}

class _SkylineState extends State<Skyline> with TickerProviderStateMixin {
  late final _rise = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final _life = AnimationController(vsync: this, duration: const Duration(seconds: 12));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _rise.value = 1;
      _life.stop();
    } else {
      if (_rise.isDismissed) _rise.forward();
      if (!_life.isAnimating) _life.repeat();
    }
  }

  @override
  void dispose() {
    _rise.dispose();
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(height: widget.height, width: double.infinity, child: RepaintBoundary(child: CustomPaint(painter: _SkylinePainter(_rise, _life)))),
        ),
      );
}

class _SkylinePainter extends CustomPainter {
  _SkylinePainter(this.rise, this.life) : super(repaint: Listenable.merge([rise, life]));
  final Animation<double> rise, life;

  // Left edge, width and height as parts of the picture.
  static const _towers = [(.0, .1, .42), (.09, .08, .6), (.18, .11, .5), (.71, .1, .56), (.8, .09, .72), (.9, .1, .46)];

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint();
    canvas.drawRect(Offset.zero & s, p..color = _blue);
    // The moon comes up behind the city.
    final up = _part(rise.value, .1, .9);
    canvas.drawCircle(Offset(s.width * .5, s.height * (1.1 - .72 * up)), s.height * .2, p..color = Colors.white);
    // One small cloud drifts across.
    final x = (life.value * 1.4 - .2) * s.width;
    p.color = Colors.white24;
    for (final c in const [(0.0, 11.0), (15.0, 15.0), (32.0, 10.0)]) {
      canvas.drawCircle(Offset(x + c.$1, s.height * .2 + (15 - c.$2) * .4), c.$2, p);
    }
    for (final (i, t) in _towers.indexed) {
      final h = s.height * t.$3 * _part(rise.value, i * .06, .5, Curves.easeOutBack), left = s.width * t.$1, w = s.width * t.$2;
      canvas.drawRect(Rect.fromLTWH(left, s.height - h, w, h + 10), p..color = i.isEven ? const Color(0xFF07142F) : const Color(0xFF0C2352));
      const cols = 3;
      final cell = w / (cols + .6);
      for (var r = 0; (r + 1) * cell * 1.25 < h - 4; r++) {
        for (var c = 0; c < cols; c++) {
          final n = i * 31 + r * 7 + c * 13, on = sin(life.value * 2 * pi * (1 + n % 3) + n) > .1;
          canvas.drawRect(Rect.fromLTWH(left + cell * (.45 + c), s.height - h + 7 + r * cell * 1.25, cell * .55, cell * .7), p..color = on ? _lamp : Colors.white12);
        }
      }
    }
    _charminar(canvas, s, _part(rise.value, .2, .6, Curves.easeOutBack));
  }

  void _charminar(Canvas canvas, Size s, double v) {
    final h = s.height * .74, w = h * .82, k = w / 100;
    canvas.save();
    canvas.translate(s.width / 2 - w / 2, s.height - h * v);
    canvas.scale(k, h / 122);
    final p = Paint()..color = Colors.black;
    for (final x in const [4.0, 84.0]) {
      canvas.drawRect(Rect.fromLTWH(x + 2, 20, 8, 110), p);
      for (final y in const [22.0, 40.0, 62.0]) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 1, y, 14, 4), const Radius.circular(1)), p);
      }
      canvas.drawOval(Rect.fromLTWH(x + 1, 9, 10, 14), p);
      canvas.drawRect(Rect.fromLTWH(x + 5.4, 1, 1.2, 10), p);
    }
    canvas.drawRect(const Rect.fromLTWH(8, 56, 84, 74), p);
    canvas.drawRect(const Rect.fromLTWH(14, 46, 72, 12), p);
    p.color = _lamp;
    for (var i = 0; i < 6; i++) {
      canvas.drawPath(_arch(Rect.fromLTWH(18 + i * 11.2, 48, 7, 8)), p);
    }
    canvas.drawPath(_arch(const Rect.fromLTWH(30, 70, 40, 62)), p);
    canvas.restore();
  }

  static Path _arch(Rect r) => Path()
    ..moveTo(r.left, r.bottom)
    ..lineTo(r.left, r.top + r.height * .42)
    ..quadraticBezierTo(r.left + r.width * .08, r.top + r.height * .14, r.center.dx, r.top)
    ..quadraticBezierTo(r.right - r.width * .08, r.top + r.height * .14, r.right, r.top + r.height * .42)
    ..lineTo(r.right, r.bottom)
    ..close();

  @override
  bool shouldRepaint(_SkylinePainter old) => false;
}

enum Scene { door, house }

/// Full-screen picture that moves while [work] runs, then shows how it ended.
/// Gives true when it worked. On an error it says why and goes back.
Future<bool> showWork(BuildContext context, {required Scene scene, required String doing, required String title, String? text, String failed = 'That didn’t work', required Future<void> Function(ValueNotifier<double> progress) work}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  return await Navigator.of(context, rootNavigator: true).push<bool>(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => _WorkPage(scene, doing, title, text, failed, work),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      )) ??
      false;
}

class _WorkPage extends StatefulWidget {
  const _WorkPage(this.scene, this.doing, this.title, this.text, this.failed, this.work);
  final Scene scene;
  final String doing, title, failed;
  final String? text;
  final Future<void> Function(ValueNotifier<double>) work;
  @override
  State<_WorkPage> createState() => _WorkPageState();
}

class _WorkPageState extends State<_WorkPage> with TickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  /// Follows the real progress smoothly.
  late final _built = AnimationController(vsync: this);
  late final _end = AnimationController(vsync: this, duration: Duration(milliseconds: widget.scene == Scene.door ? 1500 : 2300));
  final _progress = ValueNotifier(0.0);
  String? _error;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _progress.addListener(() => _built.animateTo(_progress.value, duration: const Duration(milliseconds: 700), curve: Curves.easeOut));
    _run();
  }

  Future<void> _run() async {
    // Long enough to see what is happening, even on fast internet.
    final least = Future<void>.delayed(Duration(milliseconds: widget.scene == Scene.door ? 900 : 1500));
    try {
      await widget.work(_progress);
      await least;
    } catch (e) {
      await least;
      _error = e is ApiError ? e.message : 'Something went wrong. Try again.';
    }
    if (!mounted) return;
    setState(() => _done = true);
    _error == null ? HapticFeedback.mediumImpact() : HapticFeedback.heavyImpact();
    if (_error == null) _built.animateTo(1, duration: const Duration(milliseconds: 300));
    if (MediaQuery.disableAnimationsOf(context)) _end.value = 1;
    await _end.forward().orCancel.catchError((_) {});
    if (_error == null) await Future<void>.delayed(const Duration(milliseconds: 500));
    if (mounted && _error == null) Navigator.pop(context, true);
  }

  @override
  void dispose() {
    _loop.dispose();
    _built.dispose();
    _end.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, bad = _error != null;
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(children: [
                    ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: CustomPaint(size: const Size(300, 260), painter: widget.scene == Scene.door ? _DoorPainter(_loop, _end, _done, bad, c) : _HousePainter(_loop, _built, _end, _done, bad, c)),
                      ),
                    ),
                    gap24,
                    Semantics(
                      liveRegion: true,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        child: T.h1(!_done ? widget.doing : bad ? widget.failed : widget.title, key: ValueKey('$_done$bad'), align: TextAlign.center, color: _done ? (bad ? c.bad : c.ok) : null),
                      ),
                    ),
                    gap4,
                    Sub(_done ? _error ?? widget.text ?? ' ' : ' ', size: 14, align: TextAlign.center),
                  ]),
                ),
              ),
            ),
            if (_done && bad) BottomBar(child: Btn('Go back', () => Navigator.pop(context, false))),
          ]),
        ),
      ),
    );
  }
}

/// A key turns in the lock; the door opens to a lit room, or stays shut and shakes.
class _DoorPainter extends CustomPainter {
  _DoorPainter(this.loop, this.end, this.done, this.bad, this.c) : super(repaint: Listenable.merge([loop, end]));
  final Animation<double> loop, end;
  final bool done, bad;
  final Palette c;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint(), open = done && !bad ? _part(end.value, .15, .6, Curves.easeInOutCubic) : 0.0;
    if (done && bad) canvas.translate(sin(end.value * pi * 9) * 9 * (1 - end.value), 0);
    const frame = Rect.fromLTWH(86, 18, 128, 218);
    // Light spills out over the floor.
    if (open > 0) {
      canvas.drawPath(
          Path()
            ..moveTo(96, 234)
            ..lineTo(204, 234)
            ..lineTo(204 + 66 * open, 258)
            ..lineTo(96 - 66 * open, 258)
            ..close(),
          p..color = _lamp.withValues(alpha: .4 * open));
    }
    canvas.drawRRect(RRect.fromRectAndRadius(frame, const Radius.circular(8)), p..color = c.ink);
    const hole = Rect.fromLTWH(96, 28, 108, 206);
    canvas.drawRect(hole, p..color = Color.lerp(const Color(0xFF3A2A08), _lamp, open)!);
    if (open > .2) {
      // A sofa and a picture wait inside.
      p.color = Colors.black.withValues(alpha: ((open - .2) / .8).clamp(0, 1));
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(118, 186, 64, 26), const Radius.circular(7)), p);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(126, 170, 48, 24), const Radius.circular(7)), p);
      canvas.drawRect(const Rect.fromLTWH(136, 92, 28, 34), p);
    }
    // The door swings on its left side.
    final w = 108 * (1 - .8 * open), lean = 15 * open;
    final door = Path()
      ..moveTo(96, 28)
      ..lineTo(96 + w, 28 - lean)
      ..lineTo(96 + w, 234 + lean)
      ..lineTo(96, 234)
      ..close();
    canvas.drawPath(door, p..color = done && bad ? c.bad : _red);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.black26;
    for (final y in const [44.0, 142.0]) {
      canvas.drawRect(Rect.fromLTWH(96 + w * .16, y, w * .66, 76), p);
    }
    p.style = PaintingStyle.fill;
    final lock = Offset(96 + w * .88, 132);
    canvas.drawOval(Rect.fromCenter(center: lock, width: 13 * (1 - .7 * open), height: 13), p..color = _lamp);
    if (open < .15) {
      // The key goes in and turns while the server is checking.
      final t = loop.value, inn = done ? 1.0 : _part(t, 0, .25, Curves.easeInOut) * (1 - _part(t, .85, .15, Curves.easeIn));
      final turn = done && !bad ? pi / 2 : sin(_part(t, .3, .5, Curves.linear) * pi * 2) * .7 * inn;
      canvas.save();
      canvas.translate(lock.dx + 34 * (1 - inn), lock.dy);
      canvas.scale(1, cos(turn).abs().clamp(.25, 1));
      p.color = c.ink == Colors.black ? const Color(0xFF8A5600) : Colors.white;
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(2, -2.5, 34, 5), const Radius.circular(2)), p);
      canvas.drawRect(const Rect.fromLTWH(5, 1, 4, 8), p);
      canvas.drawRect(const Rect.fromLTWH(12, 1, 4, 6), p);
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5;
      canvas.drawCircle(const Offset(45, 0), 10, p);
      p.style = PaintingStyle.fill;
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_DoorPainter old) => old.done != done || old.c != c;
}

/// Bricks go up as photos are sent. Then the roof lands, lights come on, a pin drops and confetti flies.
class _HousePainter extends CustomPainter {
  _HousePainter(this.loop, this.built, this.end, this.done, this.bad, this.c) : super(repaint: Listenable.merge([loop, built, end]));
  final Animation<double> loop, built, end;
  final bool done, bad;
  final Palette c;
  static const _wall = Rect.fromLTWH(72, 128, 156, 104), _rows = 8, _cols = 6;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint(), e = done && !bad ? end.value : 0.0;
    if (done && bad) canvas.translate(sin(end.value * pi * 9) * 7 * (1 - end.value), 0);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(20, 232, 260, 5), const Radius.circular(3)), p..color = c.line);

    final total = _rows * _cols, up = (built.value * .92 + .08) * total;
    canvas.save();
    canvas.clipRect(_wall);
    for (var i = 0; i < total; i++) {
      final v = _part(up - i, 0, 1.6, Curves.easeOutBack);
      if (v <= 0) break;
      final r = i ~/ _cols, k = i % _cols, bw = _wall.width / _cols, bh = _wall.height / _rows, shift = r.isOdd ? -bw / 2 : 0.0;
      p.color = (bad && done ? c.sub : _blue).withValues(alpha: (r + k).isEven ? 1 : .86);
      for (final x in [k * bw + shift, if (r.isOdd && k == _cols - 1) k * bw + bw / 2]) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(_wall.left + x + 1, _wall.bottom - (r + 1) * bh + 1 - (1 - v) * 34, bw - 2, bh - 2), const Radius.circular(2)), p);
      }
    }
    canvas.restore();

    if (e == 0 && !(done && bad)) _crane(canvas, p);
    if (e > 0) {
      final roof = _part(e, 0, .28, Curves.bounceOut), y = 128 - 150 * (1 - roof);
      canvas.drawPath(
          Path()
            ..moveTo(52, y + 4)
            ..lineTo(150, y - 66)
            ..lineTo(248, y + 4)
            ..close(),
          p..color = _red);
      for (final (i, x) in const [90.0, 176.0].indexed) {
        final on = _part(e, .3 + i * .08, .1);
        canvas.drawRect(Rect.fromLTWH(x, 150, 34, 32), p..color = Color.lerp(Colors.white, _lamp, on)!);
        canvas.drawRect(Rect.fromLTWH(x + 16, 150, 2, 32), p..color = Colors.black26);
        canvas.drawRect(Rect.fromLTWH(x, 165, 34, 2), p);
      }
      final d = _part(e, .26, .14);
      canvas.drawRect(Rect.fromLTWH(136, 232 - 52 * d, 28, 52 * d), p..color = Colors.black);
      canvas.drawCircle(const Offset(158, 207), 2.4 * d, p..color = _lamp);
      _pin(canvas, p, _part(e, .46, .26, Curves.bounceOut));
      _confetti(canvas, p, ((e - .5) / .5).clamp(0, 1));
    }
  }

  void _crane(Canvas canvas, Paint p) {
    p.color = c.ink;
    canvas.drawRect(const Rect.fromLTWH(256, 40, 5, 192), p);
    canvas.drawRect(const Rect.fromLTWH(84, 40, 184, 5), p);
    canvas.drawRect(const Rect.fromLTWH(262, 45, 14, 14), p);
    // The hook runs along the arm and swings a little.
    final x = 160 + 60 * cos(loop.value * 2 * pi), sway = sin(loop.value * 4 * pi) * 5, y = 82.0;
    p.strokeWidth = 1.6;
    canvas.drawLine(Offset(x, 45), Offset(x + sway, y), p);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x + sway, y + 6), width: 26, height: 12), const Radius.circular(2)), p..color = _red);
  }

  void _pin(Canvas canvas, Paint p, double v) {
    if (v <= 0) return;
    final y = 46 - 90 * (1 - v);
    p.color = c.ok;
    canvas.drawPath(
        Path()
          ..moveTo(150, y + 16)
          ..lineTo(134, y - 8)
          ..lineTo(166, y - 8)
          ..close(),
        p);
    canvas.drawCircle(Offset(150, y - 15), 18, p);
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = c.bg;
    canvas.drawPath(Path()..moveTo(142, y - 15)..lineTo(148, y - 9)..lineTo(159, y - 21), p);
    p
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.butt;
  }

  void _confetti(Canvas canvas, Paint p, double v) {
    if (v <= 0 || v >= 1) return;
    for (var i = 0; i < 34; i++) {
      final a = -pi * (.1 + .8 * ((i * 37) % 34) / 34), f = 70 + (i * 53) % 90, x = 150 + cos(a) * f * v * 1.3, y = 70 + sin(a) * f * v * 1.2 + 190 * v * v;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(i + v * 9);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 8, height: 5), p..color = const [_blue, _red, _lamp, Color(0xFF0B7F3F)][i % 4].withValues(alpha: 1 - v * v));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_HousePainter old) => old.done != done || old.c != c;
}

/// The building in the posting form: its lift stops at the chosen floor, the number
/// flips on the door, and free beds light up.
class DoorPlate extends StatelessWidget {
  const DoorPlate({super.key, required this.unit, required this.floor, required this.floors, this.beds, this.building = ''});
  final String unit, building;
  final int floor, floors;

  /// Null where beds are not counted.
  final int? beds;

  @override
  Widget build(BuildContext context) {
    final c = context.c, still = MediaQuery.disableAnimationsOf(context), n = max(max(floors, floor), 3);
    return ExcludeSemantics(
      child: Container(
        height: 190,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        decoration: BoxDecoration(color: _blue, borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: TweenAnimationBuilder(
              tween: Tween(begin: 0.0, end: floor.toDouble()),
              duration: still ? Duration.zero : const Duration(milliseconds: 650),
              curve: Curves.easeInOutCubic,
              builder: (_, at, _) => TweenAnimationBuilder(
                tween: Tween(begin: 1.0, end: n + 1.0),
                duration: still ? Duration.zero : const Duration(milliseconds: 500),
                curve: Curves.easeOutBack,
                builder: (_, count, _) => CustomPaint(size: Size.infinite, painter: _TowerPainter(at, count, n + 1)),
              ),
            ),
          ),
          gap12,
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text(building.isEmpty ? ' ' : building, maxLines: 1, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white))),
              if (beds != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < 4; i++)
                      AnimatedContainer(
                        duration: Duration(milliseconds: still ? 0 : 260 + i * 70),
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: i < beds! ? _lamp : Colors.white12, borderRadius: BorderRadius.circular(6)),
                        child: Icon(Icons.bed_rounded, size: 15, color: i < beds! ? Colors.black : Colors.white54),
                      ),
                    if (beds! > 4) Padding(padding: const EdgeInsets.only(left: 3), child: Text('+${beds! - 4}', textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white))),
                  ]),
                )
              else
                gap8,
              Container(
                width: 92,
                height: beds == null ? 126 : 100,
                alignment: const Alignment(0, -.55),
                decoration: const BoxDecoration(color: _red, borderRadius: BorderRadius.vertical(top: Radius.circular(6)), border: Border(left: BorderSide(color: Colors.black, width: 5), right: BorderSide(color: Colors.black, width: 5), top: BorderSide(color: Colors.black, width: 5))),
                child: Stack(alignment: Alignment.center, children: [
                  AnimatedSwitcher(
                    duration: Duration(milliseconds: still ? 0 : 420),
                    // The plate turns over like a flip board.
                    transitionBuilder: (child, a) => AnimatedBuilder(animation: a, builder: (_, w) => Transform(alignment: Alignment.center, transform: Matrix4.identity()..setEntry(3, 2, .004)..rotateX((1 - a.value) * pi / 2), child: w), child: child),
                    child: Container(
                      key: ValueKey(unit),
                      width: 64,
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                      child: FittedBox(child: Text(unit.isEmpty ? '?' : unit, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 19, height: 1.1, fontWeight: FontWeight.w700, color: Colors.black))),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    ).withInk(c);
  }
}

extension on Widget {
  Widget withInk(Palette c) => DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: c.line)), child: this);
}

class _TowerPainter extends CustomPainter {
  const _TowerPainter(this.at, this.count, this.total);

  /// Where the lift is, how many storeys have risen, and how many there will be.
  final double at, count;
  final int total;

  @override
  void paint(Canvas canvas, Size s) {
    // Tall buildings show the storeys around the lift.
    const most = 8;
    final shown = min(count, most.toDouble()), low = total <= most ? 0.0 : (at - most / 2).clamp(0.0, (total - most).toDouble()), h = min(26.0, (s.height - 14) / min(total, most)), w = min(s.width, 120.0), x = (s.width - w) / 2;
    final p = Paint()..color = Colors.black;
    canvas.drawRect(Rect.fromLTWH(x, s.height - shown * h - 8, w, shown * h + 8), p);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(x, s.height - shown * h - 2, w, shown * h + 2));
    for (var f = low.floor(); f < min(total, low.floor() + most + 1); f++) {
      final y = s.height - (f - low + 1) * h, near = (1 - (at - f).abs()).clamp(0.0, 1.0);
      if (near > 0) canvas.drawRect(Rect.fromLTWH(x + 4, y + 1, w - 8, h - 2), p..color = _lamp.withValues(alpha: .25 * near));
      for (var i = 0; i < 3; i++) {
        canvas.drawRect(Rect.fromLTWH(x + 28 + i * (w - 34) / 3, y + h * .22, (w - 34) / 3 - 6, h * .56), p..color = Color.lerp(Colors.white24, _lamp, near)!);
      }
    }
    // The lift.
    canvas.drawRect(Rect.fromLTWH(x + 6, 0, 14, s.height), p..color = const Color(0xFF262626));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 6, s.height - (at - low + 1) * h + 2, 14, h - 4), const Radius.circular(2)), p..color = _red);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TowerPainter o) => o.at != at || o.count != count || o.total != total;
}
