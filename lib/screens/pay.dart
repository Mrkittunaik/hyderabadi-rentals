import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../store.dart';
import '../ui.dart';
import 'plan.dart';

/// How long the plan still runs, on a ring.
class PlanTime extends StatelessWidget {
  const PlanTime(this.ends, {super.key, required this.total});
  final DateTime ends;
  final int total;
  @override
  Widget build(BuildContext context) {
    final left = ends.difference(context.store.now()), days = left.inDays;
    return Box(
      child: Row(children: [
        Ring(max(1, days), max(total, max(1, days))),
        gap16,
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [Flexible(child: T.b('Your plan is on', size: 16)), Tick()]),
            Sub(days < 1 ? '${max(1, left.inHours)} hours left' : days == 1 ? '1 day left, until ${fmtDate(ends)}' : '$days days left, until ${fmtDate(ends)}'),
          ]),
        ),
      ]),
    );
  }
}

enum _Step { ready, opening, waiting, closed, failed, paid }

/// Pays for a plan. The payment itself happens on the page of the payment company; this one opens it, waits, and says how it went.
class PayPage extends StatefulWidget {
  const PayPage(this.plan, {super.key, this.open});
  final Plan plan;

  /// Opens the payment page; replaced in tests.
  final Future<bool> Function(BuildContext, Uri)? open;
  @override
  State<PayPage> createState() => _PayPageState();
}

class _PayPageState extends State<PayPage> with WidgetsBindingObserver {
  _Step _step = _Step.ready;
  String? _id, _why;
  Uri? _page;
  Timer? _timer;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  /// Back from the payment page: look at once.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _id != null) _look();
  }

  static Future<bool> _browser(BuildContext context, Uri page) => launchUrl(page, mode: LaunchMode.inAppBrowserView);

  Future<void> _start() async {
    if (_step == _Step.opening) return;
    setState(() {
      _step = _Step.opening;
      _why = null;
    });
    try {
      final (id, page) = await context.read.startPay(widget.plan.id);
      _id = id;
      _page = page;
      if (!mounted) return;
      setState(() => _step = _Step.waiting);
      await _show();
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 3), (_) => _look());
    } catch (e) {
      if (mounted) {
        setState(() {
          _step = _Step.failed;
          _why = '$e';
        });
      }
    }
  }

  Future<void> _show() async {
    var ok = false;
    try {
      ok = await (widget.open ?? _browser)(context, _page!);
    } catch (_) {}
    if (!ok && mounted) toast(context, 'Could not open the payment page on this phone.');
  }

  Future<void> _look() async {
    if (_asking || _id == null || _step == _Step.paid) return;
    _asking = true;
    try {
      final s = context.read, p = await s.payment(_id!);
      if (!mounted) return;
      final next = switch (p.state) { 'paid' => _Step.paid, 'closed' => _Step.closed, 'failed' => _Step.failed, _ => _Step.waiting };
      if (next == _Step.paid) {
        _timer?.cancel();
        HapticFeedback.heavyImpact();
        s.phone.front();
      }
      setState(() {
        _step = next;
        _why = p.note.isEmpty ? null : p.note;
      });
    } catch (_) {
      // No internet for a moment; the next look tries again.
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan, c = context.c, s = context.store;
    if (_step == _Step.paid) return _Paid(p);
    if (_step != _Step.ready && _step != _Step.opening) return _state(context);
    final from = s.hasPlan ? s.user!.planEnds! : s.now();
    return Pg(
      title: 'Payment',
      bottom: Btn(_step == _Step.opening ? 'Opening…' : 'Pay ${money(p.price)}', _step == _Step.opening ? null : _start, icon: Icons.lock_rounded),
      children: [
        Padding(padding: const EdgeInsets.all(6), child: OfferCard(p)),
        gap16,
        Rows([
          ('Plan', '${p.title}, ${p.name}'),
          ('You get', '${p.posts} posts, ${p.rooms} hostel rooms'),
          ('Runs', '${fmtDate(from)} to ${fmtDate(from.add(Duration(days: p.days)))}'),
          ('To pay', money(p.price)),
        ]),
        const Head('Ways to pay'),
        Row(children: [
          for (final (i, w) in const [(Icons.qr_code_rounded, 'UPI'), (Icons.credit_card_rounded, 'Cards'), (Icons.account_balance_rounded, 'Banks'), (Icons.account_balance_wallet_rounded, 'Wallets')].indexed) ...[
            if (i > 0) gap8,
            Expanded(child: Container(padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4), decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(13)), child: Column(children: [Icon(w.$1, size: 22, color: c.ink), const SizedBox(height: 5), FittedBox(fit: BoxFit.scaleDown, child: T.b(w.$2, size: 12.5))]))),
          ],
        ]),
        gap16,
        const Sub('You pay on the payment company’s secure page. We never see your card or bank details. The plan does not renew by itself.', align: TextAlign.center),
      ],
    );
  }

  Widget _state(BuildContext context) {
    final p = widget.plan, waiting = _step == _Step.waiting, closed = _step == _Step.closed;
    return Pg(
      title: waiting ? 'Finish your payment' : closed ? 'Payment cancelled' : 'Payment failed',
      bottom: Column(mainAxisSize: MainAxisSize.min, children: [
        waiting ? Btn('Open the payment page', _show, icon: Icons.open_in_new_rounded) : Btn('Try again', _id == null || _step == _Step.failed ? _start : () { setState(() => _step = _Step.waiting); _show(); }, icon: Icons.refresh_rounded),
        gap8,
        Btn(waiting ? 'Cancel' : 'Not now', () => Navigator.pop(context), ghost: true),
      ]),
      children: [
        gap24,
        Center(child: _Coin(waiting: waiting, bad: _step == _Step.failed)),
        gap24,
        Sub(
          waiting
              ? 'Pay ${money(p.price)} on the page that opened. This screen changes by itself when the money arrives.'
              : closed
                  ? 'You closed it before paying. Nothing was charged, and your posts stay as they are.'
                  : '${_why ?? 'The payment did not go through.'} If money left your account, your plan starts by itself or the bank sends it back.',
          size: 15,
          align: TextAlign.center,
        ),
        gap24,
        Rows([('Plan', '${p.title}, ${p.name}'), ('To pay', money(p.price))]),
      ],
    );
  }
}

/// A gold coin that turns while waiting, and rests cracked or crossed when it did not work.
class _Coin extends StatefulWidget {
  const _Coin({required this.waiting, required this.bad});
  final bool waiting, bad;
  @override
  State<_Coin> createState() => _CoinState();
}

class _CoinState extends State<_Coin> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

  void _run() => widget.waiting && !MediaQuery.disableAnimationsOf(context) ? _turn.repeat() : _turn.animateTo(0, duration: const Duration(milliseconds: 300));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(_Coin old) {
    super.didUpdateWidget(old);
    if (old.waiting != widget.waiting) _run();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ExcludeSemantics(
      child: SizedBox(
        width: 150,
        height: 150,
        child: Stack(alignment: Alignment.center, children: [
          AnimatedBuilder(
            animation: _turn,
            builder: (_, child) => Transform(alignment: Alignment.center, transform: Matrix4.identity()..setEntry(3, 2, .0016)..rotateY(_turn.value * 2 * pi), child: child),
            child: Container(
              width: 118,
              height: 118,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: widget.waiting ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF1C1), Color(0xFFF5C451), Color(0xFFB57A12)]) : null,
                color: widget.waiting ? null : c.fill,
                border: Border.all(color: widget.waiting ? const Color(0xFFB57A12) : c.line, width: 5),
              ),
              child: Text('₹', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 62, height: 1.1, fontWeight: FontWeight.w700, color: widget.waiting ? const Color(0xFF6B4508) : c.sub)),
            ),
          ),
          if (!widget.waiting) Positioned(right: 8, bottom: 8, child: CircleAvatar(radius: 23, backgroundColor: c.bg, child: CircleAvatar(radius: 19, backgroundColor: widget.bad ? c.bad : c.wait, child: Icon(widget.bad ? Icons.close_rounded : Icons.pause_rounded, color: widget.bad ? c.onTone : Colors.black, size: 24)))),
        ]),
      ),
    );
  }
}

/// It worked: a bouquet opens and throws flowers over the whole page.
class _Paid extends StatefulWidget {
  const _Paid(this.plan);
  final Plan plan;
  @override
  State<_Paid> createState() => _PaidState();
}

class _PaidState extends State<_Paid> with SingleTickerProviderStateMixin {
  late final _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 5200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ctl.isDismissed) MediaQuery.disableAnimationsOf(context) ? _ctl.value = 1 : _ctl.forward();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, p = widget.plan, ends = s.user?.planEnds;
    return Stack(children: [
      Pg(
        title: 'Your plan is on',
        bottom: Btn('Done', () => Navigator.pop(context), icon: Icons.check_rounded),
        children: [
          SizedBox(height: 262, child: CustomPaint(size: Size.infinite, painter: _Bouquet(_ctl))),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [Flexible(child: T.h2(s.user?.name ?? '', align: TextAlign.center)), const Tick(size: 20)]),
          gap4,
          Sub('Thank you. ${money(p.price)} received${ends == null ? '' : ', and your plan runs until ${fmtDate(ends)}'}.', size: 15, align: TextAlign.center),
          gap24,
          Rows([('Plan', '${p.title}, ${p.name}'), ('Posts at a time', '${s.config.maxPosts}'), ('Hostel rooms at a time', '${s.maxRooms}')]),
          gap12,
          const Sub('All your posts now stay up with the plan. We’ll remind you before it ends.', align: TextAlign.center),
        ],
      ),
      Positioned.fill(child: IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _Shower(_ctl))))),
    ]);
  }
}

const _pinks = [Color(0xFFE8375B), Color(0xFFFF8FA3), Color(0xFFF5C451), Color(0xFFF08A24), Color(0xFFB98CFF), Color(0xFFFFFFFF)];

/// A flower with round petals.
void _flower(Canvas canvas, Offset c, double r, Color tone, double turn, [double alpha = 1]) {
  final p = Paint()..color = tone.withValues(alpha: alpha);
  for (var i = 0; i < 6; i++) {
    final a = turn + i * pi / 3;
    canvas.save();
    canvas.translate(c.dx + cos(a) * r * .56, c.dy + sin(a) * r * .56);
    canvas.rotate(a);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r * .98, height: r * .74), p);
    canvas.restore();
  }
  final ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(.6, r * .05)
    ..color = Colors.black.withValues(alpha: .08 * alpha);
  canvas.drawCircle(c, r * .62, ring);
  canvas.drawCircle(c, r * .32, p..color = (tone == const Color(0xFFF5C451) ? const Color(0xFF8A5B12) : const Color(0xFFFFC043)).withValues(alpha: alpha));
}

/// Stems rise from a wrapped cone, then the flowers open one after another.
class _Bouquet extends CustomPainter {
  _Bouquet(this.t) : super(repaint: t);
  final Animation<double> t;
  // Across, up, size and colour, back to front.
  static const _heads = [(-52.0, 168.0, 25.0, 4), (50.0, 170.0, 25.0, 2), (0.0, 200.0, 28.0, 0), (-28.0, 190.0, 24.0, 1), (30.0, 192.0, 24.0, 3), (-66.0, 134.0, 23.0, 2), (66.0, 136.0, 23.0, 0), (-32.0, 148.0, 29.0, 0), (34.0, 148.0, 29.0, 1), (0.0, 158.0, 32.0, 5), (-14.0, 122.0, 26.0, 3), (22.0, 118.0, 25.0, 4)];

  @override
  void paint(Canvas canvas, Size s) {
    final v = t.value, k = min(1.0, s.width / 260), base = Offset(s.width / 2, s.height - 6), p = Paint();
    double part(double a, double n, [Curve c = Curves.easeOutBack]) => c.transform(((v - a) / n).clamp(0, 1));
    canvas.translate(base.dx, base.dy);
    canvas.scale(k);
    final up = part(0, .1, Curves.easeOutCubic), sway = sin(v * 16) * .02 * (1 - v);
    canvas.rotate(sway);
    final stem = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF2F8B4B);
    for (final (i, h) in _heads.indexed) {
      final g = part(.02 + i * .008, .1, Curves.easeOutCubic);
      canvas.drawPath(Path()..moveTo(h.$1 * .08, -30)..quadraticBezierTo(h.$1 * .3, -30 - h.$2 * .5 * g, h.$1 * g, -h.$2 * g), stem);
      // A leaf half way.
      if (g > .8) {
        canvas.save();
        canvas.translate(h.$1 * .55, -h.$2 * .62);
        canvas.rotate(h.$1 > 0 ? -.6 : .6);
        canvas.drawOval(Rect.fromCenter(center: Offset(h.$1 > 0 ? 12 : -12, 0), width: 25, height: 11), p..color = const Color(0xFF3FA35F));
        canvas.restore();
      }
    }
    for (final (i, h) in _heads.indexed) {
      final open = part(.07 + i * .014, .1);
      if (open > 0) _flower(canvas, Offset(h.$1, -h.$2), h.$3 * open, _pinks[h.$4], open * 1.2 + i);
    }
    // Paper and ribbon.
    canvas.scale(1, up);
    canvas.drawPath(Path()..moveTo(-66, -104)..lineTo(-14, 0)..lineTo(14, 0)..lineTo(66, -104)..quadraticBezierTo(40, -82, 22, -100)..quadraticBezierTo(0, -80, -22, -100)..quadraticBezierTo(-40, -82, -66, -104)..close(), p..color = const Color(0xFFF3DFC1));
    canvas.drawPath(Path()..moveTo(-66, -104)..lineTo(-14, 0)..lineTo(2, 0)..lineTo(-22, -100)..quadraticBezierTo(-40, -82, -66, -104)..close(), p..color = const Color(0xFFE6CBA2));
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-29, -44, 58, 11), const Radius.circular(5)), p..color = const Color(0xFFDC1631));
    for (final d in [-1.0, 1.0]) {
      canvas.drawPath(Path()..moveTo(0, -38)..quadraticBezierTo(d * 30, -64, d * 33, -40)..quadraticBezierTo(d * 28, -24, 0, -38)..close(), p);
      canvas.drawPath(Path()..moveTo(0, -38)..lineTo(d * 17, -10)..lineTo(d * 8, -11)..close(), p);
    }
    canvas.drawCircle(const Offset(0, -38), 6, p..color = const Color(0xFF9E0B21));
  }

  @override
  bool shouldRepaint(_Bouquet old) => false;
}

/// Flowers, petals and gold thrown out of the bouquet, then drifting down.
class _Shower extends CustomPainter {
  _Shower(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size s) {
    final v = t.value, p = Paint(), from = Offset(s.width / 2, s.height * .3);
    if (v < .16 || v >= 1) return;
    // A flash of light at the burst.
    final flash = ((v - .16) / .1).clamp(0.0, 1.0);
    if (flash < 1) canvas.drawCircle(from, flash * s.width * .7, p..color = const Color(0xFFFFE9A8).withValues(alpha: (1 - flash) * .55));
    final life = (v - .16) / .84, fade = ((1 - life) / .25).clamp(0.0, 1.0), sec = life * 4.4;
    for (var i = 0; i < 84; i++) {
      final a = -pi / 2 + ((i * 47 % 84) / 84 - .5) * 2.7, speed = 250 + (i * 71 % 97) / 97 * 430, slow = 1 - exp(-sec * 1.5);
      final at = from + Offset(cos(a) * speed * slow * .62 + sin(sec * 2.4 + i) * 12, sin(a) * speed * slow * .74 + 62 * sec * sec * .72);
      if (at.dy > s.height + 30) continue;
      final tone = _pinks[i % 5], turn = i + sec * (i.isEven ? 2.2 : -2.6);
      if (i % 3 == 0) {
        _flower(canvas, at, 9 + i % 4 * 2.6, tone, turn, fade);
      } else {
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.rotate(turn);
        canvas.scale(1, .35 + .65 * cos(sec * 5 + i).abs());
        p.color = tone.withValues(alpha: fade);
        i % 3 == 1 ? canvas.drawOval(const Rect.fromLTWH(-7, -4.4, 14, 8.8), p) : canvas.drawRect(const Rect.fromLTWH(-4, -2.4, 8, 4.8), p);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_Shower old) => false;
}

/// Everything paid, cancelled or failed, and the plans so far.
class PaymentsPage extends StatefulWidget {
  const PaymentsPage({super.key});
  @override
  State<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends State<PaymentsPage> {
  (List<Payment>, List<PastPlan>)? _all;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final l = await context.read.payments();
      if (mounted) setState(() => _all = l);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  static (String, Tone, String) _say(Payment p) => switch (p.state) {
        'paid' => ('Paid', Tone.ok, p.refunded > 0 ? '${money(p.refunded)} returned' : p.method.isEmpty ? '' : 'By ${switch (p.method) { 'upi' => 'UPI', 'netbanking' => 'net banking', final m => m }}'),
        'refunded' => ('Returned', Tone.soft, '${money(p.refunded)} sent back'),
        'failed' => ('Failed', Tone.bad, p.note.isEmpty ? 'Nothing was charged' : p.note),
        'closed' => ('Cancelled', Tone.wait, p.tries > 1 ? 'Opened ${p.tries} times, not paid' : 'Closed before paying'),
        _ => ('Not finished', Tone.wait, 'Started, not paid'),
      };

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, l = _all, now = s.now(), paid = l?.$1.where((p) => p.paid).fold(0, (n, p) => n + p.price - p.refunded) ?? 0;
    return Pg(title: 'Payments and plans', children: [
      if (s.hasPlan) ...[PlanTime(s.user!.planEnds!, total: s.config.plans.where((x) => x.id == s.user!.plan).firstOrNull?.days ?? 30), gap16],
      if (_error != null) ...[Sub(_error!, align: TextAlign.center), gap12, Btn('Try again', _load, ghost: true)]
      else if (l == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: SizedBox.square(dimension: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: c.ink))))
      else if (l.$1.isEmpty && l.$2.isEmpty) Empty('box', 'Nothing yet', 'Plans and payments will show here.', action: 'See plans', onTap: () => go(context, const PlanPage()))
      else ...[
        if (l.$1.isNotEmpty) ...[
          Row(children: [
            for (final (i, x) in [(money(paid), 'Paid'), ('${l.$1.length}', 'Started'), ('${l.$1.where((p) => p.state == 'closed').length}', 'Cancelled')].indexed) ...[
              if (i > 0) gap8,
              Expanded(child: Box(pad: const EdgeInsets.symmetric(vertical: 12, horizontal: 6), child: Column(children: [FittedBox(fit: BoxFit.scaleDown, child: T(x.$1, size: 20, w: FontWeight.w700)), Sub(x.$2, size: 12.5, lines: 1)]))),
            ],
          ]),
          const Head('Payments'),
          for (final p in l.$1)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Box(
                outline: true,
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      T.b('${p.title}, ${money(p.price)}', size: 15),
                      Sub('${fmtDate(p.at)}, ${fmtClock('${p.at.hour}:${'${p.at.minute}'.padLeft(2, '0')}')}', size: 12.5),
                      if (_say(p).$3.isNotEmpty) Sub(_say(p).$3, size: 12.5),
                    ]),
                  ),
                  gap8,
                  Tag(_say(p).$1, tone: _say(p).$2),
                ]),
              ),
            ),
        ],
        if (l.$2.isNotEmpty) ...[
          const Head('Plans'),
          for (final p in l.$2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Box(
                outline: true,
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.b('${p.title}${p.source == 'gift' ? ', a gift' : ''}', size: 15), Sub('${fmtDate(p.starts)} to ${fmtDate(p.ends)}', size: 12.5)])),
                  gap8,
                  p.ends.isBefore(now) ? const Tag('Ended') : p.starts.isAfter(now) ? const Tag('Comes next', tone: Tone.wait) : const Tag('On now', tone: Tone.ok),
                ]),
              ),
            ),
        ],
      ],
    ]);
  }
}
