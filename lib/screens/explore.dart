import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../notice.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'filters.dart';
import 'listing.dart';
import 'map.dart';
import 'post.dart';
import 'promo.dart';
import 'rooms.dart';
import 'shell.dart';

/// Homes, with search and filters.
class ExploreTab extends StatelessWidget {
  const ExploreTab({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(body: SafeArea(bottom: false, child: Column(children: [TopBar(), Expanded(child: _Search())])));
}

/// Opens the page for shops, offices and the like, on one kind when [cat] is given.
void openShops(BuildContext context, {String cat = 'all'}) {
  final s = context.read..setShop(true);
  s.changeFilter((f) => f.setCat(cat));
  go(context, const ShopsPage());
}

/// A page of its own for places for a business. Homes come back when it closes.
class ShopsPage extends StatefulWidget {
  const ShopsPage({super.key});
  @override
  State<ShopsPage> createState() => _ShopsPageState();
}

class _ShopsPageState extends State<ShopsPage> {
  late final AppStore _store = context.read;

  @override
  void initState() {
    super.initState();
    _store;
  }

  @override
  void dispose() {
    // After this frame, as the page is still being taken down.
    final s = _store;
    WidgetsBinding.instance.addPostFrameCallback((_) => s.setShop(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Row(children: [
                IconBtn(Icons.arrow_back_rounded, 'Back', () => Navigator.maybePop(context)),
                const Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: T('Shops and business', size: 19, w: FontWeight.w700))),
                Padding(padding: const EdgeInsets.only(left: 4, right: 12), child: Btn('Post', () => startPost(context, shop: true), small: true, icon: Icons.add_business_rounded)),
              ]),
            ),
            const Expanded(child: _Search(shop: true)),
          ]),
        ),
      );
}

class _Search extends StatefulWidget {
  const _Search({this.shop = false});
  final bool shop;
  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _q = TextEditingController();
  final _focus = FocusNode();
  int _seen = 0;

  @override
  void dispose() {
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, f = s.filter;
    if (!widget.shop && s.searchFocus != _seen) {
      _seen = s.searchFocus;
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    }
    final list = s.results, further = s.further;
    void clear() {
      _q.clear();
      s.changeFilter((f) => f
        ..query = ''
        ..clear());
    }

    return Column(children: [
          // Search and dropdowns stay put while the homes scroll.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: TextField(
              controller: _q,
              focusNode: _focus,
              onChanged: (v) => s.changeFilter((f) => f.query = v),
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 15, color: c.ink),
              decoration: InputDecoration(
                hintText: widget.shop ? 'Search area, shop, office' : 'Search area, 2 BHK, hostel',
                hintStyle: TextStyle(fontSize: 15, color: c.sub),
                prefixIcon: Icon(Icons.search_rounded, color: c.ink),
                suffixIcon: f.query.isEmpty
                    ? null
                    : IconBtn(Icons.close_rounded, 'Clear search', () {
                        _q.clear();
                        s.changeFilter((f) => f.query = '');
                      }),
                filled: true,
                fillColor: c.fill,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: c.ink, width: 2)),
              ),
            ),
          ),
          const FilterBar(),
          Expanded(
            child: CustomScrollView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(children: [
                    Expanded(child: Sub('${countOf(list.length, s.shop)}${!s.everywhere && f.query.isEmpty ? ' within ${s.radius.round()} km' : ''}')),
                    TextButton.icon(
                      onPressed: () => go(context, const MapPage()),
                      style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 4)),
                      icon: Icon(Icons.map_outlined, size: 18, color: c.ink),
                      label: const T.b('Map', size: 13),
                    ),
                  ]),
                ),
              ),
              if (list.isEmpty && further.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverToBoxAdapter(
                    child: Empty('pin', s.shop ? 'No places match' : 'No homes match', 'Try a wider distance or fewer filters.', action: 'Show everything', onTap: () {
                      clear();
                      s.showAll();
                    }),
                  ),
                ),
              if (list.isNotEmpty) ListingList(list, bottom: further.isEmpty ? 28 : 0, promos: widget.shop ? const [] : s.promos('explore')),
              if (further.isNotEmpty) ...[
                SliverPadding(padding: EdgeInsets.fromLTRB(20, list.isEmpty ? 0 : 4, 20, 10), sliver: SliverToBoxAdapter(child: T.h2(list.isEmpty ? 'None here, but close by' : 'A little further', align: TextAlign.center))),
                ListingList(further),
              ],
            ]),
          ),
        ]);
  }
}

/// Where the app is looking and how far, with a way to change it.
class PlaceBar extends StatelessWidget {
  const PlaceBar({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return Box(
      outline: true,
      radius: 14,
      pad: const EdgeInsets.fromLTRB(12, 9, 10, 9),
      onTap: () => placeSheet(context),
      child: Row(children: [
        s.place == Place.finding ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: c.ink)) : Icon(Icons.location_on_rounded, size: 21, color: c.bad),
        gap8,
        Expanded(child: T.b(s.placeLabel, lines: 1)),
        if (!s.everywhere && !tight(context)) Tag('Within ${s.radius.round()} km'),
        Icon(Icons.expand_more_rounded, color: c.sub),
      ]),
    );
  }
}

Future<void> placeSheet(BuildContext context) => sheet(context, 'Where are you looking?', (_) => const [PlacePicker()]);

/// How far to look around the chosen place.
class RadiusPick extends StatelessWidget {
  const RadiusPick({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T.b('Within ${s.radius.round()} km', align: TextAlign.center),
      SliderTheme(
        data: SliderThemeData(activeTrackColor: c.ink, inactiveTrackColor: c.line, thumbColor: c.ink, overlayColor: c.ink.withValues(alpha: .1), trackHeight: 4),
        child: Slider(value: s.radius.clamp(1, AppStore.radiusTop), min: 1, max: AppStore.radiusTop, onChanged: (v) => s.setRadius(v.roundToDouble()), semanticFormatterCallback: (v) => '${v.round()} km'),
      ),
      ChoiceGrid(columns: 4, [for (final r in const [2.0, 5.0, 10.0, 25.0]) ChoiceTag('${r.round()} km', s.radius == r, () => s.setRadius(r), columnsTight: true)]),
    ]);
  }
}

/// Choose the phone's position, an area, another city or a point on the map, and how far around it to look.
class PlacePicker extends StatefulWidget {
  const PlacePicker({super.key, this.columns = 3});
  final int columns;
  @override
  State<PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<PlacePicker> {
  final _q = TextEditingController();
  bool _all = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, columns = tight(context) ? 2 : widget.columns, q = _q.text.trim().toLowerCase();
    bool hit(Area a) => a.name.toLowerCase().contains(q);
    final inCity = areas.where(hit).toList(), others = cities.where(hit).toList(), few = q.isEmpty && !_all ? inCity.take(columns * 4 - 1).toList() : inCity;
    // The chosen area always shows.
    if (s.area != null && areas.contains(s.area) && !few.contains(s.area) && q.isEmpty) few.last = s.area!;
    Widget chip(Area a) => ChoiceTag(a.name, s.area == a, () {
          s.setArea(a);
          Navigator.pop(context);
        }, columnsTight: true);
    final note = switch (s.place) {
      Place.denied => 'Location is off for this app. Turn it on, or pick a place below.',
      Place.outside => 'You seem to be outside the cities in the app. Pick a place below.',
      _ => null,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (note != null) ...[
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: c.waitSoft, borderRadius: BorderRadius.circular(12)), child: T.b(note, size: 13, color: c.waitText, align: TextAlign.center)),
        gap12,
      ],
      Btn(s.place == Place.finding ? 'Finding you…' : 'Use my location', s.place == Place.finding ? null : s.locate, icon: Icons.my_location_rounded),
      if (!s.everywhere) ...[gap16, const RadiusPick()],
      gap16,
      AreaSearch(_q, () => setState(() {})),
      gap12,
      if (inCity.isEmpty && others.isEmpty) const Sub('No area with that name. Pick the nearest one, or use the map.', align: TextAlign.center),
      if (few.isNotEmpty) ...[
        const T.b('In Hyderabad', align: TextAlign.center),
        gap8,
        ChoiceGrid(columns: columns, [
          if (q.isEmpty)
            ChoiceTag('Everywhere', s.everywhere, () {
              s.showAll();
              Navigator.pop(context);
            }, columnsTight: true),
          for (final a in few) chip(a),
        ]),
        if (few.length < inCity.length) TextButton(onPressed: () => setState(() => _all = true), child: T.b('Show all ${inCity.length} areas', size: 13)),
      ],
      if (others.isNotEmpty) ...[
        gap12,
        const T.b('Other cities', align: TextAlign.center),
        gap8,
        ChoiceGrid(columns: columns, [for (final a in others) chip(a)]),
      ],
      if (!s.everywhere) ...[gap16, Btn('Done', () => Navigator.pop(context))],
    ]);
  }
}

/// Every area and city, with a search. Gives the chosen one back.
class AreaPicker extends StatefulWidget {
  const AreaPicker({super.key});
  @override
  State<AreaPicker> createState() => _AreaPickerState();
}

class _AreaPickerState extends State<AreaPicker> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase(), columns = tight(context) ? 2 : 3;
    List<Area> hits(List<Area> l) => l.where((a) => a.name.toLowerCase().contains(q)).toList();
    final inCity = hits(areas), others = hits(cities);
    Widget grid(List<Area> l) => ChoiceGrid(columns: columns, [for (final a in l) ChoiceTag(a.name, false, () => Navigator.pop(context, a), columnsTight: true)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AreaSearch(_q, () => setState(() {})),
      gap12,
      grid(inCity),
      if (others.isNotEmpty) ...[gap16, const T.b('Other cities', align: TextAlign.center), gap8, grid(others)],
      if (inCity.isEmpty && others.isEmpty) const Sub('No area with that name. Pick the nearest one, then move the map.', align: TextAlign.center),
    ]);
  }
}

class AreaSearch extends StatelessWidget {
  const AreaSearch(this.ctl, this.onChanged, {super.key});
  final TextEditingController ctl;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      label: 'Search area or city',
      child: TextField(
        controller: ctl,
        onChanged: (_) => onChanged(),
        style: TextStyle(fontSize: 15, color: c.ink),
        decoration: InputDecoration(
          hintText: 'Search area or city',
          hintStyle: TextStyle(fontSize: 15, color: c.sub),
          prefixIcon: Icon(Icons.search_rounded, color: c.ink),
          isDense: true,
          filled: true,
          fillColor: c.fill,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}

double _cardText(BuildContext context) => 72 * MediaQuery.textScalerOf(context).scale(1) + 25;

/// Homes one below another.
class ListingList extends StatelessWidget {
  const ListingList(this.list, {super.key, this.bottom = 28, this.promos = const []});
  final List<Listing> list;

  /// Shown after every fifth home.
  final List<Promo> promos;
  final double bottom;
  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, bottom),
        sliver: SliverList.builder(
          itemCount: list.length,
          // Only the first screenful waits its turn; later ones appear as they are reached.
          itemBuilder: (_, i) {
            final row = ListingRow(list[i]), n = (i + 1) ~/ 5 - 1;
            return Appear(
              key: ValueKey(list[i].id),
              index: i < 5 ? i : 0,
              child: (i + 1) % 5 == 0 && n < promos.length ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [row, gap12, SizedBox(height: 126, child: PromoCard(promos[n], count: true))]) : row,
            );
          },
        ),
      );
}

/// A short, wide card: photo on the left, the main facts on the right.
/// Beds, room numbers and the rest are on the page it opens.
class ListingRow extends StatelessWidget {
  const ListingRow(this.l, {super.key});
  final Listing l;

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, tone = catColor(context, l.cat), beds = l.category.hasBeds, free = l.freeBeds;
    return Press(
      child: Material(
        color: c.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: c.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => go(context, ListingPage(l.id)),
          child: LayoutBuilder(builder: (context, box) {
            final photo = box.maxWidth * (tight(context) ? .32 : .36);
            return Stack(children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: photo,
                child: Stack(fit: StackFit.expand, children: [
                  PhotoReel(l.photos, radius: 0),
                  Align(alignment: Alignment.topLeft, child: SaveBtn(l.id)),
                ]),
              ),
              // The words set the height; the photo fills it.
              Padding(
                padding: EdgeInsets.fromLTRB(photo + 13, 11, 12, 11),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(catIcon(l.cat), size: 15, color: tone),
                    const SizedBox(width: 5),
                    Expanded(child: T.b(l.category.one, size: 12.5, color: tone, lines: 1)),
                    gap4,
                    l.category.daily ? T.b(l.freeOn(s.filter.day ?? s.now()) ? (s.filter.day == null ? 'Free today' : 'Free') : 'Full today', size: 12.5, color: l.freeOn(s.filter.day ?? s.now()) ? c.ok : c.sub, lines: 1) : beds ? T.b(free > 0 ? '$free left' : 'Full', size: 12.5, color: free > 0 ? c.ok : c.sub, lines: 1) : Sub(l.category.shop && l.sqft > 0 ? '${l.sqft} sq ft' : l.size, size: 12.5, lines: 1),
                  ]),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      if (l.options.isNotEmpty) const Sub('From ', size: 12.5),
                      T(money(l.lowest), size: 19, w: FontWeight.w700, height: 1.15, lines: 1),
                      Sub(beds ? ' a bed' : ' ${l.span}', size: 12.5),
                    ]),
                  ),
                  Row(children: [Flexible(child: T.b(l.title, size: 14, lines: 1)), if (l.tick) const Tick(size: 15)]),
                  Row(children: [
                    Icon(Icons.location_on_rounded, size: 14, color: c.bad),
                    const SizedBox(width: 3),
                    Expanded(child: Sub(s.everywhere ? l.area : '${l.area}, ${fmtKm(s.distance(l))}', size: 12.5, lines: 1)),
                  ]),
                ]),
              ),
            ]);
          }),
        ),
      ),
    );
  }
}

/// Homes side by side; exactly two fit between the page margins.
class ListingStrip extends StatelessWidget {
  const ListingStrip(this.list, {super.key});
  final List<Listing> list;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 14) / 2;
        return SizedBox(
          height: w * .95 + _cardText(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, i) => SizedBox(width: w, child: ListingCard(list[i], key: ValueKey(list[i].id))),
          ),
        );
      });
}

class ListingCard extends StatelessWidget {
  const ListingCard(this.l, {super.key});
  final Listing l;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Press(
      child: InkWell(
        onTap: () => go(context, ListingPage(l.id)),
        borderRadius: BorderRadius.circular(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(
            aspectRatio: 1 / .95,
            child: Stack(fit: StackFit.expand, children: [
              PhotoReel(l.photos),
              Align(alignment: Alignment.topRight, child: Padding(padding: const EdgeInsets.all(4), child: SaveBtn(l.id))),
            ]),
          ),
          gap8,
          FittedBox(fit: BoxFit.scaleDown, child: T('${l.options.isEmpty ? '' : 'From '}${money(l.lowest)} ${l.span}', size: 15, w: FontWeight.w700, lines: 1)),
          T.b(l.title, size: 13, lines: 1, align: TextAlign.center),
          Sub(s.everywhere ? l.area : '${l.area}, ${fmtKm(s.distance(l))}', size: 12.5, lines: 1, align: TextAlign.center),
          const Spacer(),
          Center(child: FittedBox(fit: BoxFit.scaleDown, child: l.category.hasBeds ? Tag(l.freeBeds > 0 ? '${l.freeBeds} beds left' : 'Full', tone: l.freeBeds > 0 ? Tone.ok : Tone.soft) : Tag(l.size))),
        ]),
      ),
    );
  }
}

/// White disc with a heart, readable on any photo.
class SaveBtn extends StatelessWidget {
  const SaveBtn(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final s = context.store, on = s.saved.contains(id);
    return IconButton(
      tooltip: on ? 'Remove from saved' : 'Save',
      onPressed: () => s.toggleSaved(id),
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
      icon: Container(
        width: 32,
        height: 32,
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 6)]),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (child, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: child),
          child: Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded, key: ValueKey(on), size: 18, color: on ? Palette.light.bad : Colors.black),
        ),
      ),
    );
  }
}
