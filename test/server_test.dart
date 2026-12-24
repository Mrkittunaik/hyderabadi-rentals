import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hyderabadi_rentals/api.dart';
import 'package:hyderabadi_rentals/data.dart';
import 'package:hyderabadi_rentals/store.dart';

import 'fake_api.dart';

/// Runs the app's own code against the real server, started here with an empty database.
void main() {
  late Process node;
  late Directory dir;
  const base = 'http://127.0.0.1:4871';
  setUpAll(() async {
    dir = Directory.systemTemp.createTempSync('rentals');
    node = await Process.start('node', ['server/server.mjs'], environment: {'DATA_DIR': dir.path, 'PORT': '4871'});
    await node.stdout.transform(utf8.decoder).firstWhere((l) => l.contains('is up'));
  });
  tearDownAll(() async {
    node.kill();
    await node.exitCode;
    dir.deleteSync(recursive: true);
  });

  test('two people share one post through the server', () async {
    final asha = AppStore(api: Api(base: base)), ravi = AppStore(api: Api(base: base));
    await asha.signUp('Asha', '9876543210', 'secret12');
    await ravi.signUp('Ravi', '9876543211', 'secret12');
    await expectLater(ravi.signUp('Ravi', '9876543210', 'secret12'), throwsA(isA<ApiError>().having((e) => e.status, 'status', 409)));

    // Every type and size the app offers must be accepted.
    final jpg = 'data:${base64Encode([0xff, 0xd8, 0xff, 0xe0, ...List.filled(300, 1)])}';
    Listing home(Category k, String size) => Listing(
          id: '', ownerId: '', ownerName: '', phone: '9876543210', cat: k.id, title: 'Home in ${areas.last.name}', about: '', rent: 9000, deposit: 0, size: size, furnishing: furnishings.last, tenants: tenantTypes.last, amenities: amenityList, photos: [jpg],
          area: areas.last.name, address: 'Main road', lat: areas.last.lat, lng: areas.last.lng, postedAt: DateTime.now(), endsAt: DateTime.now(), building: 'Sai Nilayam', unit: '14', floor: 2, floors: 4, beds: k.hasBeds ? 3 : 0,
          options: [for (final z in k.sizes.take(2)) if (z != size) RoomOption(z, 12000, k.hasBeds ? 1 : 0)],
        );
    for (final k in categories) {
      await asha.publish(home(k, k.sizes.last));
    }
    expect(asha.postsLeft, 3);
    expect(asha.mine.first.unit, '14');
    expect(asha.mine.first.options.map((o) => o.rent), [12000, 12000]);

    await ravi.refresh();
    final seen = ravi.live.where((l) => !l.sample).toList();
    expect(seen.length, 7);
    expect(seen.every((l) => l.unit.isEmpty && l.building == 'Sai Nilayam' && l.phone == '9876543210'), isTrue);
    expect(seen.first.daysLeft(ravi.now()), 7);
    await ravi.report(seen.first, 'Wrong number');
    ravi
      ..visited(seen.first, 'view')
      ..visited(seen.first, 'call');

    // A guest house, free or full on a day.
    final g = asha.mine.firstWhere((l) => l.cat == 'guest'), soon = dateOnly(DateTime.now().add(const Duration(days: 4)));
    await asha.setDays(g, '14:30', '10:00', {dayKey(soon)});
    await ravi.refresh();
    expect((ravi.byId(g.id)!.checkIn, ravi.byId(g.id)!.freeOn(soon)), ('14:30', false));
    ravi.changeFilter((f) => f..setCat('guest') ..day = soon);
    expect(ravi.results.any((l) => l.id == g.id), isFalse);
    ravi.changeFilter((f) => f.day = soon.add(const Duration(days: 1)));
    expect(ravi.results.any((l) => l.id == g.id), isTrue);
    ravi.changeFilter((f) => f.clear());

    // A hostel with numbered rooms, then one bed is taken.
    await asha.publish(Listing.fromJson({...hostelBody(), 'id': '', 'ownerId': '', 'ownerName': '', 'rented': false, 'postedAt': 0, 'endsAt': 0, 'photos': [jpg]}));
    final h = asha.mine.first;
    expect(h.freeBeds, 9);
    await asha.setRooms(h, [for (final r in h.rooms) r.no == '104' ? Room(r.no, r.size, r.total, 1) : r]);
    await ravi.refresh();
    final his = ravi.byId(h.id)!;
    expect({for (final k in his.kinds) k.size: k.beds}, {'Single': 0, '3 sharing': 2, '4+ sharing': 5});
    ravi.changeFilter((f) => f.sizes.add('Single'));
    expect(ravi.results.any((l) => l.id == h.id), isFalse);
    ravi.changeFilter((f) => f..sizes.clear() ..sizes.add('3 sharing'));
    expect(ravi.results.any((l) => l.id == h.id), isTrue);
    await asha.remove(h);

    await asha.setRented(asha.mine.first, true);
    await asha.remove(asha.mine.last);
    await ravi.refresh();
    expect(ravi.live.where((l) => !l.sample).length, 5);

    await asha.updateProfile(name: 'Asha Rao', current: 'secret12', password: 'newsecret');
    expect(asha.user!.name, 'Asha Rao');
    await expectLater(ravi.logIn('9876543210', 'secret12'), throwsA(isA<ApiError>()));
    asha.dispose();
    ravi.dispose();
  });
}
