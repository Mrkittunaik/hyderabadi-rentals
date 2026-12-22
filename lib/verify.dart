import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ui.dart';

/// How a check ended: approved (green), rejected (red) or sent and waiting (amber).
enum Outcome { ok, bad, wait }

/// Full-screen check. A camera lens focuses while its lights run round, then fills with the
/// outcome's colour and a tick, cross or clock. With [digits], a beam first scans the OTP boxes,
/// which slide together to become the lens. Returns false only for [second].
Future<bool> showResult(
  BuildContext context, {
  required String checking,
  required String title,
  Outcome outcome = Outcome.ok,
  String? text,
  String digits = '',
  Widget? extra,

  /// Leave out to close by itself.
  String? button,
  String? second,

  /// Runs at the moment the outcome shows.
  VoidCallback? onResult,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final r = await Navigator.of(context, rootNavigator: true).push<bool>(PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => _ResultPage(checking: checking, title: title, outcome: outcome, text: text, digits: digits, extra: extra, button: button, second: second, onResult: onResult),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
  ));
  return r ?? true;
}

class _ResultPage extends StatefulWidget {
  const _ResultPage({required this.checking, required this.title, required this.outcome, this.text, required this.digits, this.extra, this.button, this.second, this.onResult});
  final String checking, title, digits;
  final Outcome outcome;
  final String? text, button, second;
  final Widget? extra;
  final VoidCallback? onResult;
  @override
  State<_ResultPage> createState() => _ResultPageState();
}

class _ResultPageState extends State<_ResultPage> with SingleTickerProviderStateMixin {
  late final double _merge = widget.digits.isEmpty ? 1.5 : 2.9;

  /// Seconds in total. A page without a button stays a moment so it can be read.
  late final double _total = _merge + (widget.button == null ? 2.1 : 1.3);
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: (_total * 1000).round()));
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_shown && _c.value * _total >= _merge + .25) _reveal();
    });
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && widget.button == null && mounted) Navigator.pop(context, true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_c.isDismissed) return;
    // Without animations the finished picture shows at once and is held just as long.
    _c.forward(from: MediaQuery.disableAnimationsOf(context) ? (_merge + .9) / _total : 0);
  }

  void _reveal() {
    _shown = true;
    widget.outcome == Outcome.bad ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact();
    widget.onResult?.call();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final tone = switch (widget.outcome) { Outcome.ok => c.ok, Outcome.bad => c.bad, Outcome.wait => c.wait };
    Widget later(Widget child) => IgnorePointer(ignoring: !_shown, child: AnimatedOpacity(opacity: _shown ? 1 : 0, duration: const Duration(milliseconds: 380), child: ExcludeSemantics(excluding: !_shown, child: child)));
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  child: Column(children: [
                    ExcludeSemantics(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: CustomPaint(
                          size: const Size(300, 190),
                          painter: _LensPainter(_c, _total, _merge, widget.digits, widget.outcome, tone, c, Theme.of(context).brightness == Brightness.dark),
                        ),
                      ),
                    ),
                    gap8,
                    Semantics(
                      liveRegion: true,
                      header: true,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        child: T.h1(_shown ? widget.title : widget.checking, key: ValueKey(_shown), align: TextAlign.center, color: _shown && widget.outcome != Outcome.wait ? tone : null),
                      ),
                    ),
                    gap4,
                    later(Sub(widget.text ?? ' ', size: 14, align: TextAlign.center)),
                    if (widget.extra != null) ...[gap24, later(widget.extra!)],
                  ]),
                ),
              ),
            ),
            if (widget.button != null)
              later(BottomBar(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Btn(widget.button!, () => Navigator.pop(context, true)),
                  if (widget.second != null) ...[gap12, Btn(widget.second!, () => Navigator.pop(context, false), ghost: true)],
                ]),
              )),
          ]),
        ),
      ),
    );
  }
}

class _LensPainter extends CustomPainter {
  _LensPainter(this.a, this.total, this.merge, this.digits, this.outcome, this.tone, this.c, this.dark) : super(repaint: a);
  final Animation<double> a;

  /// Seconds: the whole run, and when the outcome shows.
  final double total, merge;
  final String digits;
  final Outcome outcome;
  final Color tone;
  final Palette c;
  final bool dark;

  static const _body = 62.0, _glass = 38.0, _leds = 12;

  double _in(double t, double from, double length, [Curve curve = Curves.easeInOutCubic]) => curve.transform(((t - from) / length).clamp(0.0, 1.0));
  double _mix(double x, double y, double p) => x + (y - x) * p;

  @override
  void paint(Canvas canvas, Size size) {
    final t = a.value * total, o = size.center(Offset.zero);
    final born = digits.isEmpty ? 0.05 : 1.2;
    canvas.save();
    // A rejected check shakes.
    if (outcome == Outcome.bad) {
      final x = ((t - merge - .45) / .55).clamp(0.0, 1.0);
      canvas.translate(sin(x * pi * 6) * 10 * (1 - x), 0);
    }
    if (digits.isNotEmpty && t < born + .5) _drawBoxes(canvas, o, t);
    final grow = _in(t, born, .5, Curves.easeOutBack);
    if (grow > 0) {
      final pop = 1 + .09 * sin(pi * _in(t, merge + .3, .36, Curves.linear));
      canvas.translate(o.dx, o.dy);
      canvas.scale(grow * pop);
      _drawLens(canvas, t - born, t - merge);
    }
    canvas.restore();
  }

  void _drawBoxes(Canvas canvas, Offset o, double t) {
    final n = digits.length;
    final row = (n - 1) * 60 + 50.0;
    // The beam crosses the row and turns each digit into a dot.
    final beam = _in(t, .2, .65, Curves.easeInOut);
    final x = o.dx - row / 2 - 14 + (row + 28) * beam;
    for (var i = 0; i < n; i++) {
      final slide = _in(t, .88 + (i - (n - 1) / 2).abs() * .05, .42, Curves.easeInCubic);
      final at = Offset(o.dx + (i - (n - 1) / 2) * 60 * (1 - slide), o.dy);
      final w = _mix(50, 40, slide), h = _mix(56, 40, slide), read = ((x - at.dx + 14) / 28).clamp(0.0, 1.0);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: w, height: h), Radius.circular(_mix(12, 20, slide)));
      canvas.drawRRect(r, Paint()..color = Color.lerp(c.fill, c.ink, slide)!);
      canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = Color.lerp(c.line, c.ink, read)!);
      if (read < 1) {
        final text = TextPainter(
          text: TextSpan(text: digits[i], style: TextStyle(fontFamily: 'Hanken', fontSize: 24, fontWeight: FontWeight.w700, color: c.ink.withValues(alpha: 1 - read))),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(canvas, at - Offset(text.width / 2, text.height / 2));
      }
      canvas.drawCircle(at, 5 * read, Paint()..color = c.ink);
    }
    if (beam > 0 && beam < 1) {
      final glow = Rect.fromCenter(center: Offset(x, o.dy), width: 34, height: 84);
      canvas.drawRect(glow, Paint()..shader = LinearGradient(colors: [c.ink.withValues(alpha: 0), c.ink.withValues(alpha: .22), c.ink.withValues(alpha: 0)]).createShader(glow));
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, o.dy), width: 2.6, height: 84), const Radius.circular(2)), Paint()..color = c.ink);
    }
  }

  /// Draws around the origin. [t] counts from the lens appearing, [end] from the outcome.
  void _drawLens(Canvas canvas, double t, double end) {
    const metal = Color(0xFF111111);
    final rim = dark ? const Color(0xFF5A5A5A) : const Color(0xFF111111);
    canvas.drawCircle(Offset.zero, _body, Paint()..color = metal);
    canvas.drawCircle(
        Offset.zero,
        _body - 1,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = rim);

    // Lights run round the rim, then all take the outcome's colour one after another.
    final lit = _in(end, -.3, .4, Curves.linear) * _leds;
    for (var i = 0; i < _leds; i++) {
      final angle = i / _leds * 2 * pi - pi / 2;
      final behind = (t * 9 - i) % _leds / _leds;
      final glow = max(.16, 1 - behind * 1.7);
      final on = i < lit;
      canvas.drawCircle(Offset(cos(angle), sin(angle)) * 50, on ? 4.6 : 3 + 1.4 * glow, Paint()..color = on ? tone : Colors.white.withValues(alpha: glow));
    }

    // The iris hunts for focus and snaps shut when the answer is in.
    final shut = _in(end, -.22, .26, Curves.easeInCubic);
    final open = (.5 + .5 * sin(t * 4.4 - 1.2)) * (1 - shut);
    final hole = _mix(_mix(9, 27, open), 0, shut), turn = open * 1.1 + t * .35;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: _glass)));
    canvas.drawCircle(
        Offset.zero,
        _glass,
        Paint()
          ..shader = const RadialGradient(center: Alignment(-.4, -.5), radius: 1.2, colors: [Color(0xFF6E6E6E), Color(0xFF2A2A2A)]).createShader(Rect.fromCircle(center: Offset.zero, radius: _glass)));
    Offset corner(int i) => Offset(cos(turn + i * pi / 3), sin(turn + i * pi / 3)) * hole;
    final edge = Paint()
      ..strokeWidth = 1.5
      ..color = Colors.black.withValues(alpha: .75);
    final gap = Path();
    for (var i = 0; i < 6; i++) {
      final p = corner(i), away = Offset(cos(turn + i * pi / 3 + 1.05), sin(turn + i * pi / 3 + 1.05)) * 60;
      canvas.drawLine(p, p + away, edge);
      i == 0 ? gap.moveTo(p.dx, p.dy) : gap.lineTo(p.dx, p.dy);
    }
    gap.close();
    canvas.drawPath(gap, Paint()..color = Colors.black);
    canvas.drawCircle(const Offset(-6, -7) * (hole / 20), hole * .16, Paint()..color = Colors.white.withValues(alpha: .85));
    canvas.restore();
    canvas.drawCircle(
        Offset.zero,
        _glass,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFF9C9C9C));

    // Colour floods out from the middle, a ring closes round it and the mark is drawn.
    final flood = _in(end, .05, .32, Curves.easeOutCubic);
    if (flood > 0) canvas.drawCircle(Offset.zero, _body * flood + .5, Paint()..color = tone);
    final ring = _in(end, .2, .6, Curves.easeInOut);
    if (ring > 0) {
      canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: _body + 11),
          -pi / 2,
          2 * pi * ring,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = tone.withValues(alpha: .38));
    }
    _drawMark(canvas, end - .3);
  }

  void _drawMark(Canvas canvas, double t) {
    if (t <= 0) return;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = outcome == Outcome.wait || dark ? Colors.black : Colors.white;
    void line(List<Offset> pts, double v) {
      if (v <= 0) return;
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final q in pts.skip(1)) {
        path.lineTo(q.dx, q.dy);
      }
      final m = path.computeMetrics().first;
      canvas.drawPath(m.extractPath(0, m.length * v), pen);
    }

    switch (outcome) {
      case Outcome.ok:
        line(const [Offset(-24, 1), Offset(-8, 17), Offset(25, -17)], _in(t, 0, .38));
      case Outcome.bad:
        line(const [Offset(-18, -18), Offset(18, 18)], _in(t, 0, .2));
        line(const [Offset(18, -18), Offset(-18, 18)], _in(t, .16, .2));
      case Outcome.wait:
        // Clock hands sweep round to four o'clock.
        final v = _in(t, 0, .7, Curves.easeOutCubic), long = -pi / 2 - (1 - v) * 2 * pi, short = long + v * pi * 2 / 3;
        pen.strokeWidth = 7.5;
        line([Offset.zero, Offset(cos(long), sin(long)) * 31], 1);
        line([Offset.zero, Offset(cos(short), sin(short)) * 21], 1);
    }
  }

  @override
  bool shouldRepaint(_LensPainter old) => old.tone != tone || old.digits != digits || old.dark != dark;
}
