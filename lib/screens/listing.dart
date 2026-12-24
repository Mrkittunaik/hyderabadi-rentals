import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'days.dart';
import 'explore.dart';
import 'map.dart';
import 'rooms.dart';

Future<void> openLink(BuildContext context, Uri u) async {
  var ok = false;
  try {
    ok = await launchUrl(u, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) toast(context, 'Could not open that on this phone.');
}

const _icons = {
  'Wi-Fi': Icons.wifi_rounded, 'AC': Icons.ac_unit_rounded, 'Food': Icons.restaurant_rounded, 'Parking': Icons.local_parking_rounded, 'Lift': Icons.elevator_rounded, 'Power backup': Icons.bolt_rounded,
  'Water 24x7': Icons.water_drop_rounded, 'Security': Icons.shield_rounded, 'Washing machine': Icons.local_laundry_service_rounded, 'Geyser': Icons.hot_tub_rounded, 'Balcony': Icons.balcony_rounded, 'Near metro': Icons.directions_subway_rounded,
  'Attached bath': Icons.bathtub_rounded, 'Kitchen': Icons.kitchen_rounded, 'Fridge': Icons.kitchen_outlined, 'TV': Icons.tv_rounded, 'CCTV': Icons.videocam_rounded, 'Gym': Icons.fitness_center_rounded, 'Pets allowed': Icons.pets_rounded, 'No curfew': Icons.nightlight_rounded,
};

class ListingPage extends StatelessWidget {
  const ListingPage(this.id, {super.key});
  final String id;

  void _call(BuildContext context, Listing l) {
    if (l.sample) return _sample(context);
    context.read.visited(l, 'call');
    openLink(context, Uri(scheme: 'tel', path: '+91${l.phone}'));
  }

  void _sample(BuildContext context) => toast(context, 'This is an example home, so it has no owner to contact.');
  void _whatsapp(BuildContext context, Listing l, String text) {
    if (l.sample) return _sample(context);
    context.read.visited(l, 'whatsapp');
    openLink(context, Uri.https('wa.me', '/91${l.phone}', {'text': text}));
  }

  Future<void> _visit(BuildContext context, Listing l) async {
    final when = await sheet<String>(context, 'Ask for a visit', (_) => [const _VisitForm()]);
    if (when != null && context.mounted) _whatsapp(context, l, 'Hi ${l.ownerName}, I saw “${l.title}” in ${l.area} on Hyderabadi Rentals. Can I visit on $when?');
  }

  Future<void> _report(BuildContext context, Listing l) async {
    final why = await sheet<String>(context, 'What’s wrong?', (ctx) => [
          for (final r in const ['It’s already rented', 'Not a place to rent', 'Fake photos or details', 'Asked for money before a visit', 'Wrong number', 'Something rude or unsafe'])
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Btn(r, () => Navigator.pop(ctx, r), ghost: true)),
        ]);
    if (why == null || !context.mounted) return;
    try {
      await context.read.report(l, why);
      if (context.mounted) toast(context, 'Thanks. Our team will check it.');
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

  Future<void> _callMe(BuildContext context, Listing l) async {
    if (l.sample) return _sample(context);
    final s = context.read;
    final yes = await sheet<bool>(context, 'Ask for a call?', (ctx) => [
          Sub('${l.ownerName} will see your name and +91 ${s.user?.mobile ?? ''}, and can call you about this place.', align: TextAlign.center),
          gap24,
          Btn('Share my number', () => Navigator.pop(ctx, true), icon: Icons.phone_callback_rounded),
          gap12,
          Btn('Not now', () => Navigator.pop(ctx), ghost: true),
        ]);
    if (yes != true || !context.mounted) return;
    s.visited(l, 'callme');
    toast(context, 'The owner can see your number now.');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, l = s.byId(id), c = context.c, now = s.now();
    if (l == null || l.rented || l.hidden != null || l.expired(now)) {
      return const Pg(title: 'Not available', children: [Empty('box', 'This post is gone', 'It was rented out, taken down or its time ended.')]);
    }
    final at = LatLng(l.lat, l.lng);
    final more = (s.liveOf(l.category.shop)..remove(l))..sort((a, b) {
      double score(Listing o) => (o.cat == l.cat ? 0 : 12) + km(l.lat, l.lng, o.lat, o.lng);
      return score(a).compareTo(score(b));
    });
    return Pg(
      title: l.title,
      hero: PhotoReel(l.photos, radius: 0, swipe: true, label: l.title, dotsUp: 20),
      trailing: IconBtn(s.saved.contains(id) ? Icons.favorite_rounded : Icons.favorite_border_rounded, s.saved.contains(id) ? 'Remove from saved' : 'Save', () => s.toggleSaved(id), color: s.saved.contains(id) ? c.bad : null),
      bottom: _Seen(l, child: Row(children: [
        Expanded(child: Btn('WhatsApp', () => _whatsapp(context, l, 'Hi ${l.ownerName}, is “${l.title}” in ${l.area} still available? I saw it on Hyderabadi Rentals.'), ghost: true, icon: Icons.chat_rounded)),
        gap12,
        Expanded(child: Btn('Call owner', () => _call(context, l), icon: Icons.call_rounded)),
      ])),
      children: [
        Sub('${l.area}${s.everywhere ? '' : ', ${fmtKm(s.distance(l))} away'}', size: 14, align: TextAlign.center),
        gap12,
        T('${l.options.isEmpty ? '' : 'From '}${money(l.lowest)} ${l.span}', size: 26, w: FontWeight.w700, align: TextAlign.center, height: 1.15),
        gap12,
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          CatTag(l.category),
          if (!l.category.hasBeds) Tag(l.size) else Tag(l.freeBeds > 0 ? '${l.freeBeds} beds left' : 'Full now', tone: l.freeBeds > 0 ? Tone.ok : Tone.soft),
          Tag.days(l.daysLeft(now)),
          if (l.sample) const Tag('Example post', tone: Tone.wait),
          if (l.views > 0) Tag(l.views == 1 ? '1 person looked' : '${l.views} people looked', icon: Icons.visibility_rounded),
        ]),
        gap16,
        if (l.category.hasBeds)
          BedPicker(l, onAsk: (what) => _whatsapp(context, l, 'Hi ${l.ownerName}, is $what at “${l.title}” in ${l.area} still free? I saw it on Hyderabadi Rentals.'))
        else
          KeyFacts(l),
        if (l.category.daily) StayPicker(l, onAsk: (day) => _whatsapp(context, l, 'Hi ${l.ownerName}, is “${l.title}” in ${l.area} free on $day? I saw it on Hyderabadi Rentals.')),
        if (l.options.isNotEmpty && !l.category.hasBeds) ...[
          const Head('Room types and prices'),
          Rows([for (final k in l.kinds) (k.size, '${money(k.rent)} ${l.per}')]),
        ],
        const Head('Details'),
        Rows([
          if (l.options.isEmpty && !l.category.hasBeds) ('Rent', '${money(l.rent)} ${l.per}'),
          ('Deposit', l.deposit == 0 ? 'None' : money(l.deposit)),
          if (l.maintenance > 0) ('Maintenance', '${money(l.maintenance)} a month'),
          if (l.category.choosesTenants) ('For', l.tenants),
          if (l.building.isNotEmpty) (l.category.id == 'villa' ? 'Community' : 'Building', l.building),
          if (l.unit.isNotEmpty) (l.category.unitLabel, l.unit),
          if (!l.category.hasBeds && (l.floor > 0 || l.floors > 0)) ('Floor', l.floorText),
          ('Furnishing', furnishName(l.furnishing, shop: l.category.shop)),
          for (final e in extrasFor(l.cat)) if (l.more[e.key] case final v?) (e.key == 'by' ? 'Posted by' : e.label.replaceAll(RegExp(r' \(.*\)$|\?$'), ''), e.show(v)),
          ('Posted', ago(l.postedAt, now)),
          ('Comes down', fmtDate(l.endsAt)),
        ]),
        if (l.amenities.isNotEmpty) ...[
          const Head('What’s included'),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            for (final a in l.amenities)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(12)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(_icons[a] ?? Icons.check_rounded, size: 17, color: c.ink), const SizedBox(width: 6), Flexible(child: T.b(a, size: 13))]),
              ),
          ]),
        ],
        if (l.about.isNotEmpty) ...[const Head('About this place'), T(l.about, align: TextAlign.center, color: c.sub)],
        const Head('Location'),
        Sub(l.address, align: TextAlign.center),
        gap12,
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 190,
            child: CityMap(at: at, zoom: 14.5, still: true, layers: [
              CircleLayer(circles: [CircleMarker(point: at, radius: 260, useRadiusInMeter: true, color: const Color(0x33C9400A), borderColor: const Color(0xFFC9400A), borderStrokeWidth: 2)]),
            ]),
          ),
        ),
        gap12,
        Btn('Directions', () => openLink(context, Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '${l.lat},${l.lng}'})), ghost: true, icon: Icons.directions_rounded),
        const Head('Posted by'),
        Box(
          outline: true,
          child: Row(children: [
            Avatar(l.ownerName, photo: l.ownerPhoto),
            gap12,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Flexible(child: T.b(l.ownerName, size: 15)), if (l.tick) const Tick()]), Sub(l.sample ? 'Example owner' : '${l.ownerRole == 'Agent' ? 'Agent' : 'Owner'}${l.tick ? ', plan member' : ''}', size: 12.5)])),
            gap8,
            Btn('Visit', () => _visit(context, l), small: true, icon: Icons.event_rounded),
          ]),
        ),
        if (!s.isMine(l)) ...[gap12, Btn('Ask the owner to call me', () => _callMe(context, l), ghost: true, icon: Icons.phone_callback_rounded)],
        gap12,
        const Sub('See the place and its papers before you pay anything.', size: 12.5, align: TextAlign.center),
        if (!l.sample && !s.isMine(l)) Center(child: TextButton.icon(onPressed: () => _report(context, l), style: TextButton.styleFrom(minimumSize: const Size(44, 44)), icon: Icon(Icons.flag_outlined, size: 18, color: c.sub), label: T.b('Report this post', size: 13, color: c.sub))),
        if (more.isNotEmpty) ...[Head(l.category.shop ? 'Similar places' : 'Similar homes'), ListingStrip(more.take(6).toList())],
      ],
    );
  }
}

/// Counts one view when the page opens.
class _Seen extends StatefulWidget {
  const _Seen(this.l, {required this.child});
  final Listing l;
  final Widget child;
  @override
  State<_Seen> createState() => _SeenState();
}

class _SeenState extends State<_Seen> {
  @override
  void initState() {
    super.initState();
    context.read.visited(widget.l, 'view');
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _VisitForm extends StatefulWidget {
  const _VisitForm();
  @override
  State<_VisitForm> createState() => _VisitFormState();
}

class _VisitFormState extends State<_VisitForm> {
  int _d = 0, _t = 0;
  static const _times = ['Morning', 'Afternoon', 'Evening'];
  @override
  Widget build(BuildContext context) {
    final n = context.read.now();
    final days = [for (var i = 1; i <= 6; i++) DateTime(n.year, n.month, n.day + i)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Sub('We’ll open WhatsApp with a message to the owner.', align: TextAlign.center),
      gap16,
      ChoiceGrid(columns: 3, [for (final (i, d) in days.indexed) ChoiceTag(fmtDay(d), _d == i, () => setState(() => _d = i), columnsTight: true)]),
      gap16,
      ChoiceGrid(columns: 3, [for (final (i, t) in _times.indexed) ChoiceTag(t, _t == i, () => setState(() => _t = i), columnsTight: true)]),
      gap24,
      Btn('Write message', () => Navigator.pop(context, '${fmtDay(days[_d])}, ${_times[_t].toLowerCase()}')),
    ]);
  }
}
