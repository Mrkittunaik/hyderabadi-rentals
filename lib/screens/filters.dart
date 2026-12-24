import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../store.dart';
import '../ui.dart';
import 'days.dart';
import 'explore.dart';

/// One line of dropdowns. Each opens a small box under its own button.
class FilterBar extends StatelessWidget {
  const FilterBar({super.key, this.onMap = false});

  /// On the map the place has its own bar, and buttons need a solid back.
  final bool onMap;

  @override
  Widget build(BuildContext context) {
    final s = context.store, f = s.filter;
    String many(Set<String> v, String name) => v.isEmpty ? name : v.length == 1 ? seatName(v.first) : '$name: ${v.length}';
    final pills = [
      if (!onMap) _Drop('place', s.placeLabel, true, (_) => const PlacePicker(columns: 2), icon: Icons.location_on_rounded, plain: true, footer: false),
      if (!s.everywhere) _Drop('far', 'Within ${s.radius.round()} km', true, (_) => const RadiusPick(), icon: Icons.radar_rounded, plain: true),
      _Drop('type', f.cat == 'all' ? 'Type' : categoryById(f.cat).label, f.cat != 'all', (_) => const _Types()),
      if (!s.shop) _Drop('day', f.day == null ? 'Free on' : fmtDay(f.day!), f.day != null, (_) => const _Day()),
      _Drop('rent', f.rentLabel, f.hasRent, (_) => const _Rent()),
      _Drop('size', many(f.sizes, 'Size'), f.sizes.isNotEmpty, (_) => const _Sizes()),
      if (!s.shop) _Drop('for', f.tenants ?? 'For', f.tenants != null, (_) => const _Tenants()),
      _Drop('space', f.maxSqft > 0 || f.minSqft > 0 ? _spaces.firstWhere((x) => x.$1 == f.minSqft && x.$2 == f.maxSqft, orElse: () => _spaces.first).$3 : 'Space', f.minSqft > 0 || f.maxSqft > 0, (_) => const _Space()),
      _Drop('furnishing', f.furnishing.length == 1 ? furnishName(f.furnishing.first, shop: s.shop) : many(f.furnishing, 'Furnishing'), f.furnishing.isNotEmpty, (_) => const _Furnishing()),
      _Drop('has', many(f.amenities, 'Amenities'), f.amenities.isNotEmpty, (_) => const _Amenities()),
      _Drop('deposit', f.depositMonths == null ? 'Deposit' : _deposits[f.depositMonths]!, f.depositMonths != null, (_) => const _Deposit()),
      _Drop('posted', f.postedDays == null ? 'Posted' : _posted[f.postedDays]!, f.postedDays != null, (_) => const _Posted()),
      _Drop('sort', f.sort == Sort.near ? 'Sort' : f.sort.label, f.sort != Sort.near, (_) => const _SortBy()),
    ];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: onMap ? 16 : 20),
        children: [
          if (f.count > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _Pill('Clear ${f.count}', false, () => s.changeFilter((f) => f.clear()), icon: Icons.close_rounded, arrow: false, solid: onMap, color: context.c.bad),
            ),
          for (final p in pills) Padding(padding: const EdgeInsets.only(right: 8), child: Builder(builder: (c) => _Pill(p.label, p.on && !p.plain, () => _open(c, p), icon: p.icon, solid: onMap))),
        ],
      ),
    );
  }
}

class _Drop {
  const _Drop(this.id, this.label, this.on, this.body, {this.icon, this.plain = false, this.footer = true});
  final String id, label;
  final bool on, plain, footer;
  final WidgetBuilder body;
  final IconData? icon;
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.on, this.onTap, {this.icon, this.arrow = true, this.solid = false, this.color});
  final String label;
  final bool on, arrow, solid;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.c, fg = on ? c.bg : color ?? c.ink;
    return Center(
      child: Semantics(
        button: true,
        selected: on,
        child: Press(
          child: Material(
            color: on ? c.ink : solid ? c.bg : c.fill,
            elevation: solid ? 3 : 0,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 38,
                child: Padding(
                  padding: EdgeInsets.only(left: icon == null ? 14 : 10, right: arrow ? 8 : 14),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[Icon(icon, size: 17, color: icon == Icons.location_on_rounded ? c.bad : fg), gap4],
                    T.b(label, size: 13, color: fg, lines: 1),
                    if (arrow) Icon(Icons.keyboard_arrow_down_rounded, size: 19, color: on ? c.bg : c.sub),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Drops a small box from the button at [anchor]. Tapping outside closes it.
Future<void> _open(BuildContext anchor, _Drop d) {
  FocusManager.instance.primaryFocus?.unfocus();
  final nav = Navigator.of(anchor, rootNavigator: true), top = nav.context.findRenderObject()! as RenderBox, box = anchor.findRenderObject()! as RenderBox;
  final at = box.localToGlobal(Offset.zero, ancestor: top) & box.size;
  return showGeneralDialog<void>(
    context: anchor,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close ${d.label}',
    barrierColor: const Color(0x1F000000),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => CustomSingleChildLayout(delegate: _Under(at), child: _Panel(d)),
    transitionBuilder: (context, a, _, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn);
      if (MediaQuery.disableAnimationsOf(context)) return child;
      // Opens out of the button it belongs to.
      final origin = Alignment((at.center.dx / top.size.width * 2 - 1).clamp(-1.0, 1.0), (at.bottom / top.size.height * 2 - 1).clamp(-1.0, 1.0));
      return FadeTransition(opacity: t, child: ScaleTransition(scale: Tween(begin: .92, end: 1.0).animate(t), alignment: origin, child: child));
    },
  );
}

class _Under extends SingleChildLayoutDelegate {
  const _Under(this.at);
  final Rect at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(maxWidth: min(290, box.maxWidth - 32), minWidth: min(220, box.maxWidth - 32), maxHeight: min(390, max(160, box.maxHeight - at.bottom - 40)));

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(at.left.clamp(16, max(16, size.width - child.width - 16)), at.bottom + 6);

  @override
  bool shouldRelayout(_Under old) => old.at != at;
}

class _Panel extends StatelessWidget {
  const _Panel(this.d);
  final _Drop d;

  @override
  Widget build(BuildContext context) {
    final c = context.c, n = context.store.results.length;
    return Material(
      key: const ValueKey('dropdown'),
      color: c.bg,
      elevation: 12,
      shadowColor: Colors.black54,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Flexible(child: SingleChildScrollView(padding: const EdgeInsets.all(14), child: d.body(context))),
        if (d.footer)
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
            child: Row(children: [
              Expanded(child: Sub(countOf(n, context.store.shop), lines: 1)),
              Btn('Done', () => Navigator.pop(context), small: true),
            ]),
          ),
      ]),
    );
  }
}

/// A line with a tick when chosen.
class _Line extends StatelessWidget {
  const _Line(this.label, this.on, this.onTap, {this.note});
  final String label;
  final String? note;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? c.fill : c.bg,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 42),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(children: [
                Expanded(child: T(label, w: on ? FontWeight.w700 : FontWeight.w500)),
                if (note != null) Sub(note!, size: 12.5),
                SizedBox(width: 26, child: on ? Icon(Icons.check_rounded, size: 19, color: c.ink) : null),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Picks one and closes.
void _set(BuildContext context, void Function(Filter) f) {
  context.read.changeFilter(f);
  Navigator.pop(context);
}

Widget _title(String t, {double top = 0}) => Padding(padding: EdgeInsets.only(top: top, bottom: 8), child: T.b(t, size: 13));
Widget _wrap(List<String> all, Set<String> Function(Filter) of, AppStore s) => Wrap(spacing: 8, runSpacing: 8, children: [
      for (final x in all) ChoiceTag(seatName(x), of(s.filter).contains(x), () => s.changeFilter((f) => of(f).contains(x) ? of(f).remove(x) : of(f).add(x))),
    ]);

class _Types extends StatelessWidget {
  const _Types();
  @override
  Widget build(BuildContext context) {
    final s = context.store, f = s.filter, near = s.nearby;
    return Column(children: [
      _Line('All types', f.cat == 'all', () => _set(context, (f) => f.setCat('all')), note: '${near.length}'),
      for (final k in categoriesOf(s.shop)) _Line(k.label, f.cat == k.id, () => _set(context, (f) => f.setCat(k.id)), note: '${near.where((l) => l.cat == k.id).length}'),
    ]);
  }
}

/// Guest houses that are free on one day.
class _Day extends StatelessWidget {
  const _Day();
  @override
  Widget build(BuildContext context) {
    final f = context.store.filter;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Sub('Guest houses free on this day', align: TextAlign.center),
      DayGrid(full: const {}, chosen: f.day, onTap: (d) => _set(context, (f) => f..setCat('guest') ..day = d)),
      if (f.day != null) Btn('Any day', () => _set(context, (f) => f.day = null), ghost: true),
    ]);
  }
}

class _Rent extends StatelessWidget {
  const _Rent();
  static const _quick = [(0, 10000, 'Under ₹10k'), (10000, 20000, '₹10k to ₹20k'), (20000, 40000, '₹20k to ₹40k'), (40000, Filter.rentTop, 'Over ₹40k')];

  @override
  Widget build(BuildContext context) {
    final s = context.store, f = s.filter, c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      T.b(f.hasRent ? '${money(f.minRent)} to ${f.maxRent >= Filter.rentTop ? 'any' : money(f.maxRent)}' : 'Any rent', align: TextAlign.center),
      SliderTheme(
        data: SliderThemeData(activeTrackColor: c.ink, inactiveTrackColor: c.line, thumbColor: c.ink, overlayColor: c.ink.withValues(alpha: .1), trackHeight: 4),
        // Squared, so low rents get most of the travel.
        child: RangeSlider(
          values: RangeValues(_pos(f.minRent), _pos(f.maxRent)),
          onChanged: (v) => s.changeFilter((f) => f
            ..minRent = min(_rent(v.start), _rent(v.end))
            ..maxRent = max(_rent(v.start), _rent(v.end))),
          semanticFormatterCallback: (v) => money(_rent(v)),
        ),
      ),
      gap4,
      ChoiceGrid(columns: 2, [
        for (final q in _quick)
          ChoiceTag(q.$3, f.minRent == q.$1 && f.maxRent == q.$2, () => s.changeFilter((f) {
                final on = f.minRent == q.$1 && f.maxRent == q.$2;
                f
                  ..minRent = on ? 0 : q.$1
                  ..maxRent = on ? Filter.rentTop : q.$2;
              }), columnsTight: true),
      ]),
    ]);
  }
}

double _pos(int rent) => sqrt((rent / Filter.rentTop).clamp(0.0, 1.0));
int _rent(double v) => (v * v * Filter.rentTop / 500).round() * 500;

class _Sizes extends StatelessWidget {
  const _Sizes();
  @override
  Widget build(BuildContext context) {
    final s = context.store, cat = s.filter.cat;
    if (cat != 'all') return _wrap(categoryById(cat).sizes, (f) => f.sizes, s);
    if (s.shop) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final (i, k) in shopCategories.indexed) ...[_title(k.label, top: i == 0 ? 0 : 14), _wrap(k.sizes, (f) => f.sizes, s)]]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _title('Flats, houses, villas'),
      _wrap(categoryById('flat').sizes, (f) => f.sizes, s),
      _title('Rooms', top: 14),
      _wrap(categoryById('room').sizes, (f) => f.sizes, s),
      _title('Hostels and co-living', top: 14),
      _wrap(categoryById('hostel').sizes, (f) => f.sizes, s),
    ]);
  }
}

class _Tenants extends StatelessWidget {
  const _Tenants();
  @override
  Widget build(BuildContext context) {
    final f = context.store.filter;
    return Column(children: [
      for (final t in tenantTypes)
        _Line(t, t == 'Anyone' ? f.tenants == null : f.tenants == t, () => _set(context, (f) => f.tenants = t == 'Anyone' ? null : t)),
    ]);
  }
}

class _Furnishing extends StatelessWidget {
  const _Furnishing();
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Column(children: [
      for (final t in furnishings)
        _Line(furnishName(t, shop: s.shop), s.filter.furnishing.contains(t), () => s.changeFilter((f) => f.furnishing.contains(t) ? f.furnishing.remove(t) : f.furnishing.add(t))),
    ]);
  }
}

class _Amenities extends StatelessWidget {
  const _Amenities();
  @override
  Widget build(BuildContext context) => _wrap(context.store.shop ? shopAmenityList : amenityList, (f) => f.amenities, context.store);
}

/// Smallest, largest and name, in sq ft.
const _spaces = [(0, 0, 'Any space'), (0, 500, 'Up to 500 sq ft'), (500, 1000, '500 to 1,000 sq ft'), (1000, 2500, '1,000 to 2,500 sq ft'), (2500, 0, 'Over 2,500 sq ft')];

class _Space extends StatelessWidget {
  const _Space();
  @override
  Widget build(BuildContext context) {
    final f = context.store.filter;
    return Column(children: [
      for (final x in _spaces) _Line(x.$3, f.minSqft == x.$1 && f.maxSqft == x.$2, () => _set(context, (f) => f..minSqft = x.$1 ..maxSqft = x.$2)),
    ]);
  }
}

const _deposits = {0: 'No deposit', 1: '1 month', 2: '2 months', 3: '3 months'};

class _Deposit extends StatelessWidget {
  const _Deposit();
  @override
  Widget build(BuildContext context) {
    final f = context.store.filter;
    return Column(children: [
      _Line('Any deposit', f.depositMonths == null, () => _set(context, (f) => f.depositMonths = null)),
      for (final e in _deposits.entries) _Line(e.key == 0 ? e.value : 'Up to ${e.value} rent', f.depositMonths == e.key, () => _set(context, (f) => f.depositMonths = e.key)),
    ]);
  }
}

const _posted = {1: 'Last 24 hours', 3: 'Last 3 days', 5: 'Last 5 days'};

class _Posted extends StatelessWidget {
  const _Posted();
  @override
  Widget build(BuildContext context) {
    final f = context.store.filter;
    return Column(children: [
      _Line('Any time', f.postedDays == null, () => _set(context, (f) => f.postedDays = null)),
      for (final e in _posted.entries) _Line(e.value, f.postedDays == e.key, () => _set(context, (f) => f.postedDays = e.key)),
    ]);
  }
}

class _SortBy extends StatelessWidget {
  const _SortBy();
  @override
  Widget build(BuildContext context) {
    final f = context.store.filter;
    return Column(children: [for (final o in Sort.values) _Line(o.label, f.sort == o, () => _set(context, (f) => f.sort = o))]);
  }
}
