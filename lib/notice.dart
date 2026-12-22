import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'screens/listing.dart';
import 'screens/post.dart';
import 'store.dart';
import 'ui.dart';

/// Marks [n] read and opens what it is about.
void openNote(BuildContext context, Note n) {
  final s = context.read..markRead(n);
  final l = s.byId(n.listingId);
  if (l == null) {
    goTab(context, 2);
  } else {
    go(context, s.isMine(l) ? MyPostPage(l.id) : ListingPage(l.id));
  }
}

/// Card that drops in from the top when a notification arrives.
/// Tap opens it, swipe up closes it, and it leaves by itself after [stay].
class NoticeBanner extends StatefulWidget {
  const NoticeBanner(this.nav, {super.key});
  final GlobalKey<NavigatorState> nav;
  static const stay = Duration(milliseconds: 4200);
  @override
  State<NoticeBanner> createState() => _NoticeBannerState();
}

class _NoticeBannerState extends State<NoticeBanner> with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 620), reverseDuration: const Duration(milliseconds: 260));
  late final _left = AnimationController(vsync: this, duration: NoticeBanner.stay);
  Timer? _first;
  Note? _seen, _note;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _left.addStatusListener((s) => s == AnimationStatus.completed ? _close() : null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final opening = !_ready;
    _ready = true;
    final newest = context.store.notes.firstOrNull;
    if (newest == _seen) return;
    _seen = newest;
    if (newest == null || newest.read) return;
    if (!opening) return _show(newest);
    // Something was already waiting when the app opened: let Home appear first.
    _first = Timer(const Duration(milliseconds: 900), () => _show(newest));
  }

  void _show(Note n) {
    _first?.cancel();
    if (!mounted || n.read) return;
    HapticFeedback.mediumImpact();
    // Runs after the frame when called while building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _note = n);
      MediaQuery.disableAnimationsOf(context) ? _in.value = 1 : _in.forward(from: 0);
      _left.forward(from: 0);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _close() async {
    _left.stop();
    await _in.reverse().orCancel.catchError((_) {});
    if (mounted && _in.isDismissed) setState(() => _note = null);
  }

  void _open(Note n) {
    _close();
    final nav = widget.nav.currentState!..popUntil((r) => r.isFirst);
    openNote(nav.context, n);
  }

  @override
  void dispose() {
    _first?.cancel();
    _in.dispose();
    _left.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = _note, c = context.c;
    if (n == null) return const SizedBox();
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: AnimatedBuilder(
          animation: _in,
          builder: (_, child) {
            final v = _in.status == AnimationStatus.reverse ? Curves.easeIn.transform(_in.value) : Curves.easeOutBack.transform(_in.value);
            return Opacity(
              opacity: _in.value.clamp(0, 1),
              child: Transform.translate(offset: Offset(0, -130 * (1 - v)), child: Transform.scale(scale: .92 + .08 * v, child: child)),
            );
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: GestureDetector(
              onVerticalDragEnd: (d) => (d.primaryVelocity ?? 0) < 0 ? _close() : null,
              child: Semantics(
                liveRegion: true,
                button: true,
                child: Material(
                  color: c.ink,
                  elevation: 8,
                  shadowColor: Colors.black,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(n),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 7),
                        child: Row(children: [
                          Swing(key: ObjectKey(n), start: true, child: Pic(n.pic, size: 42, pad: 2, radius: 10)),
                          gap8,
                          Expanded(child: T.b(n.text, size: 13, color: c.bg, align: TextAlign.center, lines: 4)),
                          gap8,
                          SizedBox(width: 42, child: IconBtn(Icons.close_rounded, 'Close', _close, color: c.bg)),
                        ]),
                      ),
                      // Time left before it closes, shrinking to the middle.
                      AnimatedBuilder(
                        animation: _left,
                        builder: (_, _) => FractionallySizedBox(widthFactor: 1 - _left.value, child: Container(height: 2, color: switch (n.pic) { 'shield' => Theme.of(context).brightness == Brightness.dark ? Palette.light.ok : Palette.dark.ok, _ => c.wait })),
                      ),
                    ]),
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

/// Rings like a bell when [trigger] changes, at [start], or over and over with [loop].
class Swing extends StatefulWidget {
  const Swing({super.key, required this.child, this.trigger, this.start = false, this.loop = false});
  final Widget child;
  final Object? trigger;
  final bool start, loop;
  @override
  State<Swing> createState() => _SwingState();
}

class _SwingState extends State<Swing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Duration(milliseconds: widget.loop ? 2200 : 1000));
  bool _begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) return _c.reset();
    if (_begun) return;
    _begun = true;
    if (widget.loop) {
      _c.repeat();
    } else if (widget.start) {
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(Swing old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          // A loop rings in its first half and rests in the second.
          final t = widget.loop ? min(1.0, _c.value * 2) : _c.value;
          return Transform.rotate(angle: sin(t * pi * 6) * .32 * (1 - t), alignment: Alignment.topCenter, child: child);
        },
        child: widget.child,
      );
}

/// Bounces a count when it changes.
class Pop extends StatelessWidget {
  const Pop({super.key, required this.trigger, required this.child});
  final Object trigger;
  final Widget child;
  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? child
      : TweenAnimationBuilder(
          key: ValueKey(trigger),
          tween: Tween(begin: .3, end: 1.0),
          duration: const Duration(milliseconds: 520),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: child,
        );
}

/// List row that fades and rises in, each a little after the one above.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final wait = min(index, 7) * 55, total = wait + 380;
    final row = Padding(padding: const EdgeInsets.only(bottom: 10), child: child);
    if (MediaQuery.disableAnimationsOf(context)) return row;
    return TweenAnimationBuilder(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: total),
      curve: Interval(wait / total, 1, curve: Curves.easeOutCubic),
      builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 26 * (1 - v)), child: child)),
      child: row,
    );
  }
}
