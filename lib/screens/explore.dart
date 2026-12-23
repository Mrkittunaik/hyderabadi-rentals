import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../notice.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'filters.dart';
import 'listing.dart';
import 'map.dart';
import 'shell.dart';

class ExploreTab extends StatefulWidget {
  const ExploreTab({super.key});
  @override
  State<ExploreTab> createState() => _ExploreTabState();
}

class _ExploreTabState extends State<ExploreTab> {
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
    if (s.searchFocus != _seen) {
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

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const TopBar(),
          // Search and dropdowns stay put while the homes scroll.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: TextField(
              controller: _q,
              focusNode: _focus,
              onChanged: (v) => s.changeFilter((f) => f.query = v),
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 15, color: c.ink),
              decoration: InputDecoration(
                hintText: 'Search area, 2 BHK, hostel',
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
                    Expanded(child: Sub('${list.length == 1 ? '1 home' : '${list.length} homes'}${s.area == null && s.here != null && f.query.isEmpty ? ' within ${s.radius.round()} km' : ''}')),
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
                    child: Empty('pin', 'No homes match', 'Try a wider distance or fewer filters.', action: 'Show all Hyderabad', onTap: () {
                      clear();
                      s.here = null;
                      s.setArea(null);
                    }),
                  ),
                ),
              if (list.isNotEmpty) ListingList(list, bottom: further.isEmpty ? 28 : 0),
              if (further.isNotEmpty) ...[
                SliverPadding(padding: EdgeInsets.fromLTRB(20, list.isEmpty ? 0 : 4, 20, 10), sliver: SliverToBoxAdapter(child: T.h2(list.isEmpty ? 'None here, but close by' : 'A little further', align: TextAlign.center))),
                ListingList(further),
              ],
            ]),
          ),
        ]),
      ),
    );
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
        if (s.area == null && s.here != null && !tight(context)) Tag('Within ${s.radius.round()} km'),
        Icon(Icons.expand_more_rounded, color: c.sub),
      ]),
    );
  }
}

Future<void> placeSheet(BuildContext context) => sheet(context, 'Where are you looking?', (_) => const [PlacePicker()]);

/// Choose between the phone's position with a distance, and an area.
class PlacePicker extends StatelessWidget {
  const PlacePicker({super.key, this.columns = 3});
  final int columns;
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    final note = switch (s.place) {
      Place.denied => 'Location is off for this app. Turn it on, or pick an area below.',
      Place.outside => 'You seem to be outside Hyderabad. Pick an area below.',
      _ => null,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (note != null) ...[
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: c.waitSoft, borderRadius: BorderRadius.circular(12)), child: T.b(note, size: 13, color: c.waitText, align: TextAlign.center)),
        gap12,
      ],
      Btn(s.place == Place.finding ? 'Finding you…' : 'Use my location', s.place == Place.finding ? null : s.locate, icon: Icons.my_location_rounded),
      if (s.here != null && s.area == null) ...[
        gap16,
        const T.b('How far to look', align: TextAlign.center),
        gap8,
        ChoiceGrid(columns: 4, [for (final r in const [2.0, 5.0, 10.0, 25.0]) ChoiceTag('${r.round()} km', s.radius == r, () => s.setRadius(r), columnsTight: true)]),
      ],
      gap16,
      const T.b('Or pick an area', align: TextAlign.center),
      gap8,
      ChoiceGrid(columns: tight(context) ? 2 : columns, [
        ChoiceTag('All Hyderabad', s.everywhere, () {
          s.here = null;
          s.setArea(null);
          Navigator.pop(context);
        }, columnsTight: true),
        for (final a in areas)
          ChoiceTag(a.name, s.area == a, () {
            s.setArea(a);
            Navigator.pop(context);
          }, columnsTight: true),
      ]),
      if (s.here != null && s.area == null) ...[gap16, Btn('Done', () => Navigator.pop(context))],
    ]);
  }
}

double _cardText(BuildContext context) => 72 * MediaQuery.textScalerOf(context).scale(1) + 25;

/// Homes one below another.
class ListingList extends StatelessWidget {
  const ListingList(this.list, {super.key, this.bottom = 28});
  final List<Listing> list;
  final double bottom;
  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, bottom),
        sliver: SliverList.builder(
          itemCount: list.length,
          // Only the first screenful waits its turn; later ones appear as they are reached.
          itemBuilder: (_, i) => Appear(key: ValueKey(list[i].id), index: i < 5 ? i : 0, child: ListingRow(list[i])),
        ),
      );
}

/// A wide card: photos on the left, price and details on the right.
class ListingRow extends StatelessWidget {
  const ListingRow(this.l, {super.key});
  final Listing l;

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c, small = tight(context), kinds = l.kinds, many = kinds.length > 1;
    return Press(
      child: Material(
        color: c.bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => go(context, ListingPage(l.id)),
          child: LayoutBuilder(builder: (context, box) {
            final photo = box.maxWidth * (small ? .34 : .4);
            return Stack(children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: photo,
                child: Stack(fit: StackFit.expand, children: [
                  PhotoReel(l.photos, radius: 0),
                  Align(alignment: Alignment.topLeft, child: Padding(padding: const EdgeInsets.all(3), child: SaveBtn(l.id))),
                ]),
              ),
              // The words set the height; the photo fills it.
              Container(
                constraints: const BoxConstraints(minHeight: 156),
                margin: EdgeInsets.only(left: photo),
                padding: const EdgeInsets.fromLTRB(13, 11, 12, 11),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Tag(l.category.one, tone: Tone.solid)),
                    if (l.freeBeds > 0 && !small) ...[gap4, Flexible(child: Tag('${l.freeBeds} free', tone: Tone.ok))],
                  ]),
                  const SizedBox(height: 7),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                      if (many) const Sub('From ', size: 12.5),
                      T(money(l.lowest), size: 20, w: FontWeight.w700, height: 1.15, lines: 1),
                      Sub(' ${l.per}', size: 12.5),
                    ]),
                  ),
                  T.b(l.title, size: 14, lines: 1),
                  const SizedBox(height: 2),
                  Row(children: [
                    Icon(Icons.location_on_rounded, size: 14, color: c.bad),
                    const SizedBox(width: 3),
                    Expanded(child: Sub(s.everywhere ? l.area : '${l.area}, ${fmtKm(s.distance(l))}', size: 12.5, lines: 1)),
                  ]),
                  const SizedBox(height: 6),
                  if (many)
                    for (final k in kinds.take(4))
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(children: [Expanded(child: Sub(k.size, size: 12.5, lines: 1)), gap4, T.b(money(k.rent), size: 12.5, lines: 1)]),
                      )
                  else
                    Sub([l.size, l.furnishing == 'Semi' ? 'Semi-furnished' : l.furnishing, if (l.floor > 0) 'Floor ${l.floor}'].join(' · '), size: 12.5, lines: 2),
                  if (!many) Sub(l.deposit == 0 ? 'No deposit' : 'Deposit ${money(l.deposit)}', size: 12.5, lines: 1),
                  const SizedBox(height: 2),
                  Sub(l.tenants == 'Anyone' ? 'For anyone' : 'For ${l.tenants.toLowerCase()}', size: 12.5, lines: 1),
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
          FittedBox(fit: BoxFit.scaleDown, child: T('${l.options.isEmpty ? '' : 'From '}${money(l.lowest)} a month', size: 15, w: FontWeight.w700, lines: 1)),
          T.b(l.title, size: 13, lines: 1, align: TextAlign.center),
          Sub(s.everywhere ? l.area : '${l.area}, ${fmtKm(s.distance(l))}', size: 12.5, lines: 1, align: TextAlign.center),
          const Spacer(),
          Center(child: FittedBox(fit: BoxFit.scaleDown, child: Tag(l.freeBeds > 0 ? '${l.category.one}, ${l.freeBeds} free' : l.size))),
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
