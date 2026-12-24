import 'dart:math';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../anim.dart';
import '../data.dart';
import '../notice.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'adjust.dart';
import 'auth.dart';
import 'days.dart';
import 'explore.dart';
import 'listing.dart';
import 'map.dart';
import 'plan.dart';
import 'rooms.dart';
import 'shell.dart';
import 'visitors.dart';

/// Opens the form, or says when the next post is allowed.
/// With [shop] it starts on places for a business.
void startPost(BuildContext context, {Listing? copy, bool shop = false}) => context.read.postsLeft > 0 ? go(context, PostPage(from: copy, shop: shop)) : limitSheet(context);

/// Says why nothing more fits, and what can be done.
void limitSheet(BuildContext context) {
  final s = context.read, plans = s.config.plans.isNotEmpty, left = s.postsLeft, most = s.config.maxPosts, more = s.postsElsewhere;
  sheet<void>(context, left > 0 ? '$left of $most places left' : 'All $most places used', (ctx) => [
        Sub(
          '${more > 0 ? '$more ${more == 1 ? 'place' : 'places'} from another account on this phone count too. ' : ''}'
          '${left > 0 ? 'This post needs more. Add fewer rooms, or delete an old post' : 'Delete a post to add another'}${left == 0 && s.nextPostAt != null ? ', or wait until ${fmtDate(s.nextPostAt!)}' : ''}.${plans ? ' A plan gives you more.' : ''}',
          align: TextAlign.center,
        ),
        gap24,
        if (plans) ...[
          Btn('See plans', () {
            Navigator.pop(ctx);
            go(context, const PlanPage());
          }, icon: Icons.workspace_premium_rounded),
          gap12,
        ],
        Btn('OK', () => Navigator.pop(ctx), ghost: plans),
      ]);
}

/// How much of a limit is left, with a bar.
class _Left extends StatelessWidget {
  const _Left(this.icon, this.label, this.left, this.most);
  final IconData icon;
  final String label;
  final int left, most;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Icon(icon, size: 18, color: context.c.ink), gap8, Expanded(child: T.b(label, lines: 1)), gap8, T.b('$left of $most left', color: left == 0 ? context.c.bad : null)]),
        gap8,
        ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: most == 0 ? 1 : ((most - left) / most).clamp(0, 1), color: context.c.ink, backgroundColor: context.c.line, minHeight: 5)),
      ]);
}

/// My posts, how many are left, and the way to add one.
class PostTab extends StatelessWidget {
  const PostTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, mine = s.mine, left = s.postsLeft, now = s.now(), most = s.config.maxPosts, days = s.config.postDays, plan = s.config.plans.firstOrNull;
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
              const T.h1('My posts', align: TextAlign.center),
              gap16,
              Box(
                radius: 18,
                pad: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Left(Icons.home_work_rounded, 'Places', left, most),
                  gap12,
                  Sub(s.hasPlan ? 'Your plan keeps your posts up until ${fmtDate(s.user!.planEnds!)}.' : 'Each post stays up for $days days for free, then comes down by itself.', size: 12.5, align: TextAlign.center),
                  if (s.postsElsewhere > 0) ...[gap4, Sub('${s.postsElsewhere} ${s.postsElsewhere == 1 ? 'post' : 'posts'} from another account on this phone count too.', size: 12.5, align: TextAlign.center)],
                  gap16,
                  Btn('Post a home', () => startPost(context), icon: Icons.add_home_rounded),
                  gap8,
                  Btn('Post a shop or office', () => startPost(context, shop: true), icon: Icons.add_business_rounded),
                  gap12,
                  const Sub('Homes: hostels and PG, rooms, flats, houses, villas, co-living, guest houses. Business: shops, showrooms, offices, mall spaces, godowns, food places.', size: 12.5, align: TextAlign.center),
                ]),
              ),
              gap16,
              if (plan != null && !s.hasPlan) Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 20), child: OfferCard(plan, onTap: () => go(context, const PlanPage()))),
              if (mine.isEmpty)
                const Column(children: [
                  AspectRatio(aspectRatio: 1.9, child: Shot('u22', radius: 18)),
                  gap16,
                  T.h2('No posts yet', align: TextAlign.center),
                  gap4,
                  Sub('Your homes and shops will show here with the days they have left.', align: TextAlign.center),
                ])
              else
                for (final (i, l) in mine.indexed)
                  Appear(
                    key: ValueKey(l.id),
                    index: i,
                    child: Box(
                      outline: true,
                      pad: const EdgeInsets.all(12),
                      onTap: () => go(context, MyPostPage(l.id)),
                      child: Column(children: [
                        Row(children: [
                        SizedBox(width: 72, height: 72, child: Shot(l.photos.first, radius: 12)),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            T.b(l.title, lines: 1),
                            Sub('${l.options.isEmpty ? '' : 'From '}${money(l.lowest)} ${l.span}, ${l.unit.isEmpty ? l.area : 'No. ${l.unit}, ${l.area}'}', size: 12.5, lines: 1),
                            const SizedBox(height: 6),
                            l.hidden != null ? const Tag('Hidden by our team', tone: Tone.bad) : l.rented ? const Tag('Rented out', tone: Tone.solid) : Tag.days(l.daysLeft(now)),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: context.c.sub),
                        ]),
                        gap12,
                        Row(children: [
                          Expanded(child: Btn(l.views == 1 ? '1 visitor' : '${l.views} visitors', () => go(context, VisitorsPage(l.id)), ghost: true, icon: Icons.visibility_rounded)),
                          gap8,
                          Expanded(child: l.expired(now) ? Btn('Post again', () => startPost(context, copy: l), ghost: true, icon: Icons.refresh_rounded) : Btn('Edit', () => go(context, PostPage(from: l, editing: true)), ghost: true, icon: Icons.edit_rounded)),
                        ]),
                      ]),
                    ),
                  ),
            ])),
          ),
        ]),
      ),
    );
  }
}

/// One of my posts: time left, and everything I can do with it.
class MyPostPage extends StatelessWidget {
  const MyPostPage(this.id, {super.key});
  final String id;

  Future<void> _delete(BuildContext context, Listing l) async {
    final yes = await sheet<bool>(context, 'Delete this post?', (ctx) => [
          const Sub('It goes away for good. It still counts towards your posts.', align: TextAlign.center),
          gap24,
          Btn('Delete', () => Navigator.pop(ctx, true), color: ctx.c.bad),
          gap12,
          Btn('Keep it', () => Navigator.pop(ctx), ghost: true),
        ]);
    if (yes != true || !context.mounted) return;
    await _try(context, () => context.read.remove(l));
    if (context.mounted && context.read.byId(id) == null) Navigator.pop(context);
  }

  Future<void> _try(BuildContext context, Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, l = s.byId(id), now = s.now();
    if (l == null) return const Pg(title: 'Post', children: [Empty('box', 'Post deleted', 'It is no longer in the app.')]);
    final gone = l.expired(now), left = l.daysLeft(now);
    return Pg(
      title: l.title,
      hero: PhotoReel(l.photos, radius: 0, swipe: true, label: l.title, dotsUp: 20),
      trailing: gone ? null : IconBtn(Icons.edit_rounded, 'Edit post', () => go(context, PostPage(from: l, editing: true))),
      bottom: gone ? Btn('Post again', () => startPost(context, copy: l), icon: Icons.refresh_rounded) : Btn(l.rented ? 'Make it available again' : 'Mark as rented', () => _try(context, () => s.setRented(l, !l.rented)), icon: l.rented ? Icons.undo_rounded : Icons.check_rounded),
      children: [
        Box(
          child: Row(children: [
            Ring(left, max(left, l.totalDays)),
            gap16,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T.b(gone ? 'Taken down' : l.hidden != null ? 'Hidden by our team' : l.rented ? 'Hidden, rented out' : 'Live now', size: 16),
                Sub(!gone && l.hidden != null ? l.hidden! : gone ? 'Ended on ${fmtDate(l.endsAt)}. Post it again to show it.' : 'Comes down by itself on ${fmtDate(l.endsAt)}.'),
              ]),
            ),
          ]),
        ),
        gap12,
        Row(children: [
          Expanded(child: Box(onTap: () => go(context, VisitorsPage(l.id)), child: Column(children: [T('${l.views}', size: 22, w: FontWeight.w700), const Sub('Visitors', size: 12.5)]))),
          gap12,
          Expanded(child: Box(onTap: () => go(context, VisitorsPage(l.id)), child: Column(children: [T('${l.calls}', size: 22, w: FontWeight.w700), const Sub('Got in touch', size: 12.5, lines: 1)]))),
        ]),
        gap12,
        Btn('See who visited', () => go(context, VisitorsPage(l.id)), ghost: true, icon: Icons.people_alt_rounded),
        gap16,
        if (l.category.daily && !gone) ...[const Head('Days and times'), StayManager(l), gap16],
        if (l.rooms.isNotEmpty) ...[
          SeatLines(
            l,
            owner: true,
            onRoom: gone
                ? null
                : (r) async {
                    final n = await sheet<int>(context, 'Room ${r.no}', (_) => [FreeBeds(r, l.cat)]);
                    if (n == null || n == r.free || !context.mounted) return;
                    await _try(context, () => s.setRooms(l, [for (final x in l.rooms) x.no == r.no ? Room(x.no, x.size, x.total, n) : x]));
                  },
          ),
          if (!gone) ...[gap8, const Sub('Tap a line, then a room, to change its free beds. Everyone sees it at once.', size: 12.5, align: TextAlign.center)],
          gap16,
        ],
        Rows([if (l.rooms.isEmpty) for (final k in l.kinds) (l.options.isEmpty ? 'Rent' : seatName(k.size), '${money(k.rent)} ${l.per}'), ('Deposit', l.deposit == 0 ? 'None' : money(l.deposit)), ('Type', l.category.hasBeds ? l.category.one : '${l.category.one}, ${l.size}'), if (l.building.isNotEmpty) ('Building', l.building), if (l.unit.isNotEmpty) (l.category.unitLabel, l.showUnit ? l.unit : '${l.unit} (only you see it)'), if (!l.category.hasBeds && (l.floor > 0 || l.floors > 0)) ('Floor', l.floorText), if (l.category.hasBeds) ('Free beds', '${l.freeBeds}'), for (final e in extrasFor(l.cat)) if (l.more[e.key] case final v?) (e.key == 'by' ? 'Posted by' : e.label.replaceAll(RegExp(r' \(.*\)$|\?$'), ''), e.show(v)), ('Area', l.area), ('Contact', '+91 ${l.phone}')]),
        gap16,
        if (!gone && !l.rented && l.hidden == null) ...[Btn('See it as others do', () => go(context, ListingPage(l.id)), ghost: true, icon: Icons.visibility_rounded), gap12],
        if (!gone) ...[Btn('Edit post', () => go(context, PostPage(from: l, editing: true)), ghost: true, icon: Icons.edit_rounded), gap12],
        Btn('Delete post', () => _delete(context, l), ghost: true, icon: Icons.delete_outline_rounded, color: context.c.bad),
      ],
    );
  }
}

/// Six short steps: type, number, rent, details, photos and place.
class PostPage extends StatefulWidget {
  const PostPage({super.key, this.from, this.editing = false, this.shop = false});

  /// Fills the form from an older post.
  final Listing? from;
  final bool editing, shop;
  @override
  State<PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<PostPage> {
  late final Listing? _f = widget.from;
  late final _title = TextEditingController(text: _f?.title), _about = TextEditingController(text: _f?.about), _address = TextEditingController(text: _f?.address);
  late final _rent = TextEditingController(text: _f == null ? '' : '${_f.rent}'), _deposit = TextEditingController(text: _f == null ? '' : '${_f.deposit}');
  late final _upkeep = TextEditingController(text: _f == null || _f.maintenance == 0 ? '' : '${_f.maintenance}');
  late final _building = TextEditingController(text: _f?.building), _unit = TextEditingController(text: _f?.unit);
  late int _floor = _f?.floor ?? 0, _floors = _f?.floors ?? 0;
  late List<RoomOption> _options = [...?_f?.options];

  /// Rooms of a hostel, and the rent of a bed for each seater.
  late List<Room> _rooms = [...?_f?.rooms];
  late final _bedRent = {for (final z in categoryById('hostel').sizes) z: TextEditingController(text: _f == null || !_f.category.hasBeds ? '' : _f.kinds.where((k) => k.size == z).map((k) => '${k.rent}').firstOrNull)};
  List<String> get _seats => categoryById('hostel').sizes.where((z) => _rooms.any((r) => r.size == z)).toList();
  late String _in = _f?.checkIn ?? '12:00', _out = _f?.checkOut ?? '11:00';
  late Set<String> _full = _f?.full ?? const {};

  /// The photos as they were picked, for adjusting again.
  final _raw = <String, Uint8List>{};
  late bool _showUnit = _f?.showUnit ?? false;
  late final _phone = TextEditingController(text: _f?.phone ?? context.read.user?.mobile);
  late String _cat = _f?.cat ?? (widget.shop ? 'shop' : 'flat'), _size = _f?.size ?? categoryById(_cat).sizes.first, _tenants = _f?.tenants ?? 'Anyone', _furnish = _f?.furnishing ?? 'Semi';
  /// Answers about the place: chosen ones, and typed ones in their own boxes.
  late final _more = <String, String>{...?_f?.more};
  final _typed = <String, TextEditingController>{};
  TextEditingController _box(String key) => _typed.putIfAbsent(key, () => TextEditingController(text: _more[key]));
  String _answer(Extra e) => e.options.isEmpty ? _box(e.key).text.trim() : e.options.contains(_more[e.key]) ? _more[e.key]! : '';
  late final _amenities = {...?_f?.amenities};
  late final _photos = [...?_f?.photos];
  late Area _area = _f != null ? areaByName(_f.area) : context.read.area ?? _nearHere();
  late LatLng _at = _f != null ? LatLng(_f.lat, _f.lng) : _start();
  /// A new one each time the map page opens, as the old page may still be sliding out.
  MapController _map = MapController();
  int _step = 0;
  bool _busy = false, _finding = false, _ahead = true;
  static const _last = 5;
  static const _titles = ['What is it?', 'Which one?', 'Rent and people', 'More details', 'Photos', 'Location'];
  Map<String, String> _e = {};

  @override
  void initState() {
    super.initState();
    // Read from the store now; it cannot be reached while the page is closing.
    _phone;
    _cat;
    _area;
    _at;
  }

  Area _nearHere() {
    final h = context.read.here;
    return h == null ? areas.first : nearestArea(h.$1, h.$2);
  }

  LatLng _start() {
    final s = context.read, h = s.here;
    return h != null && s.area == null ? LatLng(h.$1, h.$2) : LatLng(_area.lat, _area.lng);
  }

  @override
  void dispose() {
    for (final c in [..._typed.values, ..._bedRent.values, _building, _unit, _title, _about, _address, _rent, _deposit, _upkeep, _phone]) {
      c.dispose();
    }
    _map.dispose();
    super.dispose();
  }

  Future<void> _pick({bool camera = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final p = ImagePicker();
      final got = camera
          ? [?await p.pickImage(source: ImageSource.camera, maxWidth: 2000, maxHeight: 2000, imageQuality: 88)]
          : await p.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 88);
      final room = maxPhotos - _photos.length;
      final raw = [for (final x in got.take(room)) await x.readAsBytes()];
      if (raw.isEmpty) return;
      final done = await _adjust(raw);
      if (!mounted || done == null) return;
      setState(() {
        _photos.addAll(done);
        _e.remove('photos');
      });
      if (got.length > room) toast(context, 'Only $maxPhotos photos fit, so the rest were left out.');
    } catch (_) {
      if (mounted) toast(context, 'Could not open your photos. Check the app’s permission.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens new photos in their frames. Remembers the originals.
  Future<List<String>?> _adjust(List<Uint8List> raw) async {
    final images = [for (final b in raw) await decodePhoto(b)];
    if (!mounted) return null;
    final done = await go<List<String>>(context, AdjustPage(images));
    // The page is still sliding away.
    Future<void>.delayed(const Duration(seconds: 1), () {
      for (final i in images) {
        i.dispose();
      }
    });
    for (final (i, p) in (done ?? const <String>[]).indexed) {
      _raw[p] = raw[i];
    }
    return done;
  }

  Future<void> _photoMenu(int i) async {
    final p = _photos[i], raw = _raw[p];
    final what = await sheet<String>(context, i == 0 ? 'Cover photo' : 'Photo ${i + 1}', (ctx) => [
          AspectRatio(aspectRatio: photoW / photoH, child: Shot(p, radius: 16)),
          gap16,
          if (i > 0) ...[Btn('Make it the cover', () => Navigator.pop(ctx, 'cover'), icon: Icons.star_rounded), gap12],
          if (raw != null) ...[Btn('Adjust', () => Navigator.pop(ctx, 'adjust'), ghost: true, icon: Icons.crop_rounded), gap12],
          Btn('Remove', () => Navigator.pop(ctx, 'remove'), ghost: true, icon: Icons.delete_outline_rounded, color: ctx.c.bad),
        ]);
    if (!mounted || what == null) return;
    if (what == 'cover') setState(() => _photos.insert(0, _photos.removeAt(i)));
    if (what == 'remove') setState(() => _photos.removeAt(i));
    if (what == 'adjust') {
      final done = await _adjust([raw!]);
      if (done != null && mounted) setState(() => _photos[i] = done.first);
    }
  }

  void _toArea(Area a) {
    setState(() {
      _area = a;
      _at = LatLng(a.lat, a.lng);
    });
    _map.move(_at, 15);
  }

  Future<void> _toMe() async {
    setState(() => _finding = true);
    final p = await context.read.locator();
    if (!mounted) return;
    setState(() => _finding = false);
    if (p == null) return toast(context, 'Location is off. Move the map to your place.');
    if (!served(p.$1, p.$2)) return toast(context, '$outsideText Move the map to your place.');
    setState(() {
      _at = LatLng(p.$1, p.$2);
      _area = nearestArea(p.$1, p.$2);
    });
    _map.move(_at, 16);
  }

  Map<String, String> _check() {
    final rent = int.tryParse(_rent.text) ?? 0, hostel = categoryById(_cat).hasBeds;
    return switch (_step) {
      0 => {},
      1 when hostel => {if (_rooms.isEmpty) 'rooms': 'Add at least one room.'},
      1 when !categoryById(_cat).needsUnit => {},
      1 => {if (_unit.text.trim().isEmpty) 'unit': 'Enter the ${categoryById(_cat).unitLabel.toLowerCase()}.'},
      2 => {
          if (_title.text.trim().length < 5) 'title': 'Write a short title, 5 letters or more.',
          if (hostel)
            for (final z in _seats)
              if ((int.tryParse(_bedRent[z]!.text) ?? 0) < 500) z: 'Enter the rent for a ${seatName(z)} bed.'
              else ...{}
          else if (_cat == 'guest' && rent < 100) 'rent': 'Enter the rent for a day.'
          else if (_cat != 'guest' && rent < 500) 'rent': 'Enter the monthly rent.',
          if (_deposit.text.isEmpty) 'deposit': 'Enter 0 if there is none.',
        },
      3 => {for (final e in extrasFor(_cat)) if (e.need && _answer(e).isEmpty) e.key: '${e.options.isEmpty ? 'Enter' : 'Choose'}: ${e.label.toLowerCase()}.' else if (e.digits > 0 && _answer(e).startsWith('0')) e.key: 'Enter a number above zero, or leave it empty.'},
      4 => {if (_photos.isEmpty) 'photos': 'Add at least one photo.'},
      _ => {
          if (_address.text.trim().length < 5) 'address': 'Enter the street or a landmark.',
          if (!goodMobile(_phone.text)) 'phone': badMobile,
          if (!served(_at.latitude, _at.longitude)) 'map': outsideText,
        },
    };
  }

  Future<void> _next() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final e = _check();
    setState(() => _e = e);
    if (e.isNotEmpty) return toast(context, e.values.first);
    // The server checks this again; asking now saves filling in the rest for nothing.
    if (_step <= 1) {
      final s0 = context.read, hostel = categoryById(_cat).hasBeds, was = widget.editing ? _f! : null;
      // Each room of a post with many rooms is one place, like a flat or a shop.
      final own = was == null ? 0 : max(1, was.rooms.length), need = hostel && _step == 1 ? _rooms.length : 1;
      if (need > own && need > s0.postsLeft + own) return limitSheet(context);
    }
    if (_step < _last) return _to(_step + 1);

    final s = context.read, u = s.user!, now = s.now(), cat = categoryById(_cat), days = s.config.postDays;
    final hostel = cat.hasBeds, kinds = [for (final z in hostel ? _seats : const <String>[]) RoomOption(z, int.parse(_bedRent[z]!.text))];
    final l = Listing(
      id: _f?.id ?? '', ownerId: u.id, ownerName: u.name, phone: _phone.text, cat: _cat, title: _title.text.trim(), about: _about.text.trim(),
      rent: hostel ? kinds.first.rent : int.parse(_rent.text), deposit: int.parse(_deposit.text), maintenance: _cat == 'guest' ? 0 : int.tryParse(_upkeep.text) ?? 0,
      size: hostel ? kinds.first.size : _size, furnishing: _furnish, tenants: cat.shop ? 'Anyone' : _tenants, more: {for (final e in extrasFor(_cat)) if (_answer(e).isNotEmpty) e.key: _answer(e)}, amenities: cat.amenities.where(_amenities.contains).toList(), photos: [..._photos],
      area: _area.name, address: _address.text.trim(), lat: _at.latitude, lng: _at.longitude,
      building: _building.text.trim(), checkIn: _in, checkOut: _out, full: _full, unit: hostel || cat.daily ? '' : _unit.text.trim(), showUnit: _showUnit, floor: hostel || cat.daily ? 0 : _floor, floors: _floors, options: hostel ? kinds.skip(1).toList() : _options, rooms: hostel ? _rooms : const [],
      postedAt: now, endsAt: s.hasPlan && s.user!.planEnds!.isAfter(now.add(Duration(days: days))) ? s.user!.planEnds! : now.add(Duration(days: days)),
    );
    final ok = await showWork(
      context,
      scene: Scene.house,
      doing: widget.editing ? 'Fixing up your post' : 'Building your post',
      title: widget.editing ? 'Post updated' : cat.shop ? 'Your place is live' : 'Your home is live',
      text: widget.editing ? 'It still comes down on ${fmtDate(_f!.endsAt)}.' : 'It stays up until ${fmtDate(l.endsAt)}. We’ll remind you before it ends.',
      failed: 'Not posted yet',
      work: (p) => s.publish(l, edit: widget.editing ? _f!.id : null, progress: (v) => p.value = v),
    );
    if (!ok || !mounted) return;
    if (!widget.editing) s.phone.askToRemind();
    widget.editing ? Navigator.pop(context) : goTab(context, 2);
  }

  void _to(int step) => setState(() {
        _ahead = step > _step;
        _step = step;
        _e = {};
        if (step == _last) _map = MapController();
      });
  void _back() => _step > 0 ? _to(_step - 1) : Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    final step = _step, ahead = _ahead, days = context.store.config.postDays, plan = context.store.hasPlan;
    return PopScope(
      canPop: step == 0,
      onPopInvokedWithResult: (did, _) => did ? null : _back(),
      // Pages slide past each other: left when going on, right when going back.
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 380),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, a) {
          final entering = child.key == ValueKey(step), side = (entering ? 1.0 : -1.0) * (ahead ? 1 : -1);
          return SlideTransition(position: Tween(begin: Offset(side, 0), end: Offset.zero).animate(a), child: child);
        },
        child: Pg(
          key: ValueKey(step),
          title: step == 1 && categoryById(_cat).hasBeds ? 'Rooms and beds' : step == 1 && _cat == 'guest' ? 'Days and times' : _titles[step],
          back: _back,
          bottom: Btn(step < _last ? 'Next' : widget.editing ? 'Save changes' : plan ? 'Publish' : days == 1 ? 'Publish for 1 day' : 'Publish for $days days', _next),
          children: [
            StepBars(step + 1, _last + 1),
            gap24,
            ...switch (step) { 0 => _type(context), 1 => _number(context), 2 => _details(context), 3 => _about2(context), 4 => _pictures(context), _ => _where(context) },
          ],
        ),
      ),
    );
  }

  Widget _label(String t, [bool? need]) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Need(t, need));

  void _setCat(Category k) => setState(() {
        _cat = k.id;
        if (!k.sizes.contains(_size)) _size = k.sizes.first;
        _options = _options.where((o) => o.size != _size && k.sizes.contains(o.size)).toList();
      });

  List<Widget> _type(BuildContext context) {
    final shop = categoryById(_cat).shop, kinds = categoriesOf(shop);
    return [
        ChoiceGrid(columns: 2, [
          ChoiceTag('Home', !shop, () => shop ? _setCat(categoryById('flat')) : null, icon: Icons.home_rounded),
          ChoiceTag('Shop or business', shop, () => shop ? null : _setCat(shopCategories.first), icon: Icons.storefront_rounded),
        ]),
        gap8,
        const Sub('Only places to rent. No goods, services or sales.', size: 12.5, align: TextAlign.center),
        gap12,
        for (var r = 0; r < kinds.length; r += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(spacing: 12, children: [
              for (var i = r; i < min(r + 2, kinds.length); i++)
                Expanded(
                  child: _TypeCard(kinds[i], i, _cat == kinds[i].id, () => _setCat(kinds[i]), key: ValueKey(kinds[i].id)),
                ),
            ]),
          ),
        gap4,
        if (categoryById(_cat).hasBeds) const Sub('Next, add your rooms and the beds in each. One post holds them all.', align: TextAlign.center) else _label(categoryById(_cat).sizeLabel, true),
        if (!categoryById(_cat).hasBeds) AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          child: ChoiceGrid(key: ValueKey(_cat), columns: 2, [for (final z in categoryById(_cat).sizes) ChoiceTag(z, _size == z, () => setState(() {
            _size = z;
            _options.removeWhere((o) => o.size == z);
          }), columnsTight: true)]),
        ),
      ];
  }

  Future<void> _room([Room? old]) async {
    final l = await sheet<List<Room>>(context, old == null ? 'Add rooms' : 'Room ${old.no}', (_) => [RoomForm(_rooms, old: old)]);
    if (l != null && mounted) {
      setState(() {
        _rooms = l;
        _e.remove('rooms');
      });
    }
  }

  List<Widget> _hostelRooms(BuildContext context) {
    final c = context.c, tone = catColor(context, _cat), free = _rooms.fold(0, (n, r) => n + r.free), all = _rooms.fold(0, (n, r) => n + r.total);
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: tone.withValues(alpha: .12), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Icon(catIcon(_cat), size: 34, color: tone),
          gap12,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              T.h2(_rooms.isEmpty ? 'No rooms yet' : _rooms.length == 1 ? '1 room' : '${_rooms.length} rooms'),
              Sub(_rooms.isEmpty ? 'Add one, or many of the same kind at once.' : '$free of $all beds free'),
            ]),
          ),
        ]),
      ),
      gap16,
      RoomGrid(
        _rooms,
        cat: _cat,
        onTap: _room,
        last: Semantics(
          button: true,
          label: 'Add rooms',
          excludeSemantics: true,
          child: Box(
            outline: true,
            radius: 13,
            pad: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            onTap: _room,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.add_rounded, size: 26, color: c.ink), const FittedBox(fit: BoxFit.scaleDown, child: T.b('Add', size: 12.5))]),
          ),
        ),
      ),
      if (_e['rooms'] != null) Padding(padding: const EdgeInsets.only(top: 10), child: T.b(_e['rooms']!, size: 12.5, color: c.bad, align: TextAlign.center)),
      if (_rooms.isNotEmpty) ...[gap8, const Sub('Tap a room to change it.', size: 12.5, align: TextAlign.center)],
      gap8,
      Sub('Each room is one place. You have ${context.store.postsLeft} of ${context.store.config.maxPosts} left.', size: 12.5, align: TextAlign.center),
      gap24,
      Field(categoryById(_cat).buildingLabel, _building, need: false, hint: _cat == 'hostel' ? 'Sri Sai Boys Hostel' : 'Lake View Residency', max: 60),
    ];
  }

  List<Widget> _number(BuildContext context) {
    if (categoryById(_cat).hasBeds) return _hostelRooms(context);
    if (_cat == 'guest') {
      return [
        Field('Guest house name', _building, need: false, hint: 'Lake View Guest House', max: 60),
        _label('Times and days'),
        StayEditor(
          checkIn: _in,
          checkOut: _out,
          full: _full,
          onChanged: (i, o, f) => setState(() {
            _in = i;
            _out = o;
            _full = f;
          }),
        ),
      ];
    }
    final k = categoryById(_cat), house = _cat == 'house' || _cat == 'villa';
    return [
      DoorPlate(unit: _unit.text.trim(), floor: _floor, floors: _floors, building: _building.text.trim()),
      gap16,
      Field(k.unitLabel, _unit, need: k.needsUnit, hint: house ? '8-2-120' : _cat == 'flat' ? '302' : '14', max: 12, error: _e['unit'], onChanged: (_) => setState(() => _e.remove('unit'))),
      Field(k.buildingLabel, _building, need: false, hint: _cat == 'mall' ? 'Forum Mall' : 'Lake View Residency', max: 60, onChanged: (_) => setState(() {})),
      if (!house) Counter('Floor', _floor == 0 ? 'Ground' : '$_floor', _floor > 0 ? () => setState(() => _floor--) : null, _floor < 60 ? () => setState(() {
        _floor++;
        if (_floors > 0 && _floors < _floor) _floors = _floor;
      }) : null),
      Counter(house ? 'Floors in the house' : 'Floors in the building', _floors == 0 ? 'Not sure' : '$_floors', _floors > 0 ? () => setState(() {
        _floors--;
        if (_floors < _floor) _floors = 0;
      }) : null, _floors < 60 ? () => setState(() => _floors = max(_floors + 1, _floor)) : null),
      gap8,
      Box(
        pad: const EdgeInsets.fromLTRB(14, 6, 8, 6),
        onTap: () => setState(() => _showUnit = !_showUnit),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.b('Show the ${k.unitLabel.toLowerCase()} to everyone'), Sub(_showUnit ? 'Everyone can see it.' : 'Only you and our team see it.', size: 12.5)])),
          Switch(value: _showUnit, onChanged: (v) => setState(() => _showUnit = v), activeThumbColor: context.c.bg, activeTrackColor: context.c.ink),
        ]),
      ),
    ];
  }

  List<Widget> _details(BuildContext context) => [
        Field('Title', _title, need: true, hint: categoryById(_cat).shop ? 'Corner shop on the main road' : 'Bright 2 BHK near metro', error: _e['title']),
        if (categoryById(_cat).hasBeds) ...[
          for (final z in _seats) Field('${seatName(z)}, rent for a bed (₹)', _bedRent[z]!, need: true, hint: '7000', digits: 7, error: _e[z]),
          Field('Deposit (₹)', _deposit, need: true, hint: '5000', digits: 8, error: _e['deposit']),
        ] else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Field(_cat == 'guest' ? 'Rent a day (₹)' : 'Rent a month (₹)', _rent, need: true, hint: _cat == 'guest' ? '1200' : '15000', digits: 7, error: _e['rent'])),
            gap12,
            Expanded(child: Field('Deposit (₹)', _deposit, need: true, hint: '30000', digits: 8, error: _e['deposit'])),
          ]),
        ..._kinds(context),
        if (_cat != 'guest') Field('Maintenance a month (₹)', _upkeep, need: false, hint: '0', digits: 6),
        if (categoryById(_cat).choosesTenants) ...[
          _label('Who can stay', true),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tenantTypes) ChoiceTag(t, _tenants == t, () => setState(() => _tenants = t))]),
          gap16,
        ],
        _label('Furnishing', true),
        ChoiceGrid(columns: 3, [for (final t in furnishings) ChoiceTag(furnishName(t, shop: categoryById(_cat).shop), _furnish == t, () => setState(() => _furnish = t), columnsTight: true)]),
      ];

  /// The needed answers first, then what can be left out.
  List<Widget> _about2(BuildContext context) => [
        const Sub('Fields with a red star are needed. The rest help people choose you.', align: TextAlign.center),
        gap16,
        for (final e in extrasFor(_cat))
          if (e.options.isEmpty)
            Field(e.label, _box(e.key), need: e.need, hint: e.hint, digits: e.digits, max: 80, error: _e[e.key], onChanged: (_) => _e[e.key] == null ? null : setState(() => _e.remove(e.key)))
          else ...[
            _label(e.label, e.need),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in e.options)
                ChoiceTag(o, _more[e.key] == o, () => setState(() {
                      // A second tap takes back an answer that is not needed.
                      !e.need && _more[e.key] == o ? _more.remove(e.key) : _more[e.key] = o;
                      _e.remove(e.key);
                    })),
            ]),
            if (_e[e.key] != null) Padding(padding: const EdgeInsets.only(top: 6), child: T.b(_e[e.key]!, size: 12.5, color: context.c.bad)),
            gap16,
          ],
        _label('What’s included', false),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final a in categoryById(_cat).amenities) ChoiceTag(a, _amenities.contains(a), () => setState(() => _amenities.contains(a) ? _amenities.remove(a) : _amenities.add(a)))]),
        gap16,
        Field('About the place', _about, need: false, hint: 'Floor, water, nearby shops, house rules', lines: 4),
      ];

  /// Other kinds of room in the same place, each with a price.
  List<Widget> _kinds(BuildContext context) {
    final k = categoryById(_cat), left = k.sizes.where((z) => z != _size && _options.every((o) => o.size != z)).toList(), c = context.c;
    if (_cat != 'flat' && _cat != 'room') return const [];
    return [
      _label('Other room types here', false),
      for (final o in _options)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Pop(
            key: ValueKey(o.size),
            trigger: o.size,
            child: Box(
              pad: const EdgeInsets.fromLTRB(14, 4, 2, 4),
              child: Row(children: [
                Expanded(child: T.b(o.size, lines: 1)),
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: T.b('${money(o.rent)}${o.beds > 0 ? ', ${o.beds} free' : ''}'))),
                IconBtn(Icons.close_rounded, 'Remove ${o.size}', () => setState(() => _options.remove(o)), color: c.sub),
              ]),
            ),
          ),
        ),
      if (left.isNotEmpty)
        Btn(_options.isEmpty ? 'Add a room type and price' : 'Add another', () async {
          final o = await sheet<RoomOption>(context, 'Another room type', (_) => [_KindForm(left)]);
          if (o != null && mounted) setState(() => _options.add(o));
        }, ghost: true, icon: Icons.add_rounded),
      gap16,
    ];
  }

  List<Widget> _pictures(BuildContext context) {
    final c = context.c;
    return [
      Sub('Add up to $maxPhotos photos. The first one is the cover.', size: 15, align: TextAlign.center),
      gap4,
      const Sub('Best size: $photoW × $photoH or larger, taken sideways.', size: 12.5, align: TextAlign.center),
      gap16,
      if (_photos.isNotEmpty) ...[
        AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: AspectRatio(key: ValueKey(_photos.first), aspectRatio: photoW / photoH, child: Shot(_photos.first, radius: 18, label: 'Cover photo'))),
        gap12,
      ],
      GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        children: [
          for (final (i, p) in _photos.indexed)
            Pop(
              key: ValueKey(p),
              trigger: p,
              child: Stack(fit: StackFit.expand, children: [
                GestureDetector(onTap: () => _photoMenu(i), child: Shot(p, radius: 12, label: i == 0 ? 'Cover photo, tap to change' : 'Photo ${i + 1}, tap to change')),
                if (i == 0) const Positioned(left: 6, bottom: 6, child: Tag('Cover', tone: Tone.solid)),
                Positioned(
                  right: 0,
                  top: 0,
                  child: IconButton(
                    tooltip: 'Remove photo',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: () => setState(() => _photos.removeAt(i)),
                    icon: const CircleAvatar(radius: 13, backgroundColor: Colors.black, child: Icon(Icons.close_rounded, size: 16, color: Colors.white)),
                  ),
                ),
              ]),
            ),
          if (_photos.length < maxPhotos)
            Semantics(
              button: true,
              label: 'Add photos',
              child: Box(
                outline: true,
                pad: EdgeInsets.zero,
                radius: 12,
                onTap: _pick,
                child: Center(child: _busy ? SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.4, color: c.ink)) : Icon(Icons.add_photo_alternate_outlined, size: 30, color: c.ink)),
              ),
            ),
        ],
      ),
      if (_e['photos'] != null) Padding(padding: const EdgeInsets.only(top: 10), child: T.b(_e['photos']!, size: 12.5, color: c.bad, align: TextAlign.center)),
      if (_photos.length < maxPhotos) ...[
        gap16,
        Row(children: [
          Expanded(child: Btn('Gallery', _pick, ghost: true, icon: Icons.photo_library_outlined)),
          gap12,
          Expanded(child: Btn('Camera', () => _pick(camera: true), ghost: true, icon: Icons.photo_camera_outlined)),
        ]),
      ],
      if (_photos.isNotEmpty) ...[gap12, const Sub('Tap a photo to adjust it or make it the cover.', size: 12.5, align: TextAlign.center)],
    ];
  }

  List<Widget> _where(BuildContext context) => [
        const Sub('Move the map until the pin is on your place.', size: 15, align: TextAlign.center),
        gap16,
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 230,
            child: Stack(children: [
              CityMap(
                ctl: _map,
                at: _at,
                zoom: 15,
                onMoved: (p) {
                  final a = nearestArea(p.latitude, p.longitude);
                  _at = p;
                  if (a != _area) setState(() => _area = a);
                },
              ),
              // The point of the pin sits on the middle of the map.
              IgnorePointer(child: Center(child: Transform.translate(offset: const Offset(0, -19), child: Icon(Icons.location_on, size: 42, color: Palette.light.bad)))),
            ]),
          ),
        ),
        if (_e['map'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: T.b(_e['map']!, size: 12.5, color: context.c.bad, align: TextAlign.center)),
        gap12,
        Btn(_finding ? 'Finding you…' : 'I’m at the place now', _finding ? null : _toMe, ghost: true, icon: Icons.my_location_rounded),
        gap16,
        _label('Area', true),
        Box(
          pad: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          onTap: () async {
            final a = await sheet<Area>(context, 'Which area?', (_) => const [AreaPicker()]);
            if (a != null && mounted) _toArea(a);
          },
          child: Row(children: [Icon(Icons.location_on_rounded, size: 20, color: context.c.bad), gap8, Expanded(child: T.b(_area.name, size: 15)), const Sub('Change'), Icon(Icons.expand_more_rounded, color: context.c.sub)]),
        ),
        gap16,
        Field('Street or landmark', _address, need: true, hint: 'Behind Image Hospital', error: _e['address']),
        Field('Contact number', _phone, need: true, hint: '10-digit number', digits: 10, error: _e['phone']),
        const Sub('People looking for a place will see this number and address.', size: 12.5, align: TextAlign.center),
      ];
}

/// A photo card for one type. Cards flip in one after another; the chosen one lifts and gets a tick.
class _TypeCard extends StatelessWidget {
  const _TypeCard(this.cat, this.index, this.on, this.onTap, {super.key});
  final Category cat;
  final int index;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c, still = MediaQuery.disableAnimationsOf(context);
    final card = Semantics(
      button: true,
      selected: on,
      child: Press(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: 108,
            padding: EdgeInsets.all(on ? 4 : 0),
            decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(18)),
            child: Stack(fit: StackFit.expand, children: [
              Shot(cat.photo),
              DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xCC000000)]))),
              Align(alignment: Alignment.bottomLeft, child: Padding(padding: const EdgeInsets.all(10), child: FittedBox(fit: BoxFit.scaleDown, child: T.b(cat.one, size: 15, color: Colors.white, lines: 1)))),
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: AnimatedScale(
                    scale: on ? 1 : 0,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutBack,
                    child: const CircleAvatar(radius: 12, backgroundColor: Colors.white, child: Icon(Icons.check_rounded, size: 17, color: Colors.black)),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    if (still) return card;
    final total = 420 + index * 70;
    return TweenAnimationBuilder(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: total),
      curve: Interval(index * 70 / total, 1, curve: Curves.easeOutBack),
      builder: (_, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform(alignment: Alignment.bottomCenter, transform: Matrix4.identity()..setEntry(3, 2, .0012)..rotateX((1 - v) * -1.2), child: child)),
      child: card,
    );
  }
}

class _KindForm extends StatefulWidget {
  const _KindForm(this.sizes);
  final List<String> sizes;
  @override
  State<_KindForm> createState() => _KindFormState();
}

class _KindFormState extends State<_KindForm> {
  final _rent = TextEditingController();
  late String _size = widget.sizes.first;
  String? _error;

  @override
  void dispose() {
    _rent.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ChoiceGrid(columns: 2, [for (final z in widget.sizes) ChoiceTag(z, _size == z, () => setState(() => _size = z), columnsTight: true)]),
        gap16,
        Field('Rent a month (₹)', _rent, hint: '9000', digits: 7, error: _error, onChanged: (_) => _error == null ? null : setState(() => _error = null)),
        gap8,
        Btn('Add', () {
          final n = int.tryParse(_rent.text) ?? 0;
          n < 500 ? setState(() => _error = 'Enter the monthly rent.') : Navigator.pop(context, RoomOption(_size, n));
        }),
      ]);
}
