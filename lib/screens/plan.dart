import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../store.dart';
import '../ui.dart';
import 'listing.dart';
import 'pay.dart';

const _gold = Color(0xFFF5C451), _light = Color(0xFFFFF1C1), _deep = Color(0xFFB57A12);

/// How much cheaper a longer plan is than paying for the first one month by month, in percent.
int savingOf(Plan p, List<Plan> all) {
  if (all.isEmpty || p.id == all.first.id) return 0;
  final monthly = all.first.price * p.days / all.first.days;
  return max(0, ((1 - p.price / monthly) * 100).floor());
}

/// The offer: a black card with a glowing gold edge and one very big price.
class OfferCard extends StatefulWidget {
  const OfferCard(this.plan, {super.key, this.onTap, this.big = false});
  final Plan plan;
  final VoidCallback? onTap;
  final bool big;
  @override
  State<OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<OfferCard> with SingleTickerProviderStateMixin {
  late final _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _glow.value = .3 : _glow.repeat();
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan, big = widget.big, save = savingOf(p, context.store.config.plans);
    final words = Column(crossAxisAlignment: big ? CrossAxisAlignment.center : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (p.was > p.price || save > 0)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(gradient: const LinearGradient(colors: [_gold, _light, _gold]), borderRadius: BorderRadius.circular(12)),
          child: T.b(p.was > p.price ? 'Launch offer' : 'Save $save%', size: 12, color: const Color(0xFF241600)),
        ),
      const SizedBox(height: 6),
      T(big ? p.title : 'Keep your posts live', size: big ? 24 : 17, w: FontWeight.w700, color: Colors.white, height: 1.2),
      const SizedBox(height: 2),
      T('Post ${p.places} places of any type, with a blue tick', size: 12.5, color: const Color(0xFFD9CDB4), align: big ? TextAlign.center : null),
    ]);
    final price = Column(mainAxisSize: MainAxisSize.min, children: [
      if (p.was > p.price) T('₹${p.was}', size: big ? 22 : 15, w: FontWeight.w600, color: const Color(0xFFB9AC92)).struck,
      FittedBox(fit: BoxFit.scaleDown, child: _BigPrice('${p.price}', big ? 132 : 62, _glow)),
      T('for ${p.name}', size: big ? 15 : 11.5, w: FontWeight.w600, color: _light),
    ]);
    return Semantics(
      button: widget.onTap != null,
      label: '${p.name} for ${money(p.price)}${p.was > p.price ? ', regular price ${money(p.was)}' : ''}. Keeps your posts live, with a blue tick.',
      excludeSemantics: true,
      child: Press(
        enabled: widget.onTap != null,
        child: GestureDetector(
          onTap: widget.onTap,
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _glow,
              builder: (_, child) {
                final a = _glow.value * 2 * pi, edge = Alignment(cos(a), sin(a));
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    // The bright end of the edge travels round the card.
                    gradient: LinearGradient(begin: edge, end: Alignment(-edge.x, -edge.y), colors: const [_light, _gold, _deep, _deep]),
                    boxShadow: [BoxShadow(color: _gold.withValues(alpha: .34 + .2 * sin(a)), blurRadius: 18)],
                  ),
                  child: child,
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A1D08), Color(0xFF0D0A05), Color(0xFF231806)])),
                  child: CustomPaint(
                    painter: _Sparks(_glow),
                    child: Padding(
                      padding: EdgeInsets.all(big ? 20 : 16),
                      child: big ? Column(children: [words, gap12, price]) : Row(children: [Expanded(flex: 6, child: words), gap8, Expanded(flex: 4, child: price)]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on T {
  /// Crossed out.
  Widget get struck => Text(text, style: TextStyle(fontSize: size, fontWeight: w, color: color, decoration: TextDecoration.lineThrough, decorationColor: const Color(0xFFFF6B6B), decorationThickness: 2.4));
}

/// Leaning gold digits with a deep edge, and a shine that runs across them.
class _BigPrice extends StatelessWidget {
  const _BigPrice(this.n, this.size, this.glow);
  final String n;
  final double size;
  final Animation<double> glow;

  @override
  Widget build(BuildContext context) {
    Widget word(Color? color) => Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: EdgeInsets.only(top: size * .13), child: Text('₹', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size * .42, height: 1, fontWeight: FontWeight.w700, color: color))),
          Text(n, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size, height: 1, fontWeight: FontWeight.w700, letterSpacing: -size * .06, color: color)),
        ]);
    final depth = max(2, (size / 22).round());
    return Transform(
      transform: Matrix4.skewX(-.14),
      alignment: Alignment.center,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: size * .1),
        child: Stack(children: [
          for (var i = depth; i > 0; i--) Transform.translate(offset: Offset(i * .9, i * 1.0), child: word(Color.lerp(_deep, const Color(0xFF5E3C05), i / depth))),
          word(_gold),
          // Lighter on the upper half, like metal, and a white shine that runs across. Plain colours only: some
          // phones cannot draw text through a shader.
          ClipRect(clipper: const _Part(0, 1, .5), child: word(_light)),
          AnimatedBuilder(animation: glow, builder: (_, child) => ClipRect(clipper: _Part(glow.value * 2.4 - .7, .16), child: child), child: word(Colors.white)),
        ]),
      ),
    );
  }
}

/// A standing strip of a box: where it starts and how wide it is, as parts of the width, and how far down it goes.
class _Part extends CustomClipper<Rect> {
  const _Part(this.from, this.width, [this.height = 1]);
  final double from, width, height;
  @override
  Rect getClip(Size s) => Rect.fromLTWH(from * s.width, 0, width * s.width, height * s.height);
  @override
  bool shouldReclip(_Part old) => old.from != from || old.width != width || old.height != height;
}

/// Small lights that come and go.
class _Sparks extends CustomPainter {
  _Sparks(this.t) : super(repaint: t);
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint();
    for (var i = 0; i < 16; i++) {
      final v = sin(t.value * 2 * pi + i * 1.7), x = (i * 61 % 97) / 97 * s.width, y = (i * 37 % 89) / 89 * s.height;
      if (v > 0) canvas.drawCircle(Offset(x, y), 1 + v * 1.1, p..color = _light.withValues(alpha: v * .55));
    }
  }

  @override
  bool shouldRepaint(_Sparks old) => false;
}

/// My plan: what is free, what each plan adds, and how to get one.
class PlanPage extends StatefulWidget {
  const PlanPage({super.key});
  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  String? _id;

  Future<void> _get(BuildContext context, Plan p) async {
    final s = context.read;
    try {
      await s.askPlan(p.id);
    } catch (e) {
      if (context.mounted) toast(context, '$e');
      return;
    }
    if (context.mounted) _pay(context, p);
  }

  void _pay(BuildContext context, Plan p) {
    final s = context.read, c = s.config, upi = c.upi.isNotEmpty, link = c.payLink.isNotEmpty, can = upi || link;
    sheet<void>(context, can ? 'Pay ${money(p.price)}' : 'We got your request', (ctx) => [
          Sub(
            link && !upi
                ? 'Pay ${money(p.price)} on the page that opens, and write your mobile number ${s.user?.mobile ?? ''} there if it asks for a note. Your plan starts once our team sees the payment.'
                : upi
                ? 'Pay ${money(p.price)} to ${c.upiName.isEmpty ? c.upi : '${c.upiName} (${c.upi})'} with your UPI app. Write your mobile number ${s.user?.mobile ?? ''} in the note. Your plan starts once our team sees the payment.'
                : 'Our team will call you on +91 ${s.user?.mobile ?? ''} about the payment of ${money(p.price)}. Your plan starts after that. Nothing has been charged.',
            align: TextAlign.center,
          ),
          gap24,
          if (upi) ...[
            Btn('Open UPI app', () {
              Navigator.pop(ctx);
              openLink(context, Uri(scheme: 'upi', host: 'pay', query: 'pa=${Uri.encodeComponent(c.upi)}&pn=${Uri.encodeComponent(c.upiName.isEmpty ? 'Hyderabadi Rentals' : c.upiName)}&am=${p.price}.00&cu=INR&tn=${Uri.encodeComponent('Plan ${s.user?.mobile ?? ''}')}'));
            }, icon: Icons.account_balance_wallet_rounded),
            gap12,
          ],
          if (link) ...[
            Btn(upi ? 'Pay by card or bank' : 'Open the payment page', () {
              Navigator.pop(ctx);
              openLink(context, Uri.parse(c.payLink));
            }, ghost: upi, icon: Icons.open_in_new_rounded),
            gap12,
          ],
          Btn(can ? 'Later' : 'OK', () => Navigator.pop(ctx), ghost: can),
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, u = s.user, all = s.config.plans, c = context.c, asked = u?.asked ?? '';
    final p = all.where((x) => x.id == (_id ?? (asked.isEmpty ? null : asked))).firstOrNull ?? all.firstOrNull;
    if (p == null || u == null) return const Pg(title: 'My plan', children: [Empty('box', 'Everything is free', 'There are no plans right now.')]);
    final waiting = asked == p.id;
    Widget line(IconData i, String t, {bool on = true}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [Icon(i, size: 20, color: on ? c.ok : c.sub), gap12, Expanded(child: T(t, size: 14, w: FontWeight.w500))]),
        );
    return Pg(
      title: 'My plan',
      bottom: Btn(waiting && !u.payOnline ? 'How to pay' : s.hasPlan ? 'Add ${p.name} for ${money(p.price)}' : 'Get it for ${money(p.price)}', () => u.payOnline ? go(context, PayPage(p)) : waiting ? _pay(context, p) : _get(context, p), icon: Icons.workspace_premium_rounded),
      children: [
        if (s.hasPlan)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: PlanTime(u.planEnds!, total: all.where((x) => x.id == u.plan).firstOrNull?.days ?? 30),
          ),
        if (asked.isNotEmpty && !u.payOnline)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: c.waitSoft, borderRadius: BorderRadius.circular(12)), child: T.b('We have your request for ${all.where((x) => x.id == asked).firstOrNull?.title ?? 'a plan'}. The plan starts once our team sees the payment.', size: 13, color: c.waitText, align: TextAlign.center)),
          ),
        Padding(padding: const EdgeInsets.all(6), child: OfferCard(p, big: true)),
        gap12,
        for (final x in all) Padding(padding: const EdgeInsets.only(bottom: 8), child: _PlanLine(x, savingOf(x, all), x.id == p.id, () => setState(() => _id = x.id))),
        const Head('With the plan'),
        line(Icons.check_circle_rounded, 'Up to ${p.places} places at a time'),
        line(Icons.check_circle_rounded, 'Use them for anything: houses, flats, rooms, PG or shops'),
        line(Icons.check_circle_rounded, 'All your posts stay live for ${p.name}'),
        line(Icons.check_circle_rounded, 'A blue tick next to your name on every post'),
        line(Icons.check_circle_rounded, 'A reminder before it ends'),
        line(Icons.check_circle_rounded, 'It never renews or charges you by itself'),
        gap4,
        LinkRow(title: 'Payments and past plans', sub: 'What you paid, started or cancelled', leading: Icon(Icons.receipt_long_rounded, color: c.ink), onTap: () => go(context, const PaymentsPage())),
        const Head('Free for everyone'),
        line(Icons.check_circle_outline_rounded, 'Posts stay live for ${s.config.postDays} days, then you can post again', on: false),
        line(Icons.check_circle_outline_rounded, 'Up to ${s.config.freePosts} places at a time, of any type', on: false),
        line(Icons.check_circle_outline_rounded, 'Searching, calling and saving homes', on: false),
      ],
    );
  }
}

/// One plan to choose from.
class _PlanLine extends StatelessWidget {
  const _PlanLine(this.p, this.save, this.on, this.onTap);
  final Plan p;
  final int save;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: on,
        button: true,
        child: Box(
          outline: true,
          selected: on,
          pad: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          onTap: onTap,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Flexible(child: T.b('${p.title}, ${p.name}', size: 15, lines: 1)), if (save > 0) ...[gap8, Tag('Save $save%', tone: Tone.ok)]]),
                Sub('${p.places} places of any type', size: 12.5, lines: 1),
              ]),
            ),
            gap8,
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (p.was > p.price) Text(money(p.was), style: TextStyle(fontSize: 12, color: context.c.sub, decoration: TextDecoration.lineThrough)),
              T(money(p.price), size: 20, w: FontWeight.w700, height: 1.15),
            ]),
          ]),
        ),
      );
}
