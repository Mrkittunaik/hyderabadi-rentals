import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data.dart';

class User {
  User(this.id, this.name, {this.mobile = '', this.email = ''});
  final String id;
  String name, mobile, email;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'mobile': mobile, 'email': email};
  factory User.fromJson(Map<String, dynamic> j) => User(j['id'], j['name'], mobile: j['mobile'], email: j['email']);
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
  int get count => [cat != 'all', hasRent, sizes.isNotEmpty, tenants != null, furnishing.isNotEmpty, amenities.isNotEmpty, depositMonths != null, postedDays != null, sort != Sort.near].where((x) => x).length;

  /// Sizes that the new type does not have are dropped.
  void setCat(String id) {
    cat = id;
    if (id != 'all') sizes.removeWhere((z) => !categoryById(id).sizes.contains(z));
  }

  void clear() {
    cat = 'all';
    minRent = 0;
    maxRent = rentTop;
    tenants = null;
    depositMonths = postedDays = null;
    sizes.clear();
    furnishing.clear();
    amenities.clear();
    sort = Sort.near;
  }

  bool allows(Listing l, DateTime now) =>
      (cat == 'all' || l.cat == cat) &&
      l.rent >= minRent &&
      (maxRent >= rentTop || l.rent <= maxRent) &&
      (sizes.isEmpty || sizes.contains(l.size)) &&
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

/// All app state. Accounts and posts are kept on this phone; there is no server yet.
class AppStore extends ChangeNotifier {
  AppStore({this.prefs, this.locator = devicePosition, DateTime Function()? clock}) : now = clock ?? DateTime.now {
    samples = sampleListings(now());
    _load();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) => sweep());
  }

  final SharedPreferences? prefs;
  final Future<(double, double)?> Function() locator;
  final DateTime Function() now;
  late final Timer _tick;

  late final List<Listing> samples;
  final posts = <Listing>[];
  final users = <User>[];
  final notes = <Note>[];
  final saved = <String>{};

  /// When each account published, so deleting a post does not free its place.
  final _published = <String, List<DateTime>>{};
  final _told = <String>{};
  User? user;
  bool dark = false;
  int tab = 0, searchFocus = 0;

  // ---- account ----

  User? byMobile(String m) => users.where((u) => u.mobile == m).firstOrNull;
  User? byEmail(String e) => users.where((u) => u.email == e.toLowerCase()).firstOrNull;

  void register(String name, {String mobile = '', String email = ''}) {
    final u = User('u${now().microsecondsSinceEpoch}', name, mobile: mobile, email: email.toLowerCase());
    users.add(u);
    login(u, fresh: true);
  }

  void login(User u, {bool fresh = false}) {
    user = u;
    tab = 0;
    notes.clear();
    saved
      ..clear()
      ..addAll(prefs?.getStringList('saved_${u.id}') ?? const []);
    if (fresh) notes.add(Note('Welcome to Hyderabadi Rentals. Posts stay up for $postDays days.', now(), pic: 'shield'));
    _save();
    sweep();
    notifyListeners();
  }

  void logout() {
    user = null;
    _save();
    notifyListeners();
  }

  void updateProfile(String name, String mobile) {
    user!
      ..name = name
      ..mobile = mobile;
    _save();
    notifyListeners();
  }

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
  List<Listing> get live => [...posts, ...samples].where((l) => !l.rented && !l.expired(now())).toList();

  List<Listing> get nearby => live.where(_inPlace).toList()..sort((a, b) => distance(a).compareTo(distance(b)));
  List<Listing> get newest => live..sort((a, b) => b.postedAt.compareTo(a.postedAt));
  List<Listing> get savedLive => live.where((l) => saved.contains(l.id)).toList();

  List<Listing> get results {
    final f = filter, q = f.query.trim().toLowerCase();
    final list = live.where((l) =>
        // Typing searches the whole city.
        (q.isNotEmpty ? '${l.title} ${l.area} ${l.category.label} ${l.size} ${l.address}'.toLowerCase().contains(q) : _inPlace(l)) &&
        f.allows(l, now())).toList();
    return list
      ..sort((a, b) => switch (f.sort) {
            Sort.near => distance(a).compareTo(distance(b)),
            Sort.fresh => b.postedAt.compareTo(a.postedAt),
            Sort.low => a.rent.compareTo(b.rent),
            Sort.high => b.rent.compareTo(a.rent),
          });
  }

  Listing? byId(String? id) => [...posts, ...samples].where((l) => l.id == id).firstOrNull;

  void toggleSaved(String id) {
    saved.contains(id) ? saved.remove(id) : saved.add(id);
    prefs?.setStringList('saved_${user?.id}', saved.toList());
    notifyListeners();
  }

  // ---- posting ----

  bool isMine(Listing l) => l.ownerId == user?.id;
  List<Listing> get mine => posts.where(isMine).toList()..sort((a, b) => b.postedAt.compareTo(a.postedAt));

  List<DateTime> get _recent => (_published[user?.id] ?? const <DateTime>[]).where((t) => now().difference(t).inMinutes < postDays * 1440).toList()..sort();
  int get postsLeft => (maxPosts - _recent.length).clamp(0, maxPosts);

  /// When the next post is allowed again, once all are used.
  DateTime? get nextPostAt => postsLeft > 0 ? null : _recent.first.add(const Duration(days: postDays));

  /// Puts a post up. Returns false when the limit is used up.
  bool publish(Listing l) {
    if (postsLeft == 0) return false;
    (_published[user!.id] ??= []).add(l.postedAt);
    posts.add(l);
    _note(Note('“${l.title}” is live until ${fmtDate(l.endsAt)}.', now(), listingId: l.id, pic: 'shield'));
    _save();
    notifyListeners();
    return true;
  }

  /// Saves changes. The seven days keep counting from the first post.
  void edit(Listing l) {
    final i = posts.indexWhere((p) => p.id == l.id);
    if (i >= 0) posts[i] = l;
    _save();
    notifyListeners();
  }

  void setRented(Listing l, bool v) {
    l.rented = v;
    _save();
    notifyListeners();
  }

  void remove(Listing l) {
    posts.remove(l);
    _save();
    notifyListeners();
  }

  /// Runs every minute: tells owners about posts that end soon or have ended.
  void sweep() {
    if (user == null) return;
    final t = now();
    for (final l in mine.where((l) => !l.rented)) {
      if (l.expired(t)) {
        if (_told.add('${l.id}-end')) _note(Note('“${l.title}” has expired and was taken down. Post it again if it is still free.', t, listingId: l.id, pic: 'box'));
      } else if (l.daysLeft(t) == 1 && _told.add('${l.id}-soon')) {
        _note(Note('“${l.title}” comes down in less than a day.', t, listingId: l.id));
      }
    }
    _save();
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

  // ---- keeping ----

  void _load() {
    final p = prefs;
    if (p == null) return;
    dark = p.getBool('dark') ?? false;
    try {
      final d = jsonDecode(p.getString('data') ?? '{}') as Map<String, dynamic>;
      users.addAll([for (final u in d['users'] ?? []) User.fromJson(u)]);
      posts.addAll([for (final l in d['posts'] ?? []) Listing.fromJson(l)]);
      for (final e in ((d['published'] ?? {}) as Map).entries) {
        _published[e.key] = [for (final t in e.value) DateTime.parse(t)];
      }
      _told.addAll(List<String>.from(d['told'] ?? []));
      final u = users.where((u) => u.id == d['user']).firstOrNull;
      if (u != null) login(u);
    } catch (e) {
      debugPrint('Saved data could not be read: $e');
    }
  }

  String? _last;
  void _save() {
    final p = prefs;
    if (p == null) return;
    final text = jsonEncode({
      'users': users, 'posts': posts, 'user': user?.id, 'told': _told.toList(),
      'published': {for (final e in _published.entries) e.key: [for (final t in e.value) t.toIso8601String()]},
    });
    if (text == _last) return;
    _last = text;
    p.setString('data', text).catchError((Object e) {
      debugPrint('Could not save: $e');
      return false;
    });
  }

  @override
  void dispose() {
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
