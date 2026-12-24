import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/main.dart';
import 'package:hyderabadi_rentals/screens/adjust.dart';
import 'package:hyderabadi_rentals/store.dart';
import 'package:hyderabadi_rentals/ui.dart';
import 'package:image/image.dart' as jpg;
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';
import 'helpers.dart';

void main() {
  test('a photo always covers its frame, however it is moved', () async {
    for (final (w, h) in const [(900, 1600), (1600, 1000), (1200, 900)]) {
      final f = Framed(await testPhoto(w, h));
      expect(f.whole, lessThanOrEqualTo(1));
      f
        ..dx = 9
        ..dy = -9
        ..settle();
      // Exactly up to its edge in one direction, not at all in the other.
      expect(f.dx, closeTo(((w / h) / (4 / 3) > 1 ? (w / h * .75 - 1) / 2 : 0), .001));
      f
        ..zoom = 0
        ..settle();
      expect((f.zoom, f.dx, f.dy), (f.whole, 0, 0));
      f
        ..zoom = 99
        ..settle();
      expect(f.zoom, 5);
    }
  });

  test('photos are set as 1200 × 900 JPG, small enough to send', () async {
    for (final turns in [0, 1]) {
      final f = Framed(await testPhoto(900, 1600))
        ..turns = turns
        ..zoom = 0
        ..settle();
      final out = await f.save(), bytes = base64Decode(out.substring(5)), i = jpg.decodeJpg(bytes)!;
      expect(out, startsWith('data:'));
      expect((i.width, i.height), (1200, 900));
      expect(bytes.length, lessThan(900000));
      // The whole photo is in view, so the middle of its left edge is the black frame.
      final edge = turns == 0 ? (1200 - 900 * 900 / 1600) / 2 : 0.0;
      expect(i.getPixel(edge.round() + 8, 450).r, lessThan(60));
    }
  });

  testWidgets('dragging moves the photo, not the page; both photos come back set', (t) async {
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(640, 1136);
    addTearDown(t.view.reset);
    final photos = (await t.runAsync(() async => [await testPhoto(900, 1600), await testPhoto(1600, 1000)]))!, s = AppStore(api: FakeApi(DateTime.now), locator: inMadhapur);
    List<String>? done;
    await t.pumpWidget(RentalsApp(store: s, home: Builder(builder: (c) => Scaffold(body: Center(child: TextButton(onPressed: () async => done = await go(c, AdjustPage(photos)), child: const Text('open')))))));
    await t.tap(find.text('open'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    final frame = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_FramePainter').first;
    Framed now() => ((t.widget(frame) as CustomPaint).painter! as dynamic).f as Framed;
    double page() => t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
    expect((now().dy, page()), (0, 0));
    await t.drag(frame, const Offset(0, -70));
    await t.pump();
    expect(now().dy, lessThan(-.1));
    expect(page(), 0);
    // Two fingers make it larger.
    final at = t.getCenter(frame), a = await t.startGesture(at - const Offset(20, 0)), b = await t.startGesture(at + const Offset(20, 0));
    await a.moveBy(const Offset(-30, 0));
    await b.moveBy(const Offset(30, 0));
    await t.pump();
    await a.up();
    await b.up();
    expect(now().zoom, greaterThan(1.5));
    await t.runAsync(() async {
      await t.tap(find.text('Set 2 photos'));
      for (var i = 0; i < 100 && done == null; i++) {
        await t.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    });
    expect(done?.length, 2);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
    s.dispose();
  });

  test('small photos are pointed out', () async {
    expect(Framed(await testPhoto(400, 300)).small, isTrue);
    expect(Framed(await testPhoto(1600, 1000)).small, isFalse);
  });
}
