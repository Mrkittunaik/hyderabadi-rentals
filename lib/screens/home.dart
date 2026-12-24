import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../photos.dart';
import '../santa.dart';
import '../store.dart';
import '../ui.dart';
import 'account.dart';
import 'explore.dart';
import 'map.dart';
import 'plan.dart';
import 'post.dart';
import 'promo.dart';
import 'shell.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final near = s.nearby, fresh = s.newest, kinds = categories;
    return Scaffold(
      // Santa stays on Home, so he never covers a price or a button elsewhere.
      body: Stack(fit: StackFit.expand, children: [
        SafeArea(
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
                      Expanded(child: _CategoryTile(kinds[i])),
                    ],
                  ]),
                ),
              _WideTile(categories[6]),
              const SizedBox(height: 16),
              const _Banners(),
              if (s.guide) const _Guide(),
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
              if (fresh.isEmpty) const Sub('Nothing posted yet. Be the first.', align: TextAlign.center) else ListingStrip(fresh.take(8).toList()),
              gap24,
              const _PostCard(),
              if (s.config.plans.isNotEmpty && !s.hasPlan) Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 4), child: OfferCard(s.config.plans.first, onTap: () => go(context, const PlanPage()))),
              // Kept at the end: homes are what the app is for. These open a page of their own.
              Head('Looking for a shop or office?', action: 'See all', onTap: () => openShops(context)),
              LayoutBuilder(builder: (context, box) {
                final each = tight(context) ? 2 : 3, w = (box.maxWidth - 10 * (each - 1)) / each - .1;
                return Wrap(spacing: 10, runSpacing: 10, children: [for (final k in shopCategories) SizedBox(width: w, height: w, child: _ShopCard(k))]);
              }),
              gap12,
              Btn('Post your shop or office', () => startPost(context, shop: true), ghost: true, icon: Icons.add_business_rounded),
            ])),
          ),
        ]),
        ),
        const SantaLayer(),
      ]),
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
    final n = context.store.liveOf(cat.shop).where((l) => l.cat == cat.id).length;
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
            Sub(countOf(n, cat.shop), size: 12, lines: 1),
          ]),
        ),
      ),
    );
  }
}

/// A square picture card that opens one kind of shop.
class _ShopCard extends StatelessWidget {
  const _ShopCard(this.cat);
  final Category cat;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Press(
          child: GestureDetector(
            onTap: () => openShops(context, cat: cat.id),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: Shot(cat.photo, radius: 0)),
                Container(color: context.c.ink, padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5), child: FittedBox(fit: BoxFit.scaleDown, child: T.b(cat.label, size: 13, color: context.c.bg, lines: 1))),
              ]),
            ),
          ),
        ),
      );
}

/// Three steps for someone new. It goes away for good when closed.
class _Guide extends StatelessWidget {
  const _Guide();
  static const _steps = [(Icons.tune_rounded, 'Pick a place and filters'), (Icons.visibility_rounded, 'Open a home to see photos and rent'), (Icons.call_rounded, 'Call or WhatsApp the owner')];
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Box(
          outline: true,
          pad: const EdgeInsets.fromLTRB(14, 6, 6, 12),
          child: Column(children: [
            Row(children: [const Expanded(child: T.b('How it works', size: 15)), IconBtn(Icons.close_rounded, 'Close', context.read.closeGuide)]),
            for (final (i, x) in _steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8, right: 8),
                child: Row(children: [CircleAvatar(radius: 15, backgroundColor: context.c.ink, child: Icon(x.$1, size: 16, color: context.c.bg)), gap12, Expanded(child: T.b('${i + 1}. ${x.$2}', size: 13.5))]),
              ),
          ]),
        ),
      );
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
  /// Shown until the team adds its own in the dashboard.
  static const _own = [
    Promo('A bed near\nyour office', 'See hostels', 'u07', 'cat:hostel', 'black'),
    Promo('Flats for\nthe family', 'See flats', 'u03', 'cat:flat', 'white'),
    Promo('Villas with\nroom to breathe', 'See villas', 'u23', 'cat:villa', 'red'),
  ];
  List<Promo> _items = _own;
  final _counted = <int>{};

  /// One view for each banner, each time the app is opened.
  void _saw() {
    final p = _items[_i % _items.length];
    if (p.id != 0 && _counted.add(p.id)) context.read.sawPromo(p);
  }
  final _pages = PageController();
  Timer? _timer;
  int _i = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theirs = context.store.promos('home');
    _items = theirs.isEmpty ? _own : theirs;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _saw() : null);
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context) || _items.length < 2) return;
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
          onPageChanged: (i) {
            setState(() => _i = i);
            _saw();
          },
          children: [for (final b in _items) PromoCard(b)],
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
