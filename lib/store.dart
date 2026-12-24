import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'data.dart';

class User {
  const User(this.id, this.name, this.mobile);
  final String id, name, mobile;
  factory User.fromJson(Map<String, dynamic> j) => User(j['id'], j['name'], j['mobile']);
}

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
        maxPosts = j['maxPosts'] ?? 10,
        examples = j['examples'] ?? true,
        notice = j['notice'] ?? '',
        supportPhone = j['supportPhone'] ?? '',
        minBuild = j['minBuild'] ?? 0,
        release = j['release'] == null ? null : Release(j['release']['version'], j['release']['build'], j['release']['notes'], j['release']['size'], j['release']['sha256'] ?? '');
  final int postDays, maxPosts, minBuild;
  final bool examples;
  final String notice, supportPhone;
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
  int get count => [cat != 'all', hasRent, sizes.isNotEmpty, tenants != null, furnishing.isNotEmpty, amenities.isNotEmpty, depositMonths != null, postedDays != null, day != null, sort != Sort.near].where((x) => x).length;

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
      (postedDays == null || now.difference(l.postedAt) <= Duration(days: postedDays!));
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
  AppStore({this.prefs, Api? api, this.locator = devicePosition, DateTime Function()? clock}) : api = api ?? Api(), _clock = clock ?? DateTime.now {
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
    if (j['user'] != null) user = User.fromJson(j['user']);
    if (j['homes'] != null) _homes = [for (final h in j['homes']) Listing.fromJson(h)];
    if (j['mine'] != null) {
      _mine = [for (final h in j['mine']) Listing.fromJson(h)];
      postsLeft = j['left'];
      nextPostAt = j['nextAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch(j['nextAt']);
    }
    online = true;
    if (j['homes'] != null) prefs?.setString('sync', jsonEncode({...j}..remove('token')..remove('now')));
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
    prefs?.remove('token');
    prefs?.remove('sync');
    notifyListeners();
  }

  Future<void> updateProfile({String? name, String? current, String? password}) async => _take(await api.call('PATCH', 'me', {'name': ?name, 'current': ?current, 'password': ?password}));

  // ---- place ----

  Place place = Place.unknown;
  (double, double)? here;

  /// A chosen area wins over the phone's position.
  Area? area;
  double radius = 5;

  Future<void> locate() async {
    place = Place.finding;
    notifyListeners();
    final p = await locator();
    here = null;
    if (p == null) {
      place = Place.denied;
    } else if (km(p.$1, p.$2, cityLat, cityLng) > cityKm) {
      place = Place.outside;
    } else {
      place = Place.found;
      here = p;
      area = null;
    }
    notifyListeners();
  }

  void setArea(Area? a) {
    area = a;
    notifyListeners();
  }

  void setRadius(double r) {
    radius = r;
    notifyListeners();
  }

  /// Where distances are measured from.
  (double, double) get centre => area != null ? (area!.lat, area!.lng) : here ?? (cityLat, cityLng);
  bool get everywhere => area == null && here == null;
  String get placeLabel => area?.name ?? (here != null ? 'Near ${nearestArea(here!.$1, here!.$2).name}' : place == Place.finding ? 'Finding you' : 'All Hyderabad');
  double distance(Listing l) => km(centre.$1, centre.$2, l.lat, l.lng);
  bool _inPlace(Listing l) => everywhere || (area != null && l.area == area!.name) || distance(l) <= (area != null ? 2 : radius);

  // ---- browsing ----

  final filter = Filter();
  void changeFilter(void Function(Filter) f) {
    f(filter);
    notifyListeners();
  }

  /// Every post still up. Expired and rented ones drop out by themselves.
  List<Listing> get live => [..._homes, if (config.examples) ...samples].where((l) => !l.expired(now())).toList();

  List<Listing> get nearby => live.where(_inPlace).toList()..sort((a, b) => distance(a).compareTo(distance(b)));
  List<Listing> get newest => live..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  List<Listing> get savedLive => live.where((l) => saved.contains(l.id)).toList();

  List<Listing> get results {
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
  int postsLeft = 10;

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
        } else if (l.daysLeft(t) == 1 && _told.add('${l.id}-soon')) {
          _note(Note('“${l.title}” comes down in less than a day.', t, listingId: l.id));
        }
      }
      prefs?.setStringList('told_${user!.id}', _told.toList());
    }
    notifyListeners();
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
    notifyListeners();
  }

  void explore({String? cat, bool search = false}) {
    if (cat != null) filter.setCat(cat);
    if (search) searchFocus++;
    setTab(1);
  }

  // ---- starting ----

  void _load() {
    final p = prefs;
    if (p != null) {
      dark = p.getBool('dark') ?? false;
      // Accounts and posts from before the server lived only on the phone.
      p.remove('data');
      try {
        final t = p.getString('token'), j = jsonDecode(p.getString('sync') ?? 'null') as Map<String, dynamic>?;
        if (t != null && j != null) {
          api.token = t;
          _own(User.fromJson(j['user']));
          _take(j);
        }
      } catch (e) {
        debugPrint('Saved data could not be read: $e');
        _forget();
      }
    }
    refresh();
  }

  bool _closed = false;

  /// An answer from the server may come after the app has closed.
  @override
  void notifyListeners() => _closed ? null : super.notifyListeners();

  @override
  void dispose() {
    _closed = true;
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
