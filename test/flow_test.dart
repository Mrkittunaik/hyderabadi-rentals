import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/api.dart';
import 'package:hyderabadi_rentals/data.dart';
import 'package:hyderabadi_rentals/main.dart';
import 'package:hyderabadi_rentals/screens/map.dart';
import 'package:hyderabadi_rentals/screens/rooms.dart';
import 'package:hyderabadi_rentals/screens/shell.dart';
import 'package:hyderabadi_rentals/store.dart';
import 'package:hyderabadi_rentals/ui.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';
import 'helpers.dart';

void main() {
  setUpAll(loadFonts);
  testWidgets('make an account, post a flat, log out, log in again', (t) async {
    mapTiles = false;
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(784, 1700);
    addTearDown(t.view.reset);
    final api = FakeApi(DateTime.now), s = AppStore(api: api, locator: inMadhapur);
    Future<void> wait([int n = 14]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> tap(String x) async {
      await t.tap(find.text(x).hitTestable().last);
      await wait(5);
    }

    Finder field(String label) => find.descendant(of: find.byWidgetPredicate((w) => w is Field && w.label == label), matching: find.byType(TextField)).last;

    await t.pumpWidget(RentalsApp(store: s));
    await wait();
    await tap('Skip');
    await tap('New account');
    // The words in the line open their page.
    final line = find.textContaining('Terms and Conditions', findRichText: true).last;
    await t.ensureVisible(line);
    await t.tapOnText(find.textRange.ofSubstring('Terms and Conditions'));
    await wait(3);
    expect(find.text('Cancelling and refunds'), findsOneWidget);
    await t.tap(find.byTooltip('Back').hitTestable());
    await wait(3);
    await tap('Create account');
    expect(find.text('Enter your name.'), findsOneWidget);
    await t.enterText(field('Full name'), 'Asha Rao');
    await t.enterText(field('Mobile number'), '9876543210');
    await t.enterText(field('Password'), 'secret12');
    await tap('Create account');
    await wait(16);
    expect(find.text('Hello, Asha'), findsOneWidget);
    expect(find.text('Near Madhapur'), findsWidgets);

    // Post again, starting from an ended one, so photos are there.
    api.add(homeBody(), id: 'old', age: const Duration(days: 8));
    await s.refresh();
    s.setTab(2);
    await wait(12);
    await tap('Expired');
    await tap('Post again');
    await tap('Next');
    await t.enterText(field('Flat number'), '');
    await tap('Next');
    expect(find.textContaining('Enter the flat number'), findsWidgets);
    await wait(6);
    await t.enterText(field('Flat number'), '504');
    await tap('Next');
    await t.enterText(field('Rent a month (₹)'), '18000');
    await tap('Next');
    expect(find.text('More details'), findsOneWidget);
    await tap('Next');
    expect(find.text('Photos'), findsOneWidget);
    await tap('Next');
    // The first try fails and says why; nothing typed is lost.
    api.fail = const ApiError('Could not reach the server.');
    await tap('Publish for 7 days');
    await wait(10);
    expect(find.text('Not posted yet'), findsOneWidget);
    await tap('Go back');
    await tap('Publish for 7 days');
    await wait(16);
    expect(find.text('4 of 5 left'), findsOneWidget);
    final mine = s.live.where(s.isMine).single;
    expect((mine.rent, mine.unit), (18000, '504'));

    s.setTab(4);
    await wait(14);
    await t.scrollUntilVisible(find.text('Sign out'), 300, scrollable: find.byType(Scrollable).hitTestable().first);
    await tap('Sign out');
    expect(s.user, isNull);
    await t.enterText(field('Mobile number'), '9876543210');
    await t.enterText(field('Password'), 'wrong');
    await t.tap(find.widgetWithText(InkWell, 'Log in').hitTestable().last);
    await wait(10);
    expect(find.text('Mobile number or password is wrong.'), findsOneWidget);
    await tap('Go back');
    await t.enterText(field('Password'), 'secret12');
    await t.tap(find.widgetWithText(InkWell, 'Log in').hitTestable().last);
    await wait(16);
    expect(find.text('Hello, Asha'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    s.dispose();
  });

  testWidgets('one post for a whole hostel, then a bed is taken', (t) async {
    mapTiles = false;
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(784, 1700);
    addTearDown(t.view.reset);
    final api = FakeApi(DateTime.now), s = AppStore(api: api, locator: inMadhapur);
    Future<void> wait([int n = 14]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> tap(String x) async {
      await t.tap(find.text(x).hitTestable().last);
      await wait(5);
    }

    Finder field(String label) => find.descendant(of: find.byWidgetPredicate((w) => w is Field && w.label == label), matching: find.byType(TextField)).last;

    await s.signUp('Asha Rao', '9876543210', 'secret12');
    api.add(homeBody(), id: 'old', age: const Duration(days: 8));
    await s.refresh();
    s.tab = 2;
    await t.pumpWidget(RentalsApp(store: s, home: const Shell()));
    await wait(16);
    await tap('Expired');
    await tap('Post again');
    await tap('Hostel / PG');
    await tap('Next');
    await tap('Next');
    expect(find.text('Add at least one room.'), findsWidgets);
    await wait(6);

    // Three rooms with 3 beds each: 101, 102 and 103.
    await tap('Add');
    await t.tap(find.byTooltip('More: Rooms like this'));
    await wait(2);
    await t.tap(find.byTooltip('More: Rooms like this'));
    await wait(2);
    await tap('Add 3 rooms');
    // The next number is ready. This one is a full 1 seater.
    await tap('Add');
    expect(t.widget<TextField>(field('Room number')).controller!.text, '104');
    await t.tap(find.descendant(of: find.byType(RoomForm), matching: find.text('1')).first);
    await wait(2);
    await t.tap(find.byTooltip('Less: Beds free now'));
    await wait(2);
    await tap('Add room');
    expect(find.text('4 rooms'), findsOneWidget);
    expect(find.text('9 of 10 beds free'), findsOneWidget);
    await tap('Next');
    await tap('Next');
    expect(find.textContaining('Enter the rent for a'), findsWidgets);
    await wait(6);
    await t.enterText(field('1 seater, rent for a bed (₹)'), '12000');
    await t.enterText(field('3 seater, rent for a bed (₹)'), '7000');
    await tap('Next');
    // The needed answers of a hostel are asked for.
    await tap('Next');
    expect(find.textContaining('Choose: food'), findsWidgets);
    await wait(6);
    await tap('Not given');
    await tap('Extra');
    await tap('Shared');
    await tap('Next');
    await tap('Next');
    await tap('Publish for 7 days');
    await wait(18);
    final l = s.mine.first;
    expect((l.size, l.rent, l.beds, l.options.single.rent, l.options.single.beds, l.unit), ('Single', 12000, 0, 7000, 9, ''));

    expect(l.more, {'meals': 'Not given', 'bill': 'Extra', 'bathKind': 'Shared', 'parking': 'Bike and car'});
    await t.tap(find.text(l.title).hitTestable().first);
    await wait(5);
    await tap('3 seater');
    await t.scrollUntilVisible(find.text('102'), 150, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await t.ensureVisible(find.text('102'));
    await wait(1);
    await tap('102');
    await t.tap(find.bySemanticsLabel('Bed 1').first, warnIfMissed: false);
    await wait(1);
    await tap('Save');
    expect(s.mine.first.rooms.firstWhere((r) => r.no == '102').free, 1);
    expect(s.mine.first.freeBeds, 7);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    s.dispose();
  });

  testWidgets('a shop is posted from the Post button, from start to end', (t) async {
    mapTiles = false;
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(784, 1700);
    addTearDown(t.view.reset);
    final api = FakeApi(DateTime.now), s = AppStore(api: api, locator: inMadhapur);
    Future<void> wait([int n = 6]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> tap(String x) async {
      await t.tap(find.text(x).hitTestable().last);
      await wait(5);
    }

    await s.signUp('Asha Rao', '9876543210', 'secret12');
    api.add(shopBody(title: 'My old shop'), id: 'old', age: const Duration(days: 8));
    await s.refresh();
    s.tab = 2;
    await t.pumpWidget(RentalsApp(store: s, home: const Shell()));
    await wait(12);
    await tap('Post a shop or office');
    // Every kind of business is there to choose.
    for (final k in shopCategories) {
      expect(find.text(k.one).hitTestable(), findsOneWidget, reason: k.one);
    }
    await t.tap(find.byTooltip('Back').hitTestable().last);
    await wait();
    // The old shop again, so its photos are there: six steps, then live.
    await tap('Post again');
    for (var i = 0; i < 5; i++) {
      await tap('Next');
    }
    await tap('Publish for 7 days');
    await wait(16);
    final l = s.mine.first;
    expect((l.cat, l.more['sqft'], l.category.shop, api.published), ('shop', '400', true, 1));
    expect(find.text('4 of 5 left'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    s.dispose();
  });

  testWidgets('shops have a page of their own, and homes come back after it', (t) async {
    mapTiles = false;
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(784, 1700);
    addTearDown(t.view.reset);
    final api = FakeApi(DateTime.now), s = AppStore(api: api, locator: inMadhapur);
    Future<void> wait([int n = 6]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    await s.signUp('Asha Rao', '9876543210', 'secret12');
    api.add(shopBody(), id: 'c1', owner: 'ravi');
    await s.refresh();
    await t.pumpWidget(RentalsApp(store: s, home: const Shell()));
    await wait(12);
    final list = find.byType(Scrollable).hitTestable().first;
    await t.scrollUntilVisible(find.text('Offices'), 400, scrollable: list, maxScrolls: 40);
    await t.ensureVisible(find.text('Offices'));
    await wait(2);
    await t.tap(find.text('Offices'));
    await wait();
    expect(find.text('Shops and business'), findsOneWidget);
    expect(s.results.every((l) => l.cat == 'office'), isTrue);

    // An owner can post from here too.
    await t.tap(find.text('Post').hitTestable().first);
    await wait();
    for (final x in ['Shop', 'Showroom', 'Office', 'Mall space', 'Godown', 'Food place']) {
      expect(find.text(x).hitTestable(), findsOneWidget, reason: x);
    }
    await t.tap(find.byTooltip('Back').hitTestable().last);
    await wait();
    await t.tap(find.byTooltip('Back').hitTestable().last);
    await wait();
    expect(s.shop, isFalse);
    // Explore knows nothing of shops, also when opened straight from their page.
    await t.tap(find.text('Offices').hitTestable());
    await wait();
    await t.tap(find.text('Explore').hitTestable());
    await wait();
    expect(s.shop, isFalse);
    expect(s.results.any((l) => l.category.shop), isFalse);
    expect(find.text('Shops and business').hitTestable(), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    s.dispose();
  });
}
