import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'explore.dart';
import 'filters.dart';
import 'listing.dart';

/// Off in tests, which have no network.
bool mapTiles = true;

/// OpenStreetMap streets with the credit its licence asks for.
class CityMap extends StatelessWidget {
  const CityMap({super.key, required this.at, this.zoom = 13, this.still = false, this.layers = const [], this.ctl, this.onMoved, this.onTap});
  final LatLng at;
  final double zoom;
  final bool still;
  final List<Widget> layers;
  final MapController? ctl;
  final ValueChanged<LatLng>? onMoved;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => FlutterMap(
        mapController: ctl,
        options: MapOptions(
          initialCenter: at,
          initialZoom: zoom,
          minZoom: 9,
          maxZoom: 18,
          backgroundColor: context.c.fill,
          interactionOptions: InteractionOptions(flags: still ? InteractiveFlag.none : InteractiveFlag.all & ~InteractiveFlag.rotate),
          onPositionChanged: (p, byHand) => byHand ? onMoved?.call(p.center) : null,
          onTap: (_, _) => onTap?.call(),
        ),
        children: [
          if (mapTiles) TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.hyderabadirentals.hyderabadi_rentals'),
          ...layers,
          Align(
            alignment: Alignment.bottomRight,
            child: Container(color: Colors.white70, padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1), child: const Text('© OpenStreetMap contributors', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 10, color: Colors.black))),
          ),
        ],
      );
}

/// Every match on the map, priced. Tap a price to see the home.
class MapPage extends StatefulWidget {
  const MapPage({super.key});
  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final _ctl = MapController();
  String? _id;
  (double, double)? _centre;

  /// Where the map was moved to by hand, to search there.
  LatLng? _moved;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    final list = s.results, at = s.centre;
    final picked = list.where((l) => l.id == _id).firstOrNull;
    if (_centre != null && _centre != at) WidgetsBinding.instance.addPostFrameCallback((_) => _ctl.move(LatLng(at.$1, at.$2), s.everywhere ? 11 : 13));
    _centre = at;
    Widget disc(Widget w) => Material(color: c.bg, elevation: 3, shape: const CircleBorder(), child: w);
    // The chosen price is drawn last, on top of its neighbours.
    final pins = [...list.where((l) => l.id != _id), ?picked];
    return Scaffold(
      body: Stack(children: [
        CityMap(ctl: _ctl, at: LatLng(at.$1, at.$2), zoom: s.everywhere ? 11 : 13, onMoved: (p) => setState(() => _moved = p), onTap: () => setState(() => _id = null), layers: [
          if (!s.everywhere) ...[
            CircleLayer(circles: [CircleMarker(point: LatLng(at.$1, at.$2), radius: s.radius * 1000, useRadiusInMeter: true, color: const Color(0x14C9400A), borderColor: const Color(0x99C9400A), borderStrokeWidth: 1.5)]),
            CircleLayer(circles: [CircleMarker(point: LatLng(at.$1, at.$2), radius: 8, color: const Color(0xFFC9400A), borderColor: Colors.white, borderStrokeWidth: 3)]),
          ],
          MarkerLayer(markers: [
            for (final l in pins)
              Marker(
                point: LatLng(l.lat, l.lng),
                width: 74,
                height: 44,
                child: Semantics(
                  button: true,
                  label: '${l.title}, ${money(l.rent)}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _id = l.id),
                    child: Center(
                      child: AnimatedScale(
                        scale: l.id == _id ? 1.15 : 1,
                        duration: const Duration(milliseconds: 180),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                          decoration: BoxDecoration(color: l.id == _id ? Palette.light.bad : Colors.black, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white, width: 1.5), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 5, offset: Offset(0, 2))]),
                          child: Text(moneyShort(l.lowest), textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 12, height: 1.15, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Row(children: [
              disc(IconBtn(Icons.arrow_back_rounded, 'Back', () => Navigator.maybePop(context))),
              gap8,
              const Expanded(child: PlaceBar()),
            ]),
          ),
        ),
        const SafeArea(child: Padding(padding: EdgeInsets.only(top: 58), child: FilterBar(onMap: true))),
        if (_moved case final p? when km(p.latitude, p.longitude, at.$1, at.$2) > .5)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(top: 112),
              child: Align(
                alignment: Alignment.topCenter,
                child: Material(
                  color: c.ink,
                  elevation: 4,
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (!served(p.latitude, p.longitude)) return toast(context, outsideText);
                      setState(() => _moved = null);
                      s.setSpot(p.latitude, p.longitude);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.search_rounded, size: 17, color: c.bg), const SizedBox(width: 6), T.b('Search here', size: 13.5, color: c.bg)]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 26,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (child, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .25), end: Offset.zero).animate(a), child: child)),
            child: picked == null
                ? Center(key: const ValueKey('count'), child: Material(elevation: 3, color: c.ink, borderRadius: BorderRadius.circular(20), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: T.b(countOf(list.length, s.shop), size: 13, color: c.bg))))
                : Material(
                    key: ValueKey(picked.id),
                    elevation: 8,
                    color: c.bg,
                    borderRadius: BorderRadius.circular(18),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => go(context, ListingPage(picked.id)),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(children: [
                          SizedBox(width: 92, height: 82, child: Shot(picked.photos.first, radius: 12)),
                          gap12,
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              T('${picked.options.isEmpty ? '' : 'From '}${money(picked.lowest)} ${picked.span}', size: 16, w: FontWeight.w700, lines: 1),
                              T.b(picked.title, size: 13, lines: 1),
                              Sub('${picked.area}, ${picked.category.hasBeds ? '${picked.freeBeds} beds left' : picked.size}', size: 12.5, lines: 1),
                            ]),
                          ),
                          Icon(Icons.chevron_right_rounded, color: c.sub),
                        ]),
                      ),
                    ),
                  ),
          ),
        ),
      ]),
    );
  }
}
