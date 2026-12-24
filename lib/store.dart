import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'data.dart';
import 'phone.dart';

class User {
  const User(this.id, this.name, this.mobile, {this.email = '', this.photo = '', this.role = '', this.about = '', this.plan = '', this.planEnds, this.asked = '', this.open = false, this.payOnline = false});
  final String id, name, mobile, email, photo, role, about;

  /// The plan that is on and when it ends, and one that waits for its payment.
  final String plan, asked;
  final DateTime? planEnds;

  /// Owners may see my name and number when I open their home.
  final bool open;

  /// Plans can be paid with UPI, card or bank in the app.
  final bool payOnline;
  factory User.fromJson(Map<String, dynamic> j) => User(j['id'], j['name'], j['mobile'], email: j['email'] ?? '', photo: j['photo'] ?? '', role: j['role'] ?? '', about: j['about'] ?? '', plan: j['plan'] ?? '', asked: j['asked'] ?? '', open: j['open'] ?? false, payOnline: j['payOnline'] ?? false, planEnds: (j['planEnds'] ?? 0) == 0 ? null : DateTime.fromMillisecondsSinceEpoch(j['planEnds']));
}

const roles = ['Looking for a place', 'Owner', 'Agent'];

class Plan {
  const Plan(this.id, this.title, this.name, this.days, this.price, this.was, this.posts, this.rooms);
  final String id, title, name;

  /// How many posts, and rooms in hostels, may be up at a time.
  final int posts, rooms;

  /// [was] is the regular price, zero when there is no offer.
  final int days, price, was;
}

/// Someone who opened my post. [mobile] is there only when they allow it.
class Visitor {
  Visitor.fromJson(Map<String, dynamic> j) : name = j['name'], photo = j['photo'] ?? '', mobile = j['mobile'], times = j['times'], kinds = List<String>.from(j['kinds']), at = DateTime.fromMillisecondsSinceEpoch(j['at']);
  final String name, photo, mobile;
  final int times;
  final List<String> kinds;
  final DateTime at;
}

/// A picture banner or ad made in the dashboard.
class Promo {
  const Promo(this.title, this.button, this.photo, this.link, this.look, {this.id = 0, this.ad = false, this.place = 'home'});
  final int id;
  final bool ad;
  final String title, button, photo, link, look, place;
  factory Promo.fromJson(Map<String, dynamic> j) => Promo(j['title'], j['button'], j['photo'], j['link'], j['look'], id: j['id'], ad: j['kind'] == 'ad', place: j['place']);
}

/// One online payment that was started. [state] is new, open, closed, failed, paid or refunded.
class Payment {
  Payment.fromJson(Map<String, dynamic> j)
      : id = j['id'], title = j['title'], price = j['price'], days = j['days'], state = j['state'], method = j['method'] ?? '', note = j['note'] ?? '', refunded = j['refunded'] ?? 0, tries = j['tries'] ?? 0, at = DateTime.fromMillisecondsSinceEpoch(j['at']);
  final String id, title, state, method, note;
  final int price, days, refunded, tries;
  final DateTime at;
  bool get paid => state == 'paid';
}

typedef PastPlan = ({String title, int price, String source, DateTime starts, DateTime ends});

typedef Visitors = ({int views, int calls, int hidden, List<Visitor> people});

/// A version of the app that can be downloaded.
class Release {
  const Release(this.version, this.build, this.notes, this.size, this.sha256);
  final String version, notes, sha256;
  final int build, size;
}

/// Rules and messages set in the admin dashboard.
class Config {
  Config([Map<String, dynamic> j = const {}])
      : postDays = j['postDays'] ?? 7,
        maxPosts = j['maxPosts'] ?? 3,
        freePosts = j['freePosts'] ?? 3,
        freeRooms = j['freeRooms'] ?? 5,
        examples = j['examples'] ?? true,
        notice = j['notice'] ?? '',
        supportPhone = j['supportPhone'] ?? '',
        minBuild = j['minBuild'] ?? 0,
        promos = [for (final p in j['banners'] ?? const []) Promo.fromJson(p)],
        payLink = j['payLink'] ?? '',
        upi = j['upi'] ?? '',
        upiName = j['upiName'] ?? '',
        plans = [for (final p in j['plans'] ?? const []) Plan(p['id'], p['title'], p['name'], p['days'], p['price'], p['was'], p['posts'], p['rooms'])],
        release = j['release'] == null ? null : Release(j['release']['version'], j['release']['build'], j['release']['notes'], j['release']['size'], j['release']['sha256'] ?? '');
  final int postDays, maxPosts, freePosts, freeRooms, minBuild;
  final bool examples;
  final String notice, supportPhone, upi, upiName, payLink;
  final List<Plan> plans;
  final List<Promo> promos;
  final Release? release;
}

enum Sort { near('Nearest'), fresh('Newest'), low('Lowest rent'), high('Highest rent'); const Sort(this.label); final String label; }

/// What Explore and the map are showing.
class Filter {
  static const rentTop = 200000;
  String cat = 'all', query = '';
  int minRent = 0, maxRent = rentTop;
  String? tenants;
  final sizes = <String>{}, furnishing = <String>{}, amenities = <String>{};

  /// Largest deposit, in months of rent.
  int? depositMonths;

  /// Oldest post, in days.
  int? postedDays;

  /// Smallest and largest space in sq ft; zero for no limit.
  int minSqft = 0, maxSqft = 0;

  /// Guest houses that are free on this day.
  DateTime? day;
  Sort sort = Sort.near;

  bool get hasRent => minRent > 0 || maxRent < rentTop;
  String get rentLabel => !hasRent
      ? 'Rent'
      : minRent == 0
          ? 'Under ${moneyShort(maxRent)}'
          : maxRent >= rentTop
              ? 'Over ${moneyShort(minRent)}'
              : '${moneyShort(minRent)} to ${moneyShort(maxRent)}';

  /// How many dropdowns are in use.
  int get count => [cat != 'all', hasRent, sizes.isNotEmpty, tenants != null, furnishing.isNotEmpty, amenities.isNotEmpty, depositMonths != null, postedDays != null, minSqft > 0 || maxSqft > 0, day != null, sort != Sort.near].where((x) => x).length;

  /// Sizes that the new type does not have are dropped.
  void setCat(String id) {
    cat = id;
    if (id != 'guest') day = null;
    if (id != 'all') sizes.removeWhere((z) => !categoryById(id).sizes.contains(z));
  }

  void clear() {
    cat = 'all';
    minRent = 0;
    maxRent = rentTop;
    tenants = null;
    depositMonths = postedDays = null;
    minSqft = maxSqft = 0;
    day = null;
    sizes.clear();
    furnishing.clear();
    amenities.clear();
    sort = Sort.near;
  }

  bool allows(Listing l, DateTime now) =>
      (cat == 'all' || l.cat == cat) &&
      (day == null || l.category.daily && l.freeOn(day!)) &&
      // Rent by the day and by the month are not compared.
      (cat != 'all' || !hasRent || !l.category.daily) &&
      // One kind of room must fit both the rent and the size.
      l.kinds.any((k) => k.rent >= minRent && (maxRent >= rentTop || k.rent <= maxRent) && (sizes.isEmpty || sizes.contains(k.size) && (l.rooms.isEmpty || k.beds > 0))) &&
      (tenants == null || l.tenants == tenants || l.tenants == 'Anyone') &&
      (furnishing.isEmpty || furnishing.contains(l.furnishing)) &&
      amenities.every(l.amenities.contains) &&
      (depositMonths == null || l.deposit <= l.rent * depositMonths!) &&
      (minSqft == 0 || l.sqft >= minSqft) &&
      (maxSqft == 0 || l.sqft > 0 && l.sqft <= maxSqft) &&
      (postedDays == null || now.difference(l.postedAt) <= Duration(days: postedDays!));
}

/// A search somebody makes again and again, to tell them about new matches.
class Habit {
  Habit(this.filter, this.shop, this.at, this.radius, {this.times = 1});
  final Map<String, dynamic> filter;
  final bool shop;
  final (double, double)? at;
  final double radius;
  int times;

  /// The parts of a search that say what someone wants. Null when they are only looking around.
  static Habit? of(Filter f, bool shop, (double, double)? at, double radius) {
    final m = {
      if (f.cat != 'all') 'cat': f.cat,
      if (f.minRent > 0) 'min': f.minRent,
      if (f.maxRent < Filter.rentTop) 'max': f.maxRent,
      'for': ?f.tenants,
      if (f.sizes.isNotEmpty) 'sizes': f.sizes.toList()..sort(),
      if (f.furnishing.isNotEmpty) 'furnishing': f.furnishing.toList()..sort(),
      if (f.amenities.isNotEmpty) 'amenities': f.amenities.toList()..sort(),
      'deposit': ?f.depositMonths,
      if (f.minSqft > 0) 'minSqft': f.minSqft,
      if (f.maxSqft > 0) 'maxSqft': f.maxSqft,
      if (f.sort == Sort.low) 'low': true,
    };
    return m.isEmpty ? null : Habit(m, shop, at, radius);
  }

  /// To a tenth of a degree or so, so moving a few streets is the same search.
  String get key => jsonEncode([filter, shop, at == null ? null : [(at!.$1 * 50).round(), (at!.$2 * 50).round()]]);

  Filter get _filter {
    List<String> l(String k) => (filter[k] as List?)?.cast<String>() ?? const [];
    return Filter()
      ..cat = filter['cat'] ?? 'all'
      ..minRent = filter['min'] ?? 0
      ..maxRent = filter['max'] ?? Filter.rentTop
      ..tenants = filter['for']
      ..sizes.addAll(l('sizes'))
      ..furnishing.addAll(l('furnishing'))
      ..amenities.addAll(l('amenities'))
      ..depositMonths = filter['deposit']
      ..minSqft = filter['minSqft'] ?? 0
      ..maxSqft = filter['maxSqft'] ?? 0;
  }

  bool fits(Listing l, DateTime now) => l.category.shop == shop && (at == null || km(at!.$1, at!.$2, l.lat, l.lng) <= radius) && _filter.allows(l, now);
  Map<String, dynamic> toJson() => {'f': filter, 's': shop, 'a': at == null ? null : [at!.$1, at!.$2], 'r': radius, 'n': times};
  factory Habit.fromJson(Map<String, dynamic> j) => Habit(j['f'], j['s'], j['a'] == null ? null : (j['a'][0], j['a'][1]), (j['r'] as num).toDouble(), times: j['n']);
}

enum Place { unknown, finding, found, denied, outside }

/// The phone's position, or null when it is off or refused.
Future<(double, double)?> devicePosition() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
    Position at;
    try {
      // Long enough to answer Google's own question about location accuracy.
      at = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 45)));
    } catch (_) {
      // Refused there, or too slow: the phone's own GPS, then the last place it knew.
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
      try {
        at = await Geolocator.getCurrentPosition(locationSettings: AndroidSettings(accuracy: LocationAccuracy.high, forceLocationManager: true, timeLimit: const Duration(seconds: 20)));
      } catch (_) {
        final last = await Geolocator.getLastKnownPosition(forceAndroidLocationManager: true);
        if (last == null) return null;
        at = last;
      }
    }
    return (at.latitude, at.longitude);
  } catch (_) {
    return null;
  }
}

/// All app state. The server holds accounts and posts; the last answer is kept on the phone for a quick start.
class AppStore extends ChangeNotifier {
  AppStore({this.prefs, Api? api, this.locator = devicePosition, this.phone = const Phone.none(), DateTime Function()? clock}) : api = api ?? Api(), _clock = clock ?? DateTime.now {
    samples = sampleListings(now());
    _load();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      sweep();
      if (++_minutes % 3 == 0 || !online) refresh();
    });
  }

  final SharedPreferences? prefs;
  final Api api;
  final Future<(double, double)?> Function() locator;

  /// Reminders and the code of this phone.
  final Phone phone;
  final DateTime Function() _clock;
  Duration _skew = Duration.zero;

  /// The server's time, so a phone with a wrong clock still sees the right posts.
  DateTime now() => _clock().add(_skew);
  late final Timer _tick;
  int _minutes = 0;

  late final List<Listing> samples;
  List<Listing> _homes = [], _mine = [];
  Config config = Config();
  final notes = <Note>[];
  final saved = <String>{};
  final _told = <String>{};
  User? user;
  bool dark = false;
  int tab = 0, searchFocus = 0;

  /// False after the last try to reach the server failed.
  bool online = true;

  /// Set when the server ended the login, for example after a password reset.
  String? endedBecause;

  // ---- server ----

  Release? get update => (config.release?.build ?? 0) > appBuild ? config.release : null;
  bool get mustUpdate => update != null && config.minBuild > appBuild;

  void _take(Map<String, dynamic> j) {
    if (j['now'] != null) {
      final d = DateTime.fromMillisecondsSinceEpoch(j['now']).difference(_clock());
      _skew = d.abs() > const Duration(minutes: 2) ? d : Duration.zero;
    }
    if (j['config'] != null) config = Config(j['config']);
    final had = user?.planEnds, asked = user?.asked ?? '';
    if (j['user'] != null) user = User.fromJson(j['user']);
    if (!_starting && asked.isNotEmpty && user?.planEnds != null && user!.planEnds != had) {
      _note(Note('Your plan is on until ${fmtDate(user!.planEnds!)}. Your posts stay up and you have the blue tick.', now(), pic: 'shield'));
    }
    if (j['homes'] != null) _homes = [for (final h in j['homes']) Listing.fromJson(h)];
    if (j['mine'] != null) {
      final before = {for (final l in _mine) l.id: l.calls};
      _mine = [for (final h in j['mine']) Listing.fromJson(h)];
      if (!_starting) {
        for (final l in _mine) {
          if (l.calls > (before[l.id] ?? l.calls)) _note(Note('Someone got in touch about “${l.title}”. See who in Visitors.', now(), listingId: l.id));
        }
      }
      postsLeft = j['left'];
      postsElsewhere = j['elsewhere'] ?? 0;
      roomsLeft = j['roomsLeft'] ?? 5;
      maxRooms = j['limits']?['rooms'] ?? 5;
      nextPostAt = j['nextAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['nextAt']);
    }
    online = true;
    if (j['homes'] != null) prefs?.setString('sync', jsonEncode({...j}..remove('token')..remove('now')));
    if (!_starting && j['homes'] != null) _match();
    if (!_starting && j['mine'] != null) _remind();
    sweep();
  }

  /// Gets the newest homes and settings. Quiet when there is no internet.
  Future<void> refresh() async {
    final who = api.token;
    try {
      final j = await api.call('GET', who == null ? 'config' : 'sync');
      if (api.token != who) return;
      _take(who == null ? {'config': j} : j);
    } on ApiError catch (e) {
      if (api.token != who) return;
      if (who != null && (e.status == 401 || e.status == 403)) {
        endedBecause = e.message;
        _forget();
      } else {
        online = false;
        notifyListeners();
      }
    }
  }

  // ---- account ----

  Future<void> signUp(String name, String mobile, String password) => _enter('signup', {'name': name, 'mobile': mobile, 'password': password});
  Future<void> logIn(String mobile, String password) => _enter('login', {'mobile': mobile, 'password': password});

  Future<void> _enter(String path, Map<String, dynamic> body) async {
    final j = await api.call('POST', path, body);
    api.token = j['token'];
    prefs?.setString('token', j['token']);
    tab = 0;
    notes.clear();
    endedBecause = null;
    _own(User.fromJson(j['user']));
    if (path == 'signup') notes.add(Note('Welcome to Hyderabadi Rentals. Post a home or find one near you.', now(), pic: 'shield'));
    _take(j);
  }

  /// Loads what this phone keeps for one person.
  void _own(User u) {
    user = u;
    saved
      ..clear()
      ..addAll(prefs?.getStringList('saved_${u.id}') ?? const []);
    _told
      ..clear()
      ..addAll(prefs?.getStringList('told_${u.id}') ?? const []);
    _habits.clear();
    _seenHomes.clear();
    _alerts.clear();
    try {
      final j = jsonDecode(prefs?.getString('habits_${u.id}') ?? '{}') as Map<String, dynamic>;
      for (final h in j['habits'] ?? const []) {
        final x = Habit.fromJson(h);
        _habits[x.key] = x;
      }
      _seenHomes.addAll((j['seen'] as List?)?.cast<String>() ?? const []);
      _alerts.addAll((j['alerts'] as List?)?.cast<int>() ?? const []);
    } catch (_) {}
  }

  void logout() {
    api.call('POST', 'logout').ignore();
    _forget();
  }

  void _forget() {
    api.token = null;
    user = null;
    _homes = [];
    _mine = [];
    phone.remind(const []);
    prefs?.remove('token');
    prefs?.remove('sync');
    notifyListeners();
  }

  /// [photo] is new JPG bytes, or empty bytes to take the photo away.
  Future<void> updateProfile({String? name, String? email, String? role, String? about, Uint8List? photo, bool? open, String? current, String? password}) async {
    final pic = photo == null ? null : photo.isEmpty ? '' : await api.photo(photo);
    _take(await api.call('PATCH', 'me', {'name': ?name, 'email': ?email, 'role': ?role, 'about': ?about, 'photo': ?pic, 'open': ?open, 'current': ?current, 'password': ?password}));
    // Brings the new name and photo to their own posts.
    if (pic != null || name != null) refresh();
  }

  // ---- place ----

  Place place = Place.unknown;
  (double, double)? here;

  /// A chosen area wins over the phone's position.
  Area? area;

  /// A place picked on the map; wins over both.
  (double, double)? spot;
  static const radiusTop = 40.0;
  double radius = 5;

  Future<void> locate() async {
    place = Place.finding;
    notifyListeners();
    final p = await locator();
    here = null;
    if (p == null) {
      place = Place.denied;
    } else if (!served(p.$1, p.$2)) {
      place = Place.outside;
    } else {
      place = Place.found;
      here = p;
      area = null;
      spot = null;
    }
    notifyListeners();
  }

  void setArea(Area? a) {
    area = a;
    spot = null;
    notifyListeners();
  }

  /// Looks everywhere, with no distance.
  void showAll() {
    here = null;
    setArea(null);
  }

  void setSpot(double lat, double lng) {
    spot = (lat, lng);
    area = null;
    notifyListeners();
  }

  void setRadius(double r) {
    radius = r;
    notifyListeners();
  }

  /// Where distances are measured from.
  (double, double) get centre => spot ?? (area != null ? (area!.lat, area!.lng) : here ?? (cityLat, cityLng));
  bool get everywhere => area == null && here == null && spot == null;
  String get placeLabel => spot != null ? 'Map: ${nearestArea(spot!.$1, spot!.$2).name}' : area?.name ?? (here != null ? 'Near ${nearestArea(here!.$1, here!.$2).name}' : place == Place.finding ? 'Finding you' : 'All Hyderabad');
  double distance(Listing l) => km(centre.$1, centre.$2, l.lat, l.lng);
  bool _inPlace(Listing l) => everywhere || distance(l) <= radius;

  // ---- browsing ----

  /// Shows places for a business instead of homes. The two never mix.
  bool shop = false;
  void setShop(bool v) {
    if (shop == v) return;
    shop = v;
    filter
      ..clear()
      ..query = '';
    notifyListeners();
  }

  final filter = Filter();
  void changeFilter(void Function(Filter) f) {
    f(filter);
    // Counts once someone has stayed with this choice for a few seconds.
    _habitTimer?.cancel();
    if (matchAlerts && user != null) _habitTimer = Timer(const Duration(seconds: 4), noteHabit);
    notifyListeners();
  }

  /// Every post still up. Expired and rented ones drop out by themselves.
  List<Listing> get _up => _upCache ??= [..._homes, if (config.examples) ...samples].where((l) => !l.expired(now())).toList();
  List<Listing>? _upCache, _nearCache, _resultCache;

  /// Those of one mode.
  List<Listing> liveOf(bool shop) => _up.where((l) => l.category.shop == shop).toList();
  List<Listing> get live => liveOf(shop);

  List<Listing> get nearby => _nearCache ??= live.where(_inPlace).toList()..sort((a, b) => distance(a).compareTo(distance(b)));
  List<Listing> get newest => live..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  List<Listing> get savedLive => _up.where((l) => saved.contains(l.id)).toList();

  /// Worked out once for each change, as several parts of a page ask for it.
  List<Listing> get results => _resultCache ??= _results();
  List<Listing> _results() {
    final f = filter, q = f.query.trim().toLowerCase();
    final list = live.where((l) =>
        // Typing searches the whole city.
        (q.isNotEmpty ? '${l.title} ${l.area} ${l.category.label} ${l.kinds.map((k) => '${k.size} ${seatName(k.size)}').join(' ')} ${l.building} ${l.address}'.toLowerCase().contains(q) : _inPlace(l)) &&
        f.allows(l, now())).toList();
    return list
      ..sort((a, b) => switch (f.sort) {
            Sort.near => distance(a).compareTo(distance(b)),
            Sort.fresh => b.postedAt.compareTo(a.postedAt),
            Sort.low => a.monthly.compareTo(b.monthly),
            Sort.high => b.monthly.compareTo(a.monthly),
          });
  }

  /// Matches outside the chosen place, nearest first, for after the ones inside it.
  List<Listing> get further => everywhere || filter.query.trim().isNotEmpty || filter.sort != Sort.near
      ? const []
      : (live.where((l) => !_inPlace(l) && filter.allows(l, now())).toList()..sort((a, b) => distance(a).compareTo(distance(b)))).take(30).toList();

  Listing? byId(String? id) => [..._mine, ..._homes, ...samples].where((l) => l.id == id).firstOrNull;

  void toggleSaved(String id) {
    saved.contains(id) ? saved.remove(id) : saved.add(id);
    prefs?.setStringList('saved_${user?.id}', saved.toList());
    notifyListeners();
  }

  // ---- posting ----

  bool isMine(Listing l) => l.ownerId == user?.id;
  List<Listing> get mine => _mine;
  int postsLeft = 3;

  /// The same for rooms in hostels, where every room counts.
  int roomsLeft = 5, maxRooms = 5;

  /// Posts from other accounts on this phone that count too.
  int postsElsewhere = 0;

  /// When the next post is allowed again, once all are used.
  DateTime? nextPostAt;

  /// Uploads new photos, then publishes, or changes the post with id [edit]. [progress] runs from 0 to 1.
  Future<void> publish(Listing l, {String? edit, void Function(double)? progress}) async {
    final names = <String>[];
    for (final (i, p) in l.photos.indexed) {
      names.add(p.startsWith('data:') ? await (_sent[p] ??= _upload(p)) : p);
      progress?.call((i + 1) / (l.photos.length + 1));
    }
    final j = await api.call(edit == null ? 'POST' : 'PUT', edit == null ? 'homes' : 'homes/$edit', l.toJson(names));
    _sent.clear();
    progress?.call(1);
    if (edit == null) notes.insert(0, Note('“${l.title}” is live for everyone.', now(), listingId: j['id'], pic: 'shield'));
    _take(j);
  }

  /// Photos already sent, so trying again after an error does not send them twice.
  final _sent = <String, Future<String>>{};
  Future<String> _upload(String p) async {
    try {
      return await api.photo(base64Decode(p.substring(5)));
    } catch (_) {
      _sent.remove(p);
      rethrow;
    }
  }

  Future<void> setRented(Listing l, bool v) async => _take(await api.call('POST', 'homes/${l.id}/rented', {'rented': v}));
  Future<void> setRooms(Listing l, List<Room> rooms) async => _take(await api.call('POST', 'homes/${l.id}/rooms', {'rooms': rooms}));
  Future<void> setDays(Listing l, String checkIn, String checkOut, Set<String> full) async => _take(await api.call('POST', 'homes/${l.id}/days', {'checkIn': checkIn, 'checkOut': checkOut, 'full': full.toList()}));

  /// Asks for a plan. Our team turns it on once it is paid.
  Future<void> askPlan(String id) async => _take(await api.call('POST', 'plan', {'plan': id}));

  /// Starts an online payment. Gives its name and the address of the payment page.
  Future<(String, Uri)> startPay(String plan) async {
    final j = await api.call('POST', 'pay', {'plan': plan});
    return (j['id'] as String, Uri.parse('${api.base}${j['path']}'));
  }

  /// How a payment is going. The server asks the payment company itself.
  Future<Payment> payment(String id) async {
    final p = Payment.fromJson(await api.call('GET', 'pay/$id'));
    if (p.paid) await refresh();
    return p;
  }

  Future<(List<Payment>, List<PastPlan>)> payments() async {
    final j = await api.call('GET', 'payments');
    DateTime at(Object? v) => DateTime.fromMillisecondsSinceEpoch(v! as int);
    return ([for (final o in j['orders']) Payment.fromJson(o)], [for (final p in j['plans']) (title: p['title'] as String, price: p['price'] as int, source: p['source'] as String, starts: at(p['starts']), ends: at(p['ends']))]);
  }

  List<Promo> promos(String place) => config.promos.where((p) => p.place == place).toList();
  void sawPromo(Promo p, {bool tapped = false}) {
    if (p.id != 0 && user != null) api.call('POST', 'banners/${p.id}/hit', {'kind': tapped ? 'click' : 'view'}).ignore();
  }

  /// True while the blue tick and the long posts are on.
  bool get hasPlan => user?.planEnds?.isAfter(now()) ?? false;
  Future<Visitors> visitors(Listing l) async {
    final j = await api.call('GET', 'homes/${l.id}/visitors');
    return (views: j['views'] as int, calls: j['calls'] as int, hidden: j['hidden'] as int, people: [for (final p in j['people']) Visitor.fromJson(p)]);
  }
  Future<void> remove(Listing l) async => _take(await api.call('DELETE', 'homes/${l.id}'));
  /// Lets the team see how many people a home reaches. Never in the way when it fails.
  void visited(Listing l, String kind) {
    if (!l.sample && !isMine(l)) api.call('POST', 'homes/${l.id}/visit', {'kind': kind}).ignore();
  }

  Future<void> report(Listing l, String reason) => api.call('POST', 'homes/${l.id}/report', {'reason': reason});

  /// Runs every minute: tells owners about posts that end soon, have ended or were hidden.
  void sweep() {
    final t = now();
    if (user != null) {
      for (final l in _mine.where((l) => !l.rented)) {
        if (l.hidden != null) {
          if (_told.add('${l.id}-hidden')) _note(Note('“${l.title}” was hidden by our team: ${l.hidden}', t, listingId: l.id));
        } else if (l.expired(t)) {
          if (_told.add('${l.id}-end')) _note(Note('“${l.title}” has expired and was taken down. Post it again if it is still free.', t, listingId: l.id, pic: 'box'));
        } else if (l.daysLeft(t) == 1) {
          if (_told.add('${l.id}-soon-${dayKey(l.endsAt)}')) _note(Note('“${l.title}” comes down in less than a day.', t, listingId: l.id));
        } else if (l.daysLeft(t) == 2 && _told.add('${l.id}-two-${dayKey(l.endsAt)}')) {
          _note(Note('“${l.title}” comes down in 2 days.', t, listingId: l.id));
        }
      }
      final ends = user!.planEnds;
      if (ends != null && ends.isAfter(t) && ends.difference(t) < const Duration(days: 3) && _told.add('plan-${dayKey(ends)}')) _note(Note('Your plan ends on ${fmtDate(ends)}. Renew it to keep your posts up and your blue tick.', t));
      prefs?.setStringList('told_${user!.id}', _told.toList());
    }
    notifyListeners();
  }

  // ---- reminders and matches ----

  /// Sets the phone's own reminders for my posts, which show even when the app is closed.
  void _remind() {
    final t = now();
    final ends = user?.planEnds;
    phone.remind([
      if (ends != null)
        for (final (before, text) in const [(Duration(days: 3), 'Your plan ends in 3 days. Your posts and blue tick go with it.'), (Duration(days: 1), 'Your plan ends tomorrow. Renew it to keep your posts up.')])
          if (ends.subtract(before).isAfter(t)) (at: ends.subtract(before).subtract(_skew), text: text),
      for (final l in _mine)
        if (!l.rented && l.hidden == null)
          for (final (before, text) in const [(Duration(days: 2), 'comes down in 2 days.'), (Duration(hours: 12), 'comes down in 12 hours.'), (Duration.zero, 'has come down. Post it again if it is still free.')])
            if (l.endsAt.subtract(before).isAfter(t)) (at: l.endsAt.subtract(before).subtract(_skew), text: '“${l.title}” $text'),
    ]);
  }

  final _habits = <String, Habit>{};
  final _seenHomes = <String>{};
  final _alerts = <int>[];
  Timer? _habitTimer;

  /// Santa comes on 25, 26 and 27 December 2026 and is gone after that, with his switch.
  bool get santaDays {
    final d = now();
    return d.year == 2026 && d.month == 12 && d.day >= 25 && d.day <= 27;
  }

  /// On those days someone can send him away, or call him back.
  bool _santa = false;
  bool get santa => _santa && santaDays;
  void setSanta(bool v) {
    _santa = v;
    prefs?.setBool('santa', v);
    notifyListeners();
  }

  /// The three steps on Home, until they are closed.
  bool guide = true;
  void closeGuide() {
    guide = false;
    prefs?.setBool('guide', false);
    notifyListeners();
  }

  /// Off when someone does not want to hear about new matches.
  bool matchAlerts = true;
  void toggleAlerts() {
    matchAlerts = !matchAlerts;
    prefs?.setBool('alerts', matchAlerts);
    if (!matchAlerts) {
      _habits.clear();
      _keepHabits();
    }
    notifyListeners();
  }

  /// Remembers this search on the phone only.
  void noteHabit() {
    final h = Habit.of(filter, shop, everywhere ? null : centre, radius);
    if (h == null) return;
    final old = _habits.remove(h.key);
    h.times = (old?.times ?? 0) + 1;
    _habits[h.key] = h;
    while (_habits.length > 12) {
      _habits.remove(_habits.keys.first);
    }
    _keepHabits();
  }

  /// Tells about new posts that fit a search made twice or more: two a day at most.
  void _match() {
    final t = now(), first = _seenHomes.isEmpty && _alerts.isEmpty, fresh = _homes.where((l) => !_seenHomes.contains(l.id)).toList();
    _seenHomes
      ..clear()
      ..addAll(_homes.map((l) => l.id));
    if (fresh.isEmpty || user == null) return;
    _alerts.removeWhere((a) => t.millisecondsSinceEpoch - a > 86400000);
    final want = _habits.values.where((h) => h.times >= 2).toList();
    // On the first start everything is new, so nothing is.
    if (matchAlerts && !first && _alerts.length < 2) {
      final hits = fresh.where((l) => !isMine(l) && !l.expired(t) && want.any((h) => h.fits(l, t))).toList()..sort((a, b) => a.monthly.compareTo(b.monthly));
      if (hits.isNotEmpty) {
        final l = hits.first;
        _note(Note(hits.length == 1 ? 'New match in ${l.area}: “${l.title}”, ${money(l.lowest)} ${l.span}.' : '${hits.length} new matches for your search. The lowest is ${money(l.lowest)} ${l.span} in ${l.area}.', t, listingId: l.id, pic: 'pin'));
        _alerts.add(t.millisecondsSinceEpoch);
      }
    }
    _keepHabits();
  }

  void _keepHabits() {
    if (user != null) prefs?.setString('habits_${user!.id}', jsonEncode({'habits': _habits.values.toList(), 'seen': _seenHomes.toList(), 'alerts': _alerts}));
  }

  // ---- notifications and look ----

  int get unread => notes.where((n) => !n.read).length;
  void _note(Note n) => notes.insert(0, n);
  void markRead(Note n) {
    n.read = true;
    notifyListeners();
  }

  void markAllRead() {
    for (final n in notes) {
      n.read = true;
    }
    notifyListeners();
  }

  void toggleDark() {
    dark = !dark;
    prefs?.setBool('dark', dark);
    notifyListeners();
  }

  void setTab(int i) {
    tab = i;
    // The tabs are about homes; shops have a page of their own.
    setShop(false);
    notifyListeners();
  }

  void explore({String? cat, bool search = false}) {
    setShop(false);
    if (cat != null) filter.setCat(cat);
    if (search) searchFocus++;
    setTab(1);
  }

  // ---- starting ----

  void _load() {
    final p = prefs;
    if (p != null) {
      dark = p.getBool('dark') ?? false;
      matchAlerts = p.getBool('alerts') ?? true;
      guide = p.getBool('guide') ?? true;
      _santa = p.getBool('santa') ?? true;
      // Accounts and posts from before the server lived only on the phone.
      p.remove('data');
      try {
        final t = p.getString('token'), j = jsonDecode(p.getString('sync') ?? 'null') as Map<String, dynamic>?;
        if (t != null && j != null) {
          _starting = true;
          api.token = t;
          _own(User.fromJson(j['user']));
          _take(j);
          _starting = false;
        }
      } catch (e) {
        _starting = false;
        debugPrint('Saved data could not be read: $e');
        _forget();
      }
    }
    _begin();
  }

  /// True while the last answer is read back, which is not news.
  bool _starting = false;
  Future<void> _begin() async {
    // Only a phone gives a code; without one there is nothing to wait for.
    if (phone.real) api.device = await phone.code();
    await refresh();
  }

  bool _closed = false;

  /// An answer from the server may come after the app has closed.
  @override
  void notifyListeners() {
    _upCache = _nearCache = _resultCache = null;
    if (!_closed) super.notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _habitTimer?.cancel();
    _tick.cancel();
    super.dispose();
  }
}

class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child}) : super(notifier: store);
}

extension StoreContext on BuildContext {
  /// Rebuilds the caller when anything changes.
  AppStore get store => dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// For use in callbacks: reads without subscribing.
  AppStore get read => getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
