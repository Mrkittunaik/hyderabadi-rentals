import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../store.dart';
import '../ui.dart';
import '../updater.dart';
import 'listing.dart';

/// Offers a newer version. Later is allowed.
void offerUpdate(BuildContext context) {
  final r = context.read.update;
  if (r == null) return;
  sheet<void>(context, 'Version ${r.version} is ready', (ctx) => [
        const Center(child: _Lift()),
        gap12,
        Sub(r.notes.isEmpty ? 'Update to get the newest changes.' : r.notes, align: TextAlign.center),
        gap24,
        UpdateBox(r, later: () => Navigator.pop(ctx)),
      ]);
}

/// The button, then the progress, then the install, all in one place.
class UpdateBox extends StatefulWidget {
  const UpdateBox(this.r, {super.key, this.later, this.updater});
  final Release r;
  final VoidCallback? later;
  final Updater? updater;
  @override
  State<UpdateBox> createState() => _UpdateBoxState();
}

class _UpdateBoxState extends State<UpdateBox> with WidgetsBindingObserver {
  late final _u = widget.updater ?? Updater.one;

  @override
  void initState() {
    super.initState();
    _u.watching++;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _u.watching--;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _u.back();
  }

  void _start() => Updater.works ? _u.start(widget.r) : openLink(context, Uri.parse('$apiBase/download'));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _u,
        builder: (context, _) {
          final c = context.c, mb = (widget.r.size / 1e6).round();
          final note = switch (_u.step) {
            UpdateStep.idle => '$mb MB. Your account and posts stay.',
            UpdateStep.loading => '${(_u.got / 1e6).round()} of $mb MB. Keep the app open.',
            UpdateStep.ready => 'Downloaded. Tap Install, then Update.',
            UpdateStep.permission => 'Only needed once: turn on “Allow from this source”, then come back.',
            UpdateStep.installing => 'Tap Update when your phone asks. The old version and its files are cleared.',
            UpdateStep.failed => _u.error ?? 'Something went wrong. Try again.',
          };
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: switch (_u.step) {
                UpdateStep.loading => _Bar(_u.progress, key: const ValueKey('bar')),
                UpdateStep.installing => Btn('Installing…', null, key: const ValueKey('installing')),
                UpdateStep.permission => Btn('Open the setting', _u.allow, key: const ValueKey('allow'), icon: Icons.settings_rounded),
                UpdateStep.ready => Btn('Install', _u.install, key: const ValueKey('install'), icon: Icons.system_update_rounded),
                UpdateStep.failed => Btn('Try again', _start, key: const ValueKey('again'), icon: Icons.refresh_rounded),
                UpdateStep.idle => Btn('Update now', _start, key: const ValueKey('start'), icon: Icons.download_rounded),
              },
            ),
            gap12,
            Semantics(liveRegion: true, child: T(note, size: 13, align: TextAlign.center, color: _u.step == UpdateStep.failed ? c.bad : c.sub)),
            if (_u.step == UpdateStep.loading) ...[gap8, Btn('Stop', _u.stop, ghost: true)] else if (widget.later != null && _u.step != UpdateStep.installing) ...[gap8, Btn('Later', widget.later, ghost: true)],
          ]);
        },
      );
}

/// A black button that fills with green as the file comes in.
class _Bar extends StatelessWidget {
  const _Bar(this.v, {super.key});
  final double v;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget layer(Color back, Color text) => ColoredBox(color: back, child: Center(child: T.b('Downloading ${(v * 100).floor()}%', color: text, lines: 1)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 44,
        child: Stack(fit: StackFit.expand, children: [
          layer(c.line, c.ink),
          // The same words again in white, seen only where the green has reached.
          ExcludeSemantics(
            child: TweenAnimationBuilder(
              tween: Tween(begin: 0.0, end: v),
              duration: const Duration(milliseconds: 320),
              builder: (_, x, child) => ClipRect(clipper: _Reach(x), child: child),
              child: layer(c.ok, c.onTone),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Reach extends CustomClipper<Rect> {
  const _Reach(this.x);
  final double x;
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width * x, s.height);
  @override
  bool shouldReclip(_Reach old) => old.x != x;
}

/// Covers the app when this version can no longer be used.
class MustUpdatePage extends StatelessWidget {
  const MustUpdatePage({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.store.update;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  const _Lift(),
                  gap24,
                  const T.h1('Time to update', align: TextAlign.center),
                  gap8,
                  Sub('This version no longer works. Install version ${r?.version ?? ''} to carry on; your account stays.', size: 15, align: TextAlign.center),
                  if (r != null && r.notes.isNotEmpty) ...[gap16, Box(child: Sub(r.notes, align: TextAlign.center))],
                ]),
              ),
            ),
          ),
          if (r != null) BottomBar(child: UpdateBox(r)),
        ]),
      ),
    );
  }
}

/// One line that says an update is waiting, for people who are not logged in.
class UpdateLine extends StatelessWidget {
  const UpdateLine({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.store.update, c = context.c;
    if (r == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Box(
        color: c.okSoft,
        pad: const EdgeInsets.all(12),
        onTap: () => offerUpdate(context),
        child: Row(children: [Icon(Icons.system_update_rounded, size: 20, color: c.ok), gap8, Expanded(child: T.b('Version ${r.version} is ready. Tap to update.', size: 13, color: c.ok))]),
      ),
    );
  }
}

/// The logo with an arrow that keeps dropping into it.
class _Lift extends StatefulWidget {
  const _Lift();
  @override
  State<_Lift> createState() => _LiftState();
}

class _LiftState extends State<_Lift> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _c.value = .5 : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        height: 128,
        child: Stack(alignment: Alignment.bottomCenter, children: [
          AnimatedBuilder(
            animation: _c,
            builder: (_, child) => Positioned(top: Curves.easeIn.transform(_c.value) * 30, child: Opacity(opacity: (1 - (_c.value * 2 - 1).abs()).clamp(0, 1), child: child)),
            child: Icon(Icons.arrow_downward_rounded, size: 34, color: context.c.ok),
          ),
          ClipRRect(borderRadius: BorderRadius.circular(18), child: const Pic('logo', size: 76, bare: true)),
        ]),
      );
}
