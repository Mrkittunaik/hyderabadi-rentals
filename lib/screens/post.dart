import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../notice.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import '../verify.dart';
import 'auth.dart';
import 'listing.dart';
import 'map.dart';
import 'shell.dart';

/// Opens the form, or says when the next post is allowed.
void startPost(BuildContext context, {Listing? copy}) {
  final s = context.read;
  if (s.postsLeft > 0) {
    go(context, PostPage(from: copy));
    return;
  }
  sheet<void>(context, 'All $maxPosts posts used', (ctx) => [
        Sub('You can publish $maxPosts homes every $postDays days. Your next one opens on ${fmtDate(s.nextPostAt!)}.', align: TextAlign.center),
        gap24,
        Btn('OK', () => Navigator.pop(ctx)),
      ]);
}

/// My posts, how many are left, and the way to add one.
class PostTab extends StatelessWidget {
  const PostTab({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, mine = s.mine, left = s.postsLeft, now = s.now();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const TopBar(),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 28), children: [
              const T.h1('My posts', align: TextAlign.center),
              gap16,
              Box(
                radius: 18,
                pad: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  T.h2('$left of $maxPosts posts left', align: TextAlign.center),
                  gap12,
                  StepBars(maxPosts - left, maxPosts),
                  gap12,
                  const Sub('You can publish $maxPosts every $postDays days. Each one stays up for $postDays days, then comes down by itself.', size: 12.5, align: TextAlign.center),
                  gap16,
                  Btn('Post a rental', () => startPost(context), icon: Icons.add_home_rounded),
                ]),
              ),
              gap16,
              if (mine.isEmpty)
                const Column(children: [
                  AspectRatio(aspectRatio: 1.9, child: Shot('u22', radius: 18)),
                  gap16,
                  T.h2('No posts yet', align: TextAlign.center),
                  gap4,
                  Sub('Your homes will show here with the days they have left.', align: TextAlign.center),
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
                      child: Row(children: [
                        SizedBox(width: 72, height: 72, child: Shot(l.photos.first, radius: 12)),
                        gap12,
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            T.b(l.title, lines: 1),
                            Sub('${money(l.rent)} a month, ${l.area}', size: 12.5, lines: 1),
                            const SizedBox(height: 6),
                            l.rented ? const Tag('Rented out', tone: Tone.solid) : Tag.days(l.daysLeft(now)),
                          ]),
                        ),
                        Icon(Icons.chevron_right_rounded, color: context.c.sub),
                      ]),
                    ),
                  ),
            ]),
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
          const Sub('It goes away for good. It still counts towards your 10 posts.', align: TextAlign.center),
          gap24,
          Btn('Delete', () => Navigator.pop(ctx, true), color: ctx.c.bad),
          gap12,
          Btn('Keep it', () => Navigator.pop(ctx), ghost: true),
        ]);
    if (yes != true || !context.mounted) return;
    final s = context.read;
    Navigator.pop(context);
    s.remove(l);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store, l = s.byId(id), now = s.now();
    if (l == null) return const Pg(title: 'Post', children: [Empty('box', 'Post deleted', 'It is no longer in the app.')]);
    final gone = l.expired(now), left = l.daysLeft(now);
    return Pg(
      title: l.title,
      hero: PhotoReel(l.photos, radius: 0, swipe: true, label: l.title, dotsUp: 20),
      bottom: gone ? Btn('Post again', () => startPost(context, copy: l), icon: Icons.refresh_rounded) : Btn(l.rented ? 'Make it available again' : 'Mark as rented', () => s.setRented(l, !l.rented), icon: l.rented ? Icons.undo_rounded : Icons.check_rounded),
      children: [
        Box(
          child: Row(children: [
            Ring(left, postDays),
            gap16,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T.b(gone ? 'Taken down' : l.rented ? 'Hidden, rented out' : 'Live now', size: 16),
                Sub(gone ? 'Ended on ${fmtDate(l.endsAt)}. Post it again to show it.' : 'Comes down by itself on ${fmtDate(l.endsAt)}.'),
              ]),
            ),
          ]),
        ),
        gap16,
        Rows([('Rent', '${money(l.rent)} a month'), ('Deposit', l.deposit == 0 ? 'None' : money(l.deposit)), ('Type', '${l.category.one}, ${l.size}'), ('Area', l.area), ('Contact', '+91 ${l.phone}')]),
        gap16,
        if (!gone && !l.rented) ...[Btn('See it as others do', () => go(context, ListingPage(l.id)), ghost: true, icon: Icons.visibility_rounded), gap12],
        if (!gone) ...[Btn('Edit post', () => go(context, PostPage(from: l, editing: true)), ghost: true, icon: Icons.edit_rounded), gap12],
        Btn('Delete post', () => _delete(context, l), ghost: true, icon: Icons.delete_outline_rounded, color: context.c.bad),
      ],
    );
  }
}

/// Three steps: the home, its photos, and where it is.
class PostPage extends StatefulWidget {
  const PostPage({super.key, this.from, this.editing = false});

  /// Fills the form from an older post.
  final Listing? from;
  final bool editing;
  @override
  State<PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<PostPage> {
  late final Listing? _f = widget.from;
  late final _title = TextEditingController(text: _f?.title), _about = TextEditingController(text: _f?.about), _address = TextEditingController(text: _f?.address);
  late final _rent = TextEditingController(text: _f == null ? '' : '${_f.rent}'), _deposit = TextEditingController(text: _f == null ? '' : '${_f.deposit}');
  late final _upkeep = TextEditingController(text: _f == null || _f.maintenance == 0 ? '' : '${_f.maintenance}');
  late final _phone = TextEditingController(text: _f?.phone ?? context.read.user?.mobile);
  late String _cat = _f?.cat ?? 'flat', _size = _f?.size ?? '1 BHK', _tenants = _f?.tenants ?? 'Anyone', _furnish = _f?.furnishing ?? 'Semi';
  late final _amenities = {...?_f?.amenities};
  late final _photos = [...?_f?.photos];
  late Area _area = _f != null ? areaByName(_f.area) : context.read.area ?? _nearHere();
  late LatLng _at = _f != null ? LatLng(_f.lat, _f.lng) : _start();
  final _map = MapController(), _scroll = GlobalKey();
  int _step = 0;
  bool _busy = false, _finding = false;
  Map<String, String> _e = {};

  @override
  void initState() {
    super.initState();
    // Read from the store now; it cannot be reached while the page is closing.
    _phone;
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
    for (final c in [_title, _about, _address, _rent, _deposit, _upkeep, _phone]) {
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
          ? [?await p.pickImage(source: ImageSource.camera, maxWidth: 1080, maxHeight: 1080, imageQuality: 65)]
          : await p.pickMultiImage(maxWidth: 1080, maxHeight: 1080, imageQuality: 65);
      final room = maxPhotos - _photos.length;
      final added = [for (final x in got.take(room)) 'data:${base64Encode(await x.readAsBytes())}'];
      if (!mounted) return;
      setState(() {
        _photos.addAll(added);
        _e.remove('photos');
      });
      if (got.length > room) toast(context, 'Only $maxPhotos photos fit, so the rest were left out.');
    } catch (_) {
      if (mounted) toast(context, 'Could not open your photos. Check the app’s permission.');
    }
    if (mounted) setState(() => _busy = false);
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
    if (km(p.$1, p.$2, cityLat, cityLng) > cityKm) return toast(context, 'You seem to be outside Hyderabad. Move the map to your place.');
    setState(() {
      _at = LatLng(p.$1, p.$2);
      _area = nearestArea(p.$1, p.$2);
    });
    _map.move(_at, 16);
  }

  Map<String, String> _check() {
    final rent = int.tryParse(_rent.text) ?? 0;
    return switch (_step) {
      0 => {
          if (_title.text.trim().length < 5) 'title': 'Write a short title, 5 letters or more.',
          if (rent < 500) 'rent': 'Enter the monthly rent.',
          if (_deposit.text.isEmpty) 'deposit': 'Enter 0 if there is none.',
        },
      1 => {if (_photos.isEmpty) 'photos': 'Add at least one photo.'},
      _ => {
          if (_address.text.trim().length < 5) 'address': 'Enter the street or a landmark.',
          if (!goodMobile(_phone.text)) 'phone': badMobile,
          if (km(_at.latitude, _at.longitude, cityLat, cityLng) > cityKm) 'map': 'Keep the pin inside Hyderabad.',
        },
    };
  }

  Future<void> _next() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final e = _check();
    setState(() => _e = e);
    if (e.isNotEmpty) return toast(context, e.values.first);
    if (_step < 2) return setState(() => _step++);

    final s = context.read, u = s.user!, now = s.now();
    final l = Listing(
      id: widget.editing ? _f!.id : 'p${now.microsecondsSinceEpoch}',
      ownerId: u.id, ownerName: u.name, phone: _phone.text, cat: _cat, title: _title.text.trim(), about: _about.text.trim(),
      rent: int.parse(_rent.text), deposit: int.parse(_deposit.text), maintenance: int.tryParse(_upkeep.text) ?? 0,
      size: _size, furnishing: _furnish, tenants: _tenants, amenities: amenityList.where(_amenities.contains).toList(), photos: [..._photos],
      area: _area.name, address: _address.text.trim(), lat: _at.latitude, lng: _at.longitude,
      postedAt: widget.editing ? _f!.postedAt : now,
      rented: widget.editing && _f!.rented,
    );
    if (widget.editing) {
      await showResult(context, checking: 'Saving your changes', title: 'Post updated', text: 'It still comes down on ${fmtDate(l.endsAt)}.');
      if (!mounted) return;
      s.edit(l);
      Navigator.pop(context);
      return;
    }
    if (s.postsLeft == 0) return startPost(context);
    await showResult(context, checking: 'Publishing your home', title: 'Your home is live', text: 'It stays up for $postDays days, until ${fmtDate(l.endsAt)}.');
    if (!mounted) return;
    goTab(context, 2);
    s.publish(l);
  }

  void _back() => _step > 0 ? setState(() => _step--) : Navigator.pop(context);

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _step == 0,
        onPopInvokedWithResult: (did, _) => did ? null : _back(),
        child: Pg(
          key: ValueKey(_step),
          title: widget.editing ? 'Edit post' : const ['Your place', 'Photos', 'Location'][_step],
          back: _back,
          bottom: Btn(_step < 2 ? 'Next' : widget.editing ? 'Save changes' : 'Publish for $postDays days', _next),
          children: [
            StepBars(_step + 1, 3),
            gap24,
            ...switch (_step) { 0 => _details(context), 1 => _pictures(context), _ => _where(context) },
          ],
        ),
      );

  Widget _label(String t) => Padding(padding: const EdgeInsets.only(bottom: 8), child: T.b(t, size: 13));

  List<Widget> _details(BuildContext context) => [
        _label('Type'),
        ChoiceGrid(columns: 3, [
          for (final k in categories)
            ChoiceTag(k.one, _cat == k.id, () => setState(() {
                  _cat = k.id;
                  if (!k.sizes.contains(_size)) _size = k.sizes.first;
                }), columnsTight: true),
        ]),
        gap16,
        _label(categoryById(_cat).sizeLabel),
        ChoiceGrid(columns: 2, [for (final z in categoryById(_cat).sizes) ChoiceTag(z, _size == z, () => setState(() => _size = z), columnsTight: true)]),
        gap16,
        Field('Title', _title, hint: 'Bright 2 BHK near metro', error: _e['title']),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Field('Rent a month (₹)', _rent, hint: '15000', digits: 7, error: _e['rent'])),
          gap12,
          Expanded(child: Field('Deposit (₹)', _deposit, hint: '30000', digits: 8, error: _e['deposit'])),
        ]),
        Field('Maintenance a month (₹), if any', _upkeep, hint: '0', digits: 6),
        _label('Who can stay'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tenantTypes) ChoiceTag(t, _tenants == t, () => setState(() => _tenants = t))]),
        gap16,
        _label('Furnishing'),
        ChoiceGrid(columns: 3, [for (final t in furnishings) ChoiceTag(t, _furnish == t, () => setState(() => _furnish = t), columnsTight: true)]),
        gap16,
        _label('What’s included'),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final a in amenityList) ChoiceTag(a, _amenities.contains(a), () => setState(() => _amenities.contains(a) ? _amenities.remove(a) : _amenities.add(a)))]),
        gap16,
        Field('About the place', _about, hint: 'Floor, water, nearby shops, house rules', lines: 4),
      ];

  List<Widget> _pictures(BuildContext context) {
    final c = context.c;
    return [
      Sub('Add up to $maxPhotos photos. The first one is the cover.', size: 15, align: TextAlign.center),
      gap16,
      if (_photos.isNotEmpty) ...[
        AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: AspectRatio(key: ValueKey(_photos.first), aspectRatio: 1.45, child: Shot(_photos.first, radius: 18, label: 'Cover photo'))),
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
                GestureDetector(onTap: () => setState(() => _photos.insert(0, _photos.removeAt(i))), child: Shot(p, radius: 12, label: i == 0 ? 'Cover' : 'Photo ${i + 1}, tap to make it the cover')),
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
      if (_photos.length > 1) ...[gap12, const Sub('Tap a photo to make it the cover.', size: 12.5, align: TextAlign.center)],
    ];
  }

  List<Widget> _where(BuildContext context) => [
        const Sub('Move the map until the pin is on your place.', size: 15, align: TextAlign.center),
        gap16,
        ClipRRect(
          key: _scroll,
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
        _label('Area'),
        ChoiceGrid(columns: tight(context) ? 2 : 3, [for (final a in areas) ChoiceTag(a.name, a == _area, () => _toArea(a), columnsTight: true)]),
        gap16,
        Field('Street or landmark', _address, hint: 'Behind Image Hospital', error: _e['address']),
        Field('Contact number', _phone, hint: '10-digit number', digits: 10, error: _e['phone']),
        const Sub('People looking for a home will see this number and address.', size: 12.5, align: TextAlign.center),
      ];
}
