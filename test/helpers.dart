import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/data.dart';
import 'package:hyderabadi_rentals/main.dart';
import 'package:hyderabadi_rentals/screens/account.dart';
import 'package:hyderabadi_rentals/screens/auth.dart';
import 'package:hyderabadi_rentals/screens/explore.dart';
import 'package:hyderabadi_rentals/screens/filters.dart';
import 'package:hyderabadi_rentals/screens/listing.dart';
import 'package:hyderabadi_rentals/screens/map.dart';
import 'package:hyderabadi_rentals/screens/post.dart';
import 'package:hyderabadi_rentals/screens/shell.dart';
import 'package:hyderabadi_rentals/screens/welcome.dart';
import 'package:hyderabadi_rentals/store.dart';
import 'package:material_ui/material_ui.dart';

Future<void> loadFonts() async {
  final f = FontLoader('Hanken');
  for (final w in [400, 500, 600, 700]) {
    f.addFont(rootBundle.load('assets/fonts/HankenGrotesk-$w.ttf'));
  }
  await f.load();
  await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

/// In Madhapur.
Future<(double, double)?> inMadhapur() async => (17.4490, 78.3900);

Listing home(AppStore s, {String id = 'p1', DateTime? at}) => Listing(
      id: id, ownerId: s.user!.id, ownerName: s.user!.name, phone: s.user!.mobile, cat: 'flat', title: 'Sunny 2 BHK with a long title to test', about: 'Near the park.', rent: 125000, deposit: 1250000, maintenance: 2500,
      size: '2 BHK', furnishing: 'Semi', tenants: 'Family', amenities: ['Wi-Fi', 'Lift'], photos: ['u01', 'u13'], area: 'Madhapur', address: 'Behind Image Hospital', lat: 17.449, lng: 78.391, postedAt: at ?? s.now(),
    );

/// Opens every page in one configuration. Any overflow fails the test. With SHOTS set, saves pictures.
Future<void> visitAll(WidgetTester tester, String config, {required Size size, double text = 1, bool dark = false}) async {
  mapTiles = false;
  debugDisableShadows = false; // real soft shadows in the pictures
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  tester.view.padding = const FakeViewPadding(top: 56, bottom: 40);
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final shots = Platform.environment['SHOTS'];
  final key = GlobalKey();

  Future<void> visit(String name, {Widget? page, int? tab, void Function(AppStore)? setup, bool empty = false, Future<void> Function()? act, double scroll = 0}) async {
    final s = AppStore(locator: inMadhapur)..dark = dark;
    s.register('Venkata Lakshmi Narayana', mobile: '9876543210');
    s.markAllRead();
    if (!empty) {
      s.publish(home(s));
      s.posts.add(home(s, id: 'p2', at: s.now().subtract(const Duration(days: 6, hours: 5))));
      s.posts.add(home(s, id: 'p3', at: s.now().subtract(const Duration(days: 9))));
      s.markAllRead();
      s.toggleSaved('s0');
      s.toggleSaved('s2');
      s.toggleSaved('s4');
    }
    await s.locate();
    if (tab != null) s.tab = tab;
    setup?.call(s);
    await tester.pumpWidget(RepaintBoundary(key: key, child: RentalsApp(key: UniqueKey(), store: s, home: page ?? const Shell())));
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 450));
      }
      if (shots == null) return;
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate().toList()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> picture(String n) async {
      if (shots == null) return;
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
        final d = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$shots/${config}_$n.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(d!.buffer.asUint8List());
      });
    }

    await settle();
    if (act != null) {
      await act();
      await settle();
    }
    expect(tester.takeException(), isNull, reason: '$config $name');
    await picture(name);
    // Down to the end, so everything is laid out.
    for (var i = 1; i <= 5; i++) {
      final list = find.byType(Scrollable).hitTestable();
      if (list.evaluate().isEmpty) break;
      final v = list.evaluate().where((e) => (e.widget as Scrollable).axisDirection == AxisDirection.down).toList();
      if (v.isEmpty) break;
      final pos = ((v.first as StatefulElement).state as ScrollableState).position;
      if (pos.pixels >= pos.maxScrollExtent) break;
      pos.jumpTo((pos.pixels + size.height * .72).clamp(0, pos.maxScrollExtent));
      await settle();
      expect(tester.takeException(), isNull, reason: '$config $name scrolled $i');
      await picture('$name-$i');
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    s.dispose();
  }

  Widget opener(void Function(BuildContext) f) => Scaffold(body: Builder(builder: (c) => Center(child: TextButton(onPressed: () => f(c), child: const Text('open')))));
  Future<void> open() => tester.tap(find.text('open'));

  await visit('01welcome', page: const Welcome());
  await visit('02login', page: const LoginPage());
  await visit('03otp', page: const OtpPage('9876543210'));
  await visit('04name', page: const NamePage(mobile: '9876543210'));
  await visit('05home', tab: 0);
  await visit('06explore', tab: 1);
  await visit('07none', tab: 1, setup: (s) => s.changeFilter((f) => f.query = 'zzz'));
  await visit('08posts', tab: 2);
  await visit('09posts_empty', tab: 2, empty: true);
  await visit('10saved', tab: 3);
  await visit('11saved_empty', tab: 3, empty: true);
  await visit('12account', tab: 4);
  await visit('13listing', page: const ListingPage('s4'));
  await visit('14mypost', page: const MyPostPage('p1'));
  await visit('15expired', page: const MyPostPage('p3'));
  await visit('16map', page: const MapPage(), act: () async => tester.tap(find.text('₹32k')));
  await visit('17post1', page: const PostPage());
  await visit('18post2', page: Builder(builder: (c) => PostPage(from: c.read.byId('p1'))), act: () => tester.tap(find.text('Next')));
  await visit('19post3', page: Builder(builder: (c) => PostPage(from: c.read.byId('p1'))), act: () async {
    await tester.tap(find.text('Next'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Next'));
  });
  await visit('20place', page: opener(placeSheet), act: open);
  // Each dropdown stays inside the screen and leaves homes in view around it.
  for (final d in ['Near Madhapur', 'Type', 'Rent', 'Size', 'For', 'Furnishing', 'Amenities', 'Deposit', 'Posted', 'Sort']) {
    await visit('21drop_$d', tab: 1, act: () async {
      final pill = find.descendant(of: find.byType(FilterBar), matching: find.text(d));
      await tester.scrollUntilVisible(pill, 90, scrollable: find.descendant(of: find.byType(FilterBar), matching: find.byType(Scrollable)));
      await tester.ensureVisible(pill);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(pill);
      await tester.pump(const Duration(milliseconds: 600));
      final box = tester.getRect(find.byKey(const ValueKey('dropdown')));
      expect(box.left >= 0 && box.right <= size.width && box.bottom <= size.height, isTrue, reason: '$config $d $box');
      expect(box.width, lessThan(size.width - 25), reason: d);
      expect(box.top, greaterThanOrEqualTo(tester.getRect(find.byType(FilterBar).first).bottom - 12), reason: d);
    });
  }
  await visit('21filtered', tab: 1, setup: (s) => s.changeFilter((f) => f
    ..setCat('flat')
    ..minRent = 10000
    ..maxRent = 40000
    ..sizes.addAll(['1 BHK', '2 BHK'])
    ..tenants = 'Family'));
  await visit('22notes', page: const NotificationsPage());
  await visit('23profile', page: const EditProfilePage());
  await visit('24help', page: const HelpPage());
  await visit('25credits', page: const CreditsPage());
  debugDisableShadows = true;
}
