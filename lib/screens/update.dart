import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../store.dart';
import '../ui.dart';
import 'listing.dart';

void _get(BuildContext context) => openLink(context, Uri.parse('$apiBase/download'));

/// Offers a newer version. Later is allowed.
void offerUpdate(BuildContext context) {
  final r = context.read.update;
  if (r == null) return;
  sheet<void>(context, 'Version ${r.version} is ready', (ctx) => [
        const Center(child: _Lift()),
        gap12,
        Sub(r.notes.isEmpty ? 'Update to get the newest changes.' : r.notes, align: TextAlign.center),
        gap24,
        Btn('Update now', () {
          Navigator.pop(ctx);
          _get(context);
        }, icon: Icons.download_rounded),
        gap12,
        Btn('Later', () => Navigator.pop(ctx), ghost: true),
        gap8,
        Sub('${(r.size / 1e6).round()} MB. Open the file when it has downloaded; your account stays.', size: 12.5, align: TextAlign.center),
      ]);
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
          BottomBar(child: Btn('Download update', () => _get(context), icon: Icons.download_rounded)),
        ]),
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
