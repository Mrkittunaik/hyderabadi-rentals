import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/data.dart';
import 'package:hyderabadi_rentals/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var t = DateTime(2026, 12, 1, 10);
  late AppStore s;
  setUp(() {
    t = DateTime(2026, 12, 1, 10);
    s = AppStore(clock: () => t, locator: inMadhapur)..register('Asha', mobile: '9876543210');
  });
  tearDown(() => s.dispose());

  test('a post comes down after exactly seven days', () {
    s.publish(home(s));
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

  test('ten posts in seven days, even after deleting one', () {
    for (var i = 0; i < 10; i++) {
      expect(s.publish(home(s, id: 'p$i')), isTrue);
    }
    s.remove(s.mine.first);
    expect(s.publish(home(s, id: 'more')), isFalse);
    expect(s.nextPostAt, t.add(const Duration(days: 7)));
    t = t.add(const Duration(days: 7));
    expect(s.postsLeft, 10);
    expect(s.publish(home(s, id: 'more')), isTrue);
  });

  test('editing keeps the end date, renting hides', () {
    s.publish(home(s));
    final end = s.byId('p1')!.endsAt;
    t = t.add(const Duration(days: 2));
    s.edit(home(s, at: s.byId('p1')!.postedAt));
    expect(s.byId('p1')!.endsAt, end);
    s.setRented(s.byId('p1')!, true);
    expect(s.live.any((l) => l.id == 'p1'), isFalse);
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
    final off = AppStore(locator: () async => null), far = AppStore(locator: () async => (28.61, 77.2));
    await off.locate();
    await far.locate();
    expect(off.place, Place.denied);
    expect(far.place, Place.outside);
    expect(off.nearby.length, 24);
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

  test('everything is still there after a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    final a = AppStore(prefs: p)..register('Ravi', mobile: '9000000001');
    a.publish(home(a));
    a.toggleSaved('s1');
    a.dispose();
    final b = AppStore(prefs: p);
    expect(b.user?.name, 'Ravi');
    expect(b.mine.single.rent, 125000);
    expect(b.postsLeft, 9);
    expect(b.saved, {'s1'});
    b.dispose();
  });

  test('Indian rupees', () {
    expect([500, 15000, 185000, 12500000].map(money), ['₹500', '₹15,000', '₹1,85,000', '₹1,25,00,000']);
    expect([7500, 32000, 185000, 100000].map(moneyShort), ['₹7.5k', '₹32k', '₹1.9L', '₹1L']);
  });
}
