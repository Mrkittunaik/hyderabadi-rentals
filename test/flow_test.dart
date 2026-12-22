import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/main.dart';
import 'package:hyderabadi_rentals/screens/map.dart';
import 'package:hyderabadi_rentals/store.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(loadFonts);
  testWidgets('sign up, post again, see it live, log out', (t) async {
    mapTiles = false;
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(784, 1700);
    addTearDown(t.view.reset);
    final s = AppStore(locator: inMadhapur);
    Future<void> wait([int n = 14]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> tap(String x) async {
      await t.tap(find.text(x).hitTestable().first);
      await wait(4);
    }

    await t.pumpWidget(RentalsApp(store: s));
    await wait();
    await tap('Skip');
    await t.enterText(find.byType(TextField), '12345');
    await tap('Send OTP');
    expect(find.textContaining('starts with 6'), findsOneWidget);
    await t.enterText(find.byType(TextField), '9876543210');
    await tap('Send OTP');
    final code = (t.widget(find.textContaining('Test OTP:').first) as dynamic);
    final otp = (code is Text ? code.data! : code.text as String).split(': ').last;
    await t.enterText(find.byType(TextField), otp == '1111' ? '2222' : '1111');
    await wait(18);
    expect(find.text('That OTP is not right.'), findsOneWidget);
    await t.enterText(find.byType(TextField), otp);
    await wait(18);
    await t.enterText(find.byType(TextField), 'Asha Rao');
    await tap('Create account');
    await wait(14);
    expect(find.text('Hello, Asha'), findsOneWidget);
    expect(s.place, Place.found);
    expect(find.text('Near Madhapur'), findsWidgets);

    // Post, using an earlier one for the photos.
    s.posts.add(home(s, at: DateTime.now().subtract(const Duration(days: 8))));
    s.setTab(2);
    await wait(12);
    await t.tap(find.text('Expired'));
    await wait(4);
    await tap('Post again');
    await t.enterText(find.widgetWithText(TextField, '125000'), '');
    await tap('Next');
    expect(find.text('Photos'), findsNothing);
    await t.enterText(find.byType(TextField).at(1), '18000');
    await tap('Next');
    expect(find.text('Photos'), findsOneWidget);
    await tap('Next');
    await tap('Publish for 7 days');
    await wait(16);
    expect(find.text('9 of 10 posts left'), findsOneWidget);
    expect(s.live.where(s.isMine).single.rent, 18000);

    s.setTab(4);
    await wait(14);
    await t.scrollUntilVisible(find.text('Sign out'), 300, scrollable: find.byType(Scrollable).hitTestable().first);
    await tap('Sign out');
    expect(find.text('Log in or sign up'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    s.dispose();
  });
}
