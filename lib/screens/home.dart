import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'account.dart';
import 'explore.dart';
import 'map.dart';
import 'post.dart';
import 'shell.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final near = s.nearby, fresh = s.newest;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const TopBar(),
          Expanded(
            child: RefreshIndicator(
              color: context.c.ink,
              backgroundColor: context.c.bg,
              onRefresh: s.refresh,
              child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 14, 20, 28), children: [
              T('Hello, ${(s.user?.name ?? '').split(' ').first}', size: 20, w: FontWeight.w700, height: 1.2),
              gap12,
              const _SearchPill(),
              gap12,
              const PlaceBar(),
              if (!s.online) const _Strip('No internet. Showing the homes from last time.', Icons.wifi_off_rounded),
              if (s.config.notice.isNotEmpty) _Strip(s.config.notice, Icons.campaign_rounded),
              Head('Categories', action: 'See all', onTap: () => s.explore(cat: 'all')),
              for (var r = 0; r < 2; r++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (var i = r * 3; i < r * 3 + 3; i++) ...[
                      if (i % 3 > 0) gap12,
                      Expanded(child: _CategoryTile(categories[i])),
                    ],
                  ]),
                ),
              _WideTile(categories[6]),
              const SizedBox(height: 16),
              const _Banners(),
              Head(s.everywhere ? 'Homes in Hyderabad' : s.area != null ? 'Homes in ${s.area!.name}' : 'Homes near you', action: 'See all', onTap: () => s.explore(cat: 'all')),
              if (near.isEmpty)
                Box(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const T.b('No homes here right now', align: TextAlign.center),
                    gap4,
                    const Sub('Look a little further or pick another area.', align: TextAlign.center),
                    gap12,
                    Btn('Change place', () => placeSheet(context), ghost: false),
                  ]),
                )
              else
                ListingStrip(near.take(8).toList()),
              Head('Popular areas', action: 'All areas', onTap: () => placeSheet(context)),
              const _Areas(),
              Head('Quick links', action: 'Account', onTap: () => s.setTab(4)),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _Quick('Map', 'pin', () => go(context, const MapPage())),
                gap8,
                _Quick('Saved', 'heart', () => s.setTab(3)),
                gap8,
                _Quick('My posts', 'box', () => s.setTab(2)),
                gap8,
                _Quick('Alerts', 'bell', () => go(context, const NotificationsPage())),
              ]),
              Head('Just posted', action: 'See all', onTap: () {
                s.changeFilter((f) => f
                  ..clear()
                  ..sort = Sort.fresh);
                s.setArea(null);
                s.explore(cat: 'all');
              }),
              ListingStrip(fresh.take(8).toList()),
              gap24,
              const _PostCard(),
            ])),
          ),
        ]),
      ),
    );
  }
}

/// One line of news under the place.
class _Strip extends StatelessWidget {
  const _Strip(this.text, this.icon);
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: context.c.waitSoft, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [Icon(icon, size: 19, color: context.c.waitText), gap8, Expanded(child: T.b(text, size: 13, color: context.c.waitText))]),
      );
}

/// The first thing on Home: search for a home, or post one.
class _SearchPill extends StatelessWidget {
  const _SearchPill();
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.fill,
      borderRadius: BorderRadius.circular(30),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.read.explore(search: true),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 7, 7, 7),
          child: Row(children: [
            Icon(Icons.search_rounded, size: 24, color: c.ink),
            gap8,
            const Expanded(child: T('Where to live?', size: 16, w: FontWeight.w600, lines: 1)),
            gap8,
            Material(
              color: c.bg,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                button: true,
                child: InkWell(
                  onTap: () => startPost(context),
                  child: SizedBox(
                    height: 40,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(children: [Icon(Icons.add_home_rounded, size: 16, color: c.ink), const SizedBox(width: 6), const T.b('Post', size: 13)]),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile(this.cat);
  final Category cat;
  @override
  Widget build(BuildContext context) {
    final n = context.store.live.where((l) => l.cat == cat.id).length;
    return Semantics(
      button: true,
      child: Press(
        child: InkWell(
          onTap: () => context.read.explore(cat: cat.id),
          borderRadius: BorderRadius.circular(14),
          child: Column(children: [
            AspectRatio(aspectRatio: 1.12, child: Shot(cat.photo)),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, child: T.b(cat.label, size: 13, lines: 1)),
            Sub(n == 1 ? '1 home' : '$n homes', size: 12, lines: 1),
          ]),
        ),
      ),
    );
  }
}

/// The seventh category, across the whole width.
class _WideTile extends StatelessWidget {
  const _WideTile(this.cat);
  final Category cat;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Press(
          child: GestureDetector(
            onTap: () => context.read.explore(cat: cat.id),
            child: SizedBox(
              height: 92,
              child: Stack(fit: StackFit.expand, children: [
                Shot(cat.photo),
                DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(colors: [Color(0xD9000000), Color(0x1A000000)]))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(children: [
                    const Icon(Icons.luggage_rounded, color: Colors.white, size: 26),
                    gap12,
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        T(cat.label, size: 16, w: FontWeight.w700, color: Colors.white, lines: 1),
                        const T('Stay for a day. See which days are free.', size: 12.5, color: Colors.white, lines: 1),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Colors.white),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _Quick extends StatelessWidget {
  const _Quick(this.label, this.image, this.onTap);
  final String label, image;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          button: true,
          child: Press(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(14),
              child: Column(children: [
                AspectRatio(aspectRatio: 1, child: Pic(image, pad: 8)),
                const SizedBox(height: 6),
                FittedBox(fit: BoxFit.scaleDown, child: T.b(label, size: 12.5)),
              ]),
            ),
          ),
        ),
      );
}

class _Areas extends StatelessWidget {
  const _Areas();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 116,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: areas.length,
          separatorBuilder: (_, _) => gap12,
          itemBuilder: (context, i) {
            final a = areas[i];
            return SizedBox(
              width: 150,
              child: Semantics(
                button: true,
                child: Press(
                  child: GestureDetector(
                    onTap: () {
                      context.read.setArea(a);
                      context.read.explore(cat: 'all');
                    },
                    child: Stack(fit: StackFit.expand, children: [
                      Shot(a.photo),
                      DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xCC000000)]))),
                      Align(alignment: Alignment.bottomLeft, child: Padding(padding: const EdgeInsets.all(10), child: T.b(a.name, color: Colors.white, lines: 1))),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      );
}

class _PostCard extends StatelessWidget {
  const _PostCard();
  @override
  Widget build(BuildContext context) => Box(
        color: context.c.fill,
        radius: 18,
        pad: const EdgeInsets.all(16),
        onTap: () => startPost(context),
        child: Column(children: [
          const AspectRatio(aspectRatio: 2.1, child: Shot('u32')),
          gap12,
          const T.h2('Have a place to rent out?', align: TextAlign.center),
          gap4,
          const Sub('Post it with photos. It is live for everyone at once.', align: TextAlign.center),
          const SizedBox(height: 14),
          Btn('Post a rental', () => startPost(context)),
        ]),
      );
}

class _Banners extends StatefulWidget {
  const _Banners();
  @override
  State<_Banners> createState() => _BannersState();
}

class _BannersState extends State<_Banners> {
  // Text, link, photo, category, background and text colour: black, white, red.
  static const _items = [
    ('A bed near\nyour office', 'See hostels', 'u07', 'hostel', Color(0xFF111111), Colors.white),
    ('Flats for\nthe family', 'See flats', 'u03', 'flat', Colors.white, Colors.black),
    ('Villas with\nroom to breathe', 'See villas', 'u23', 'villa', Color(0xFFDC1631), Colors.white),
  ];
  final _pages = PageController();
  Timer? _timer;
  int _i = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) return;
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      // Only move while the Home tab is showing.
      if (_pages.hasClients && TickerMode.valuesOf(context).enabled) {
        _pages.animateToPage((_i + 1) % _items.length, duration: const Duration(milliseconds: 600), curve: Curves.easeInOutCubic);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return Column(children: [
      SizedBox(
        height: 104 + 28 * scale,
        child: PageView(
          controller: _pages,
          onPageChanged: (i) => setState(() => _i = i),
          children: [
            for (final b in _items)
              Box(
                radius: 18,
                color: b.$5,
                outline: b.$5 == Colors.white,
                pad: const EdgeInsets.all(10),
                onTap: () => context.read.explore(cat: b.$4),
                child: Row(children: [
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: T(b.$1, align: TextAlign.center, size: 19, w: FontWeight.w700, height: 1.12, color: b.$6))),
                      gap12,
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(child: T.b(b.$2, color: b.$6, lines: 1)),
                        gap4,
                        Icon(Icons.arrow_forward_rounded, size: 16, color: b.$6),
                      ]),
                    ]),
                  ),
                  gap8,
                  Expanded(child: Shot(b.$3, radius: 12)),
                ]),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      ExcludeSemantics(
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < _items.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: i == _i ? 20 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(color: i == _i ? context.c.ink : context.c.line, borderRadius: BorderRadius.circular(3)),
            ),
        ]),
      ),
    ]);
  }
}
