import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/anim.dart';
import 'package:hyderabadi_rentals/api.dart';
import 'package:hyderabadi_rentals/main.dart';
import 'package:hyderabadi_rentals/santa.dart';
import 'package:hyderabadi_rentals/screens/account.dart';
import 'package:hyderabadi_rentals/screens/adjust.dart';
import 'package:hyderabadi_rentals/screens/auth.dart';
import 'package:hyderabadi_rentals/screens/explore.dart';
import 'package:hyderabadi_rentals/screens/filters.dart';
import 'package:hyderabadi_rentals/screens/listing.dart';
import 'package:hyderabadi_rentals/screens/map.dart';
import 'package:hyderabadi_rentals/data.dart';
import 'package:hyderabadi_rentals/screens/pay.dart';
import 'package:hyderabadi_rentals/screens/plan.dart';
import 'package:hyderabadi_rentals/screens/post.dart';
import 'package:hyderabadi_rentals/screens/rooms.dart';
import 'package:hyderabadi_rentals/screens/shell.dart';
import 'package:hyderabadi_rentals/screens/terms.dart';
import 'package:hyderabadi_rentals/screens/update.dart';
import 'package:hyderabadi_rentals/screens/visitors.dart';
import 'package:hyderabadi_rentals/screens/welcome.dart';
import 'package:hyderabadi_rentals/store.dart';
import 'package:hyderabadi_rentals/ui.dart';
import 'package:hyderabadi_rentals/updater.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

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

/// A photo with a frame and a sun, to see how it is placed.
Future<ui.Image> testPhoto(int w, int h) {
  final r = ui.PictureRecorder(), c = Canvas(r), all = Offset.zero & Size(w * 1.0, h * 1.0);
  c.drawRect(all, Paint()..color = const Color(0xFF7FB77E));
  c.drawRect(Rect.fromLTWH(0, 0, w * 1.0, h * .55), Paint()..color = const Color(0xFFF7D9A8));
  c.drawCircle(Offset(w * .7, h * .25), w * .1, Paint()..color = const Color(0xFFE8590C));
  c.drawRect(all.deflate(w * .02), Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w * .03
    ..color = Colors.black);
  return r.endRecording().toImage(w, h);
}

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

  Future<void> picture0(String n) async {
    if (shots == null) return;
    await tester.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
      final d = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/${config}_$n.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  Future<void> visit(String name, {Widget? page, int? tab, void Function(AppStore)? setup, void Function(FakeApi)? server, bool empty = false, bool out = false, Future<void> Function()? act, DateTime Function()? clock}) async {
    final api = FakeApi(clock ?? DateTime.now), s = AppStore(api: api, locator: inMadhapur, clock: clock)..dark = dark;
    if (!out) {
      await s.signUp('Venkata Lakshmi Narayana', '9876543210', 'secret12');
      if (!empty) {
        api
          ..published = 1
          ..rooms = 20
          ..add(homeBody(), id: 'p3', age: const Duration(days: 9))
          ..add(homeBody(), id: 'p2', age: const Duration(days: 6, hours: 5))
          ..add(homeBody(), id: 'p1')
          ..add(guestBody(full: [for (final n in [0, 2, 3, 9]) dayKey(DateTime.now().add(Duration(days: n)))]), id: 'g1')
          ..add(hostelBody(), id: 'h1')
          ..add(hostelBody(title: 'Ravi’s hostel'), id: 'r1', owner: 'ravi')
          ..add(shopBody(), id: 'c1')
          ..add({...shopBody(title: 'Ravi’s shop'), 'tick': true, 'ownerRole': 'Agent'}, id: 'c2', owner: 'ravi');
        await s.refresh();
        for (final id in ['s0', 's2', 's4']) {
          s.toggleSaved(id);
        }
      }
      server?.call(api);
      await s.refresh();
      s.markAllRead();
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
      // Photos fade in.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await settle();
    if (act != null) {
      await act();
      await settle();
    }
    expect(tester.takeException(), isNull, reason: '$config $name');
    await picture0(name);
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
      await picture0('$name-$i');
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    s.dispose();
  }

  Widget opener(void Function(BuildContext) f) => Scaffold(body: Builder(builder: (c) => Center(child: TextButton(onPressed: () => f(c), child: const Text('open')))));
  Future<void> open() => tester.tap(find.text('open'));

  await visit('01welcome', page: const Welcome(), out: true);
  await visit('02login', page: const LoginPage(), out: true);
  await visit('03signup', page: const LoginPage(fresh: true), out: true);
  await visit('04terms', page: const TermsPage(), out: true);
  await visit('04privacy', page: const TermsPage(privacy: true), out: true);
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
  Widget again() => Builder(builder: (c) => PostPage(from: c.read.byId('p1')));
  for (final (i, n) in ['type', 'number', 'details', 'more', 'photos', 'place'].indexed) {
    await visit('17post${i + 1}_$n', page: again(), act: () async {
      for (var k = 0; k < i; k++) {
        await tester.tap(find.text('Next').last);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 500));
      }
    });
  }
  await visit('30guest', page: const ListingPage('s23'));
  await visit('30myguest', page: const MyPostPage('g1'));
  await visit('30guests', tab: 1, setup: (s) => s.changeFilter((f) => f.setCat('guest')));
  final tall = (await tester.runAsync(() => testPhoto(900, 1600)))!, wide = (await tester.runAsync(() => testPhoto(1600, 1000)))!, tiny = (await tester.runAsync(() => testPhoto(400, 300)))!;
  await visit('31adjust', page: AdjustPage([tall, wide, tiny]));
  await visit('31adjust_all', page: AdjustPage([tall]), act: () => tester.tap(find.text('Show all')));
  await visit('31adjust_small', page: AdjustPage([tiny]));
  Future<void> next() async {
    await tester.tap(find.text('Next').last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Widget hostel() => Builder(builder: (c) => PostPage(from: c.read.byId('h1')));
  await visit('18rooms', page: hostel(), act: next);
  await visit('18rents', page: hostel(), act: () async {
    await next();
    await next();
  });
  await visit('30days', page: Builder(builder: (c) => PostPage(from: c.read.byId('g1'))), act: next);
  await visit('18addroom', page: hostel(), act: () async {
    await next();
    await tester.ensureVisible(find.text('Add'));
    await tester.tap(find.text('Add'));
  });
  await visit('18kinds', page: again(), act: () async {
    await next();
    await next();
    const add = 'Add a room type and price';
    await tester.scrollUntilVisible(find.text(add), 120, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    await tester.ensureVisible(find.text(add));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(add));
  });
  await visit('18freebeds', page: opener((c) => sheet<int>(c, 'Room 201', (_) => const [FreeBeds(Room('201', '4+ sharing', 6, 5), 'hostel')])), act: open);
  await visit('18myhostel', page: const MyPostPage('h1'));
  // One page of each category: flat, room, house and co-living.
  for (final id in const ['s0', 's3', 's7', 's2']) {
    await visit('18cat_$id', page: ListingPage(id));
  }
  await visit('18hostels', tab: 1, setup: (s) => s.changeFilter((f) => f.setCat('hostel')));
  await visit('18seaters', page: const ListingPage('r1'), act: () async {
    await tester.scrollUntilVisible(find.text('3 seater'), 120, scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
    await tester.ensureVisible(find.text('3 seater'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('102'), findsNothing);
    await tester.tap(find.text('3 seater'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('102'), findsOneWidget);
    expect(find.text('201'), findsNothing);
  });
  await visit('19theirs', page: const ListingPage('r1'));
  await visit('19hidden', page: const MyPostPage('p1'), server: (a) => a.homes.firstWhere((h) => h['id'] == 'p1')['hidden'] = 'Photos are not of this flat');
  const release = {'version': '1.3.0', 'build': 99, 'notes': 'Faster maps and new filters.', 'size': 57000000, 'required': false};
  await visit('26update', page: opener(offerUpdate), server: (a) => a.config = {...a.config, 'release': release}, act: open);
  for (final step in UpdateStep.values) {
    await visit('26update_${step.name}', page: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: UpdateBox(const Release('1.3.0', 99, '', 57000000, ''), later: () {}, updater: Updater()
      ..step = step
      ..got = 31000000
      ..size = 57000000
      ..error = 'The download stopped. Check your internet; it carries on from where it was.'))));
  }
  await visit('27must', server: (a) => a.config = {...a.config, 'release': release, 'minBuild': 99});
  await visit('28notice', tab: 0, server: (a) => a.config = {...a.config, 'notice': 'New: hostels in Kukatpally. Happy house hunting!', 'examples': false});
  // The two pictures that move while the app works, part way and at the end.
  for (final (scene, doing) in const [(Scene.door, 'Unlocking the door'), (Scene.house, 'Building your post')]) {
    for (final bad in const [false, true]) {
      await visit('29${scene.name}${bad ? '_bad' : ''}', page: opener((c) => showWork(c, scene: scene, doing: doing, title: 'Your home is live', text: 'It stays up for 7 days.', failed: 'Not posted yet', work: (p) async {
            p.value = .5;
            if (bad) throw const ApiError('Could not reach the server. Check your internet and try again.');
            await Future<void>.delayed(const Duration(milliseconds: 1500));
          })), act: () async {
        await open();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(milliseconds: 900));
        await picture0('29${scene.name}${bad ? '_bad' : ''}_mid');
        await tester.pump(const Duration(milliseconds: 700));
        await tester.pump(const Duration(milliseconds: 100));
      });
    }
  }
  // Shops have their own mode, page and form.
  await visit('32shops', page: const ShopsPage(), setup: (s) => s.setShop(true));
  for (final id in const ['c2', 's27', 's28', 's29', 's30', 's31']) {
    await visit('32shop_$id', page: ListingPage(id));
  }
  for (final (i, n) in ['type', 'number', 'details', 'more', 'photos', 'place'].indexed) {
    await visit('33shop${i + 1}_$n', page: Builder(builder: (c) => PostPage(from: c.read.byId('c1'))), act: () async {
      for (var k = 0; k < i; k++) {
        await next();
      }
    });
  }
  // The extra answers of every type, all empty so the notes show too.
  for (final k in allCategories.where((k) => !k.hasBeds)) {
    await visit('34more_${k.id}', page: Builder(builder: (c) => PostPage(from: c.read.liveOf(k.shop).firstWhere((l) => l.cat == k.id && l.sample).withMore(const {}))), act: () async {
      await next();
      if (k.needsUnit) await tester.enterText(find.byType(TextField).first, '12');
      for (var n = 0; n < 3; n++) {
        await next();
      }
    });
  }
  final soon = DateTime.now().add(const Duration(days: 20)).millisecondsSinceEpoch;
  await visit('35plan', page: const PlanPage());
  await visit('35plan_waiting', page: const PlanPage(), server: (a) => a.me!['asked'] = 'm1');
  await visit('35plan_on', page: const PlanPage(), server: (a) => a.me!.addAll({'plan': 'm1', 'planEnds': soon}));
  await visit('35plan_ask', page: const PlanPage(), act: () => tester.tap(find.textContaining('Get it for')));
  await visit('35plan_pay', page: const PlanPage(), server: (a) => a.config = {...a.config, 'upi': 'owner@bank', 'upiName': 'Rentals'}, act: () => tester.tap(find.textContaining('Get it for')));
  await visit('35posts_plan', tab: 2, server: (a) => a.me!.addAll({'plan': 'm1', 'planEnds': soon}));
  await visit('35account_plan', tab: 4, server: (a) => a.me!.addAll({'plan': 'm1', 'planEnds': soon, 'role': 'Owner'}));
  void online(FakeApi a, String state) => a
    ..me!['payOnline'] = true
    ..payState = state;
  const plus = Plan('m3', 'Plus', '3 months', 91, 99, 0, 20, 50);
  await visit('38pay', page: const PayPage(plus), server: (a) => online(a, 'open'));
  for (final x in ['open', 'closed', 'failed', 'paid']) {
    await visit('38pay_$x', page: PayPage(plus, open: (_, _) async => true), server: (a) => online(a, x), act: () async {
      await tester.tap(find.text('Pay ₹99'));
      await tester.pump(const Duration(seconds: 4));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 400));
        if (x == 'paid') await picture0('38pay_paid_mid$i');
      }
    });
  }
  await visit('39payments', page: const PaymentsPage());
  await visit('40banners', tab: 0, server: (a) => a.config = {...a.config, 'banners': [{'id': 1, 'kind': 'ad', 'place': 'home', 'title': 'Fresh home tiffins every day', 'button': 'Order now', 'photo': 'u15', 'link': 'https://example.com', 'look': 'gold'}, {'id': 2, 'kind': 'banner', 'place': 'home', 'title': 'Post free', 'button': '', 'photo': 'u11', 'link': 'post', 'look': 'green'}]});
  await visit('40ads', tab: 1, server: (a) => a.config = {...a.config, 'banners': [{'id': 1, 'kind': 'ad', 'place': 'explore', 'title': 'Movers and packers', 'button': 'Call', 'photo': 'u15', 'link': 'https://example.com', 'look': 'white'}]});
  await visit('35limit', tab: 2, server: (a) => a..published = 3 ..rooms = 0, act: () => tester.tap(find.text('Post a rental')));
  await visit('36visitors', page: const VisitorsPage('p1'));
  await visit('36area', page: opener((c) => sheet<Area>(c, 'Which area?', (_) => const [AreaPicker()])), act: open);
  await tester.runAsync(SantaArt.load);
  DateTime christmas() => DateTime(2026, 12, 25, 10);
  await visit('37santa_account', tab: 4, clock: christmas, setup: (s) => s.setSanta(true));
  await visit('37santa', tab: 0, clock: christmas, setup: (s) => s.setSanta(true), act: () async {
    for (var i = 0; i < 6; i++) {
      await picture0('37santa_arrive$i');
      await tester.pump(const Duration(milliseconds: 520));
    }
    await tester.pump(const Duration(seconds: 3));
    for (final f in ['gifts', 'toss', 'roll', 'hello']) {
      await tester.tap(find.bySemanticsLabel(RegExp('^Santa. Tap')));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 690));
        await picture0('37santa_$f$i');
      }
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
    }
  });
  await visit('20place', page: opener(placeSheet), act: open);
  // Each dropdown stays inside the screen and leaves homes in view around it.
  for (final d in ['Near Madhapur', 'Within 5 km', 'Type', 'Free on', 'Rent', 'Size', 'Space', 'For', 'Furnishing', 'Amenities', 'Deposit', 'Posted', 'Sort']) {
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
