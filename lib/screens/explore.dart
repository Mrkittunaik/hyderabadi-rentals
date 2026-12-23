import 'package:material_ui/material_ui.dart';

import '../data.dart';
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
    final list = s.results;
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
              if (list.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  sliver: SliverToBoxAdapter(
                    child: Empty('pin', 'No homes match', 'Try a wider distance or fewer filters.', action: 'Show all Hyderabad', onTap: () {
                      clear();
                      s.here = null;
                      s.setArea(null);
                    }),
                  ),
                )
              else
                ListingGrid(list),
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

class ListingGrid extends StatelessWidget {
  const ListingGrid(this.list, {super.key});
  final List<Listing> list;
  @override
  Widget build(BuildContext context) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        sliver: SliverLayoutBuilder(builder: (context, box) {
          final w = (box.crossAxisExtent - 14) / 2;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 14, mainAxisSpacing: 18, mainAxisExtent: w * .95 + _cardText(context)),
            itemCount: list.length,
            itemBuilder: (_, i) => ListingCard(list[i], key: ValueKey(list[i].id)),
          );
        }),
      );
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
          FittedBox(fit: BoxFit.scaleDown, child: T('${money(l.rent)} a month', size: 15, w: FontWeight.w700, lines: 1)),
          T.b(l.title, size: 13, lines: 1, align: TextAlign.center),
          Sub(s.everywhere ? l.area : '${l.area}, ${fmtKm(s.distance(l))}', size: 12.5, lines: 1, align: TextAlign.center),
          const Spacer(),
          Center(child: FittedBox(fit: BoxFit.scaleDown, child: Tag(l.beds > 0 ? '${l.size}, ${l.beds} free' : l.size))),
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
