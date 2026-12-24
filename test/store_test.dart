import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/api.dart';
import 'package:hyderabadi_rentals/data.dart';
import 'package:hyderabadi_rentals/screens/rooms.dart';
import 'package:hyderabadi_rentals/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_api.dart';
import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var t = DateTime(2026, 12, 1, 10);
  late AppStore s;
  late FakeApi api;
  setUp(() async {
    t = DateTime(2026, 12, 1, 10);
    api = FakeApi(() => t);
    s = AppStore(api: api, clock: () => t, locator: inMadhapur);
    await s.signUp('Asha', '9876543210', 'secret12');
  });
  tearDown(() => s.dispose());

  test('a post comes down after exactly seven days, with a warning before', () async {
    api.add(homeBody(), id: 'p1');
    await s.refresh();
    t = t.add(const Duration(days: 6, hours: 23, minutes: 59));
    s.sweep();
    expect(s.live.any((l) => l.id == 'p1'), isTrue);
    expect(s.notes.first.text, contains('less than a day'));
    t = t.add(const Duration(minutes: 1));
    s.sweep();
    expect(s.live.any((l) => l.id == 'p1'), isFalse);
    expect(s.notes.first.text, contains('expired'));
    expect(s.mine.length, 1);
  });

  test('new photos are sent once, even when posting has to be tried again', () async {
    final l = Listing.fromJson({...api.add(homeBody(photos: ['data:${base64Encode([1])}', 'old.jpg'])), 'id': ''});
    api.homes.clear();
    final steps = <double>[];
    api.fail = null;
    var sent = s.publish(l, progress: (v) {
      steps.add(v);
      if (v > .5 && v < 1) api.fail = const ApiError('No internet');
    });
    await expectLater(sent, throwsA(isA<ApiError>()));
    expect(s.mine, isEmpty);
    await s.publish(l, progress: steps.add);
    expect(api.uploads, 1);
    expect(s.mine.single.photos, ['photo1.jpg', 'old.jpg']);
    expect(steps.last, 1);
  });

  test('rented hides it, a hidden post tells the owner', () async {
    api.add(homeBody(), id: 'p1');
    await s.refresh();
    await s.setRented(s.byId('p1')!, true);
    expect(s.live.any((l) => l.id == 'p1'), isFalse);
    await s.setRented(s.byId('p1')!, false);
    api.homes.first['hidden'] = 'Fake photos';
    await s.refresh();
    expect(s.notes.first.text, contains('Fake photos'));
  });

  test('no internet keeps the homes; an ended login logs out', () async {
    api.add(homeBody(), id: 'p1');
    await s.refresh();
    api.fail = const ApiError('Could not reach the server.');
    await s.refresh();
    expect(s.online, isFalse);
    expect(s.byId('p1'), isNotNull);
    api.fail = const ApiError('This account is blocked.', 403);
    await s.refresh();
    expect(s.user, isNull);
    expect(s.endedBecause, 'This account is blocked.');
  });

  test('updates are offered, or needed', () async {
    api.config['release'] = {'version': '9.0.0', 'build': appBuild, 'notes': '', 'size': 1};
    await s.refresh();
    expect(s.update, isNull);
    api.config['release'] = {'version': '9.0.0', 'build': appBuild + 1, 'notes': '', 'size': 1};
    await s.refresh();
    expect(s.update?.version, '9.0.0');
    expect(s.mustUpdate, isFalse);
    api.config['minBuild'] = appBuild + 1;
    await s.refresh();
    expect(s.mustUpdate, isTrue);
  });

  test('the version in the app matches pubspec', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+$appBuild'));
  });

  test('location, distance and area', () async {
    await s.locate();
    expect(s.place, Place.found);
    expect(s.nearby, isNotEmpty);
    expect(s.nearby.every((l) => s.distance(l) <= 5), isTrue);
    final five = s.nearby.length;
    s.setRadius(25);
    expect(s.nearby.length, greaterThan(five));
    s.setArea(areaByName('Uppal'));
    expect(s.nearby.first.area, 'Uppal');
  });

  test('refused or far away location', () async {
    final off = AppStore(api: FakeApi(DateTime.now), locator: () async => null), far = AppStore(api: FakeApi(DateTime.now), locator: () async => (28.61, 77.2));
    await off.locate();
    await far.locate();
    expect(off.place, Place.denied);
    expect(far.place, Place.outside);
    expect(off.nearby.length, 26);
    off.dispose();
    far.dispose();
  });

  test('filters', () {
    s.changeFilter((f) => f
      ..cat = 'flat'
      ..maxRent = 20000
      ..tenants = 'Family');
    expect(s.results, isNotEmpty);
    expect(s.results.every((l) => l.cat == 'flat' && l.rent <= 20000 && ['Family', 'Anyone'].contains(l.tenants)), isTrue);
  });

  test('size, deposit, age and furnishing filters', () {
    List<Listing> only(void Function(Filter) f) {
      s.changeFilter((x) => x.clear());
      s.changeFilter(f);
      return s.results;
    }

    final all = s.results.length;
    final two = only((f) => f.sizes.addAll(['2 BHK', 'Single room']));
    expect(two.map((l) => l.size).toSet(), {'2 BHK', 'Single room'});
    final low = only((f) => f.depositMonths = 1);
    expect(low, isNotEmpty);
    expect(low.every((l) => l.deposit <= l.rent), isTrue);
    final today = only((f) => f.postedDays = 1);
    expect(today, isNotEmpty);
    expect(today.every((l) => t.difference(l.postedAt).inHours <= 24), isTrue);
    expect(only((f) => f.furnishing.addAll(['Semi', 'Unfurnished'])).every((l) => l.furnishing != 'Furnished'), isTrue);
    expect(only((f) => f..minRent = 20000 ..maxRent = 40000).every((l) => l.rent >= 20000 && l.rent <= 40000), isTrue);
    expect(only((f) => f.amenities.addAll(['Gym', 'AC'])), isNotEmpty);
    // A size the new type does not have is let go.
    only((f) => f..sizes.add('2 BHK') ..setCat('hostel'));
    expect(s.filter.sizes, isEmpty);
    expect(s.filter.count, 1);
    s.changeFilter((f) => f.clear());
    expect(s.results.length, all);
  });

  test('each room type counts in filters, and further homes follow', () async {
    api.add({...homeBody(), 'cat': 'hostel', 'size': '3 sharing', 'rent': 7000, 'options': [{'size': 'Single', 'rent': 14000, 'beds': 1}]}, id: 'h');
    await s.refresh();
    bool shown(void Function(Filter) f) {
      s.changeFilter((x) => x..clear());
      s.changeFilter(f);
      return s.results.any((l) => l.id == 'h');
    }

    expect(shown((f) => f.sizes.add('Single')), isTrue);
    expect(shown((f) => f..minRent = 12000 ..maxRent = 15000), isTrue);
    // The single costs 14,000, so a single under 10,000 is not here.
    expect(shown((f) => f..sizes.add('Single') ..maxRent = 10000), isFalse);
    s.changeFilter((f) => f.clear());
    await s.locate();
    final near = s.results.map(s.distance).toList(), far = s.further.map(s.distance).toList();
    expect(near, [...near]..sort());
    expect(far, [...far]..sort());
    expect(far, isNotEmpty);
    expect(far.first, greaterThan(near.last));
    s.changeFilter((f) => f.sort = Sort.low);
    expect(s.further, isEmpty);
    expect(s.results.first.monthly, s.results.map((l) => l.monthly).reduce((a, b) => a < b ? a : b));
  });

  test('everything is still there after a restart, even without internet', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance(), one = FakeApi(DateTime.now), a = AppStore(prefs: p, api: one);
    await a.signUp('Ravi', '9000000001', 'secret12');
    one.add(homeBody(), id: 'p1');
    await a.refresh();
    a.toggleSaved('s1');
    a.dispose();
    final off = FakeApi(DateTime.now)..fail = const ApiError('No internet'), b = AppStore(prefs: p, api: off);
    expect(b.user?.name, 'Ravi');
    expect(off.token, 't');
    expect(b.mine.single.rent, 125000);
    expect(b.saved, {'s1'});
    b.dispose();
  });

  test('room numbers follow and sort like people count', () {
    expect([nextNo('101'), nextNo('G9'), nextNo('A09'), nextNo('Top'), nextNo('101', 5)], ['102', 'G10', 'A10', 'Top2', '106']);
    expect(sortRooms([for (final n in ['110', 'G2', '20', 'G10', '101']) Room(n, 'Single', 1, 1)]).map((r) => r.no), ['20', '101', '110', 'G2', 'G10']);
    // 5,500 is full, so the price starts at the 7,000 bed.
    final h = {...hostelBody(), 'id': 'h', 'ownerId': '', 'ownerName': '', 'rented': false, 'postedAt': 0, 'endsAt': 0};
    expect(Listing.fromJson(h).lowest, 5500);
    expect(Listing.fromJson({...h, 'options': [{'size': '3 sharing', 'rent': 7000, 'beds': 4}, {'size': '4+ sharing', 'rent': 5500, 'beds': 0}]}).lowest, 7000);
    for (final l in sampleListings(DateTime(2026)).where((l) => l.category.hasBeds)) {
      expect(l.freeBeds, l.rooms.fold(0, (n, r) => n + r.free), reason: l.title);
    }
  });

  test('guest houses: a day, times, and prices by the day', () async {
    api.add(guestBody(full: ['2026-12-03']), id: 'g');
    await s.refresh();
    final g = s.byId('g')!;
    expect((g.span, g.freeOn(DateTime(2026, 12, 3, 18)), g.freeOn(DateTime(2026, 12, 4))), ('a day', false, true));
    expect(['00:00', '09:05', '12:00', '13:30'].map(fmtClock), ['12 am', '9:05 am', '12 pm', '1:30 pm']);
    // 1,400 a day is not a home for 1,400 a month.
    s.changeFilter((f) => f.maxRent = 5000);
    expect(s.results.any((l) => l.cat == 'guest'), isFalse);
    s.changeFilter((f) => f.setCat('guest'));
    expect(s.results.any((l) => l.id == 'g'), isTrue);
    s.changeFilter((f) => f.day = DateTime(2026, 12, 3));
    expect(s.results.any((l) => l.id == 'g'), isFalse);
    // Another type lets go of the day.
    s.changeFilter((f) => f.setCat('flat'));
    expect(s.filter.day, isNull);
  });

  test('examples of a type go away with its first real post, and come back when none is left', () async {
    List<bool> of(String cat) => [for (final l in s.liveOf(categoryById(cat).shop)) if (l.cat == cat) l.sample];
    expect((of('hostel').every((x) => x), of('hostel').length > 1), (true, true));
    final flats = of('flat').length, shops = of('shop').length;
    api.add(hostelBody(), id: 'h', owner: 'ravi');
    await s.refresh();
    expect(of('hostel'), [false]);
    expect((of('flat').length, of('shop').length), (flats, shops));
    api.add(shopBody(), id: 'c', owner: 'ravi');
    await s.refresh();
    expect(of('shop'), [false]);
    expect(of('office'), [true]);
    // Filters and search show only the real one too.
    s.changeFilter((f) => f.setCat('hostel'));
    expect(s.results.map((l) => l.id), ['h']);
    s.changeFilter((f) => f.clear());
    t = t.add(const Duration(days: 7));
    s.sweep();
    expect((of('hostel').isEmpty || of('hostel').every((x) => x), of('hostel').contains(false)), (true, false));
  });

  test('Santa comes for three days, then he is gone by himself', () {
    s.setSanta(true);
    expect([
      for (final d in [DateTime(2026, 12, 24, 23, 59), DateTime(2026, 12, 25), DateTime(2026, 12, 27, 23, 59), DateTime(2026, 12, 28), DateTime(2027, 12, 25)]) (t = d, s.santa).$2,
    ], [false, true, true, false, false]);
    t = DateTime(2026, 12, 26);
    s.setSanta(false);
    expect((s.santa, s.santaDays), (false, true));
  });

  test('a repeated search tells about a new match, twice a day at most', () async {
    s.setShop(false);
    s.changeFilter((f) => f..setCat('flat') ..maxRent = 130000);
    s
      ..noteHabit()
      ..noteHabit();
    await s.refresh();
    api.add(homeBody(title: 'Seen before'), id: 'n0', owner: 'ravi');
    await s.refresh();
    api.add(homeBody(title: 'Too dear')..['rent'] = 150000, id: 'n1', owner: 'ravi');
    api.add(homeBody(title: 'My own'), id: 'n2');
    await s.refresh();
    for (final i in [3, 4, 5]) {
      api.add(homeBody(title: 'Fits $i'), id: 'n$i', owner: 'ravi');
      await s.refresh();
    }
    final told = s.notes.where((n) => n.text.startsWith('New match')).map((n) => n.text).toList();
    expect(told.length, 2);
    expect(told.any((x) => x.contains('Too dear') || x.contains('My own')), isFalse);
    // Off means off.
    s.toggleAlerts();
    t = t.add(const Duration(days: 2));
    api.add(homeBody(title: 'Later'), id: 'n9', owner: 'ravi');
    await s.refresh();
    expect(s.notes.any((n) => n.text.contains('Later')), isFalse);
  });

  test('Indian rupees', () {
    expect([500, 15000, 185000, 12500000].map(money), ['₹500', '₹15,000', '₹1,85,000', '₹1,25,00,000']);
    expect([7500, 32000, 185000, 100000].map(moneyShort), ['₹7.5k', '₹32k', '₹1.9L', '₹1L']);
  });
}
