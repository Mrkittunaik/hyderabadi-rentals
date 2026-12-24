import 'dart:convert';
import 'dart:typed_data';

import 'package:hyderabadi_rentals/api.dart';

/// Stands in for the server in page tests: the same answers, kept in memory.
class FakeApi extends Api {
  FakeApi(this.now) : super(base: 'http://test');
  final DateTime Function() now;
  final homes = <Map<String, dynamic>>[];
  final people = <String, (Map<String, dynamic>, String)>{};
  Map<String, dynamic> config = {'postDays': 7, 'maxPosts': 3, 'examples': true, 'notice': '', 'supportPhone': '', 'minBuild': 0, 'release': null, 'plans': [
      {'id': 'm1', 'title': 'Starter', 'name': '1 month', 'days': 30, 'price': 49, 'was': 199, 'posts': 10, 'rooms': 20},
      {'id': 'm3', 'title': 'Plus', 'name': '3 months', 'days': 91, 'price': 99, 'was': 0, 'posts': 20, 'rooms': 50},
      {'id': 'm6', 'title': 'Pro', 'name': '6 months', 'days': 182, 'price': 199, 'was': 0, 'posts': 40, 'rooms': 120},
      {'id': 'y1', 'title': 'Max', 'name': '1 year', 'days': 365, 'price': 299, 'was': 0, 'posts': 100, 'rooms': 300},
    ]};
  int rooms = 5;

  /// What the next look at a payment says.
  String payState = 'open';
  Map<String, dynamic> get payment => {'id': 'o1', 'plan': 'm3', 'title': 'Plus', 'price': 99, 'days': 91, 'state': 'open', 'method': null, 'note': null, 'refunded': 0, 'tries': 1, 'at': now().millisecondsSinceEpoch, 'done': null};
  Map<String, dynamic>? me;
  int published = 0, uploads = 0, _n = 0;

  /// Makes the next call fail.
  ApiError? fail;

  Map<String, dynamic> add(Map<String, dynamic> body, {String? id, String owner = 'me', Duration age = Duration.zero}) {
    final at = now().subtract(age);
    final h = {...body, 'id': id ?? 'h${++_n}', 'ownerId': owner, 'ownerName': owner == 'me' ? me!['name'] : 'Ravi Kumar', 'postedAt': at.millisecondsSinceEpoch, 'endsAt': at.add(const Duration(days: 7)).millisecondsSinceEpoch, 'rented': false};
    homes.insert(0, h);
    return h;
  }

  /// Free beds come from the rooms, as on the server.
  Map<String, dynamic> _count(Map<String, dynamic> h) {
    final rooms = h['rooms'] as List? ?? const [];
    if (rooms.isEmpty) return h;
    int free(Object? z) => rooms.fold(0, (n, r) => n + (r['size'] == z ? r['free'] as int : 0));
    h['beds'] = free(h['size']);
    h['options'] = [for (final o in h['options']) {...o, 'beds': free(o['size'])}];
    return h;
  }

  Map<String, dynamic> get _sync {
    final t = now().millisecondsSinceEpoch;
    return {
      'user': me, 'config': config, 'left': (config['maxPosts'] as int) - published, 'roomsLeft': rooms, 'limits': {'posts': config['maxPosts'], 'rooms': rooms}, 'nextAt': null, 'now': t,
      'homes': [for (final h in homes) if (h['rented'] == false && h['hidden'] == null && (h['endsAt'] as int) > t) h],
      'mine': [for (final h in homes) if (h['ownerId'] == 'me') h],
    };
  }

  @override
  Future<String> photo(Uint8List bytes) async => 'photo${++uploads}.jpg';

  @override
  Future<Map<String, dynamic>> call(String method, String path, [Map<String, dynamic>? body]) async {
    if (fail case final e?) {
      fail = null;
      throw e;
    }
    final parts = path.split('/');
    switch ('$method ${parts.first}') {
      case 'GET config':
        return config;
      case 'POST signup':
        if (people.containsKey(body!['mobile'])) throw const ApiError('This number already has an account. Log in instead.', 409);
        me = {'id': 'me', 'name': body['name'], 'mobile': body['mobile']};
        people[body['mobile']] = (me!, body['password']);
        return {'token': 't', ..._sync};
      case 'POST login':
        final p = people[body!['mobile']];
        if (p == null || p.$2 != body['password']) throw const ApiError('Mobile number or password is wrong.', 401);
        me = p.$1;
        return {'token': 't', ..._sync};
      case 'GET sync':
        return _sync;
      case 'PATCH me':
        me!.addAll(body!);
        return {'user': me};
      case 'POST pay':
        return {'id': 'o1', 'path': '/pay/o1'};
      case 'GET pay':
        return {...payment, 'state': payState};
      case 'GET payments':
        final t = now().millisecondsSinceEpoch, d = const Duration(days: 1).inMilliseconds;
        return {
          'orders': [
            {...payment, 'state': 'paid', 'method': 'upi', 'at': t - 9 * d},
            {...payment, 'state': 'closed', 'tries': 2, 'at': t - 9 * d - 60000},
            {...payment, 'state': 'failed', 'note': 'Your bank did not answer in time.', 'at': t - 12 * d},
            {...payment, 'state': 'refunded', 'refunded': 99, 'at': t - 60 * d},
          ],
          'plans': [
            {'title': 'Plus', 'price': 99, 'source': 'online', 'starts': t - 9 * d, 'ends': t + 82 * d},
            {'title': 'Starter', 'price': 49, 'source': 'gift', 'starts': t - 99 * d, 'ends': t - 69 * d},
          ],
        };
      case 'POST plan':
        me!['asked'] = body!['plan'];
        return _sync;
      case 'GET homes':
        final at = now().subtract(const Duration(hours: 3)).millisecondsSinceEpoch;
        return {
          'views': 9, 'calls': 2, 'hidden': 6,
          'people': [
            {'name': 'Venkata Subrahmanyam Kumar', 'photo': '', 'mobile': '9876543211', 'at': at, 'kinds': ['view', 'callme'], 'times': 3},
            {'name': 'Meena', 'photo': '', 'mobile': '9876543212', 'at': at, 'kinds': ['view'], 'times': 2},
          ],
        };
      case 'POST homes' when parts.length == 1:
        published++;
        return {'id': add(_count(jsonDecode(jsonEncode(body))))['id'], ..._sync};
      case 'POST homes' when parts.last == 'rooms':
        final h = homes.firstWhere((h) => h['id'] == parts[1]);
        h['rooms'] = jsonDecode(jsonEncode(body!['rooms']));
        _count(h);
        return _sync;
      case 'POST homes' when parts.last == 'days':
        homes.firstWhere((h) => h['id'] == parts[1]).addAll(jsonDecode(jsonEncode(body)));
        return _sync;
      case 'POST homes' when parts.last == 'rented':
        homes.firstWhere((h) => h['id'] == parts[1])['rented'] = body!['rented'];
        return _sync;
      case 'PUT homes':
        homes.firstWhere((h) => h['id'] == parts[1]).addAll(body!);
        return _sync;
      case 'DELETE homes':
        homes.removeWhere((h) => h['id'] == parts[1]);
        return _sync;
      default:
        return {'ok': true};
    }
  }
}

/// A hostel with a full 1 seater, no 2 seater, and beds left in the others.
Map<String, dynamic> hostelBody({String title = 'Sri Sai Boys Hostel'}) => {
      ...homeBody(title: title),
      'cat': 'hostel', 'size': 'Single', 'rent': 14000, 'beds': 0, 'unit': '', 'building': 'Sri Sai', 'floor': 0, 'tenants': 'Boys',
      'options': [{'size': '3 sharing', 'rent': 7000, 'beds': 4}, {'size': '4+ sharing', 'rent': 5500, 'beds': 5}],
      'more': {'meals': 'Included', 'bill': 'Extra', 'bathKind': 'Attached', 'gate': '10 pm'},
      'rooms': [
        {'no': '101', 'size': 'Single', 'total': 1, 'free': 0},
        {'no': '102', 'size': '3 sharing', 'total': 3, 'free': 1},
        {'no': '103', 'size': '3 sharing', 'total': 3, 'free': 0},
        {'no': '104', 'size': '3 sharing', 'total': 3, 'free': 3},
        {'no': '201', 'size': '4+ sharing', 'total': 6, 'free': 5},
        {'no': 'G1', 'size': '4+ sharing', 'total': 4, 'free': 0},
      ],
    };

/// A guest house that is full on [full].
Map<String, dynamic> guestBody({List<String> full = const [], String title = 'Lake View Guest House'}) => {...homeBody(title: title), 'cat': 'guest', 'size': 'Double room', 'rent': 1400, 'maintenance': 0, 'unit': '', 'floor': 0, 'floors': 0, 'more': {'guests': '3', 'bathKind': 'Attached'}, 'checkIn': '13:30', 'checkOut': '11:00', 'full': full};

Map<String, dynamic> homeBody({List<String> photos = const ['u01', 'u13'], String title = 'Sunny 2 BHK with a long title to test'}) => {
      'phone': '9876543210', 'cat': 'flat', 'title': title, 'about': 'Near the park.', 'rent': 125000, 'deposit': 1250000, 'maintenance': 2500, 'size': '2 BHK', 'furnishing': 'Semi', 'tenants': 'Family',
      'amenities': ['Wi-Fi', 'Lift'], 'photos': photos, 'area': 'Madhapur', 'address': 'Behind Image Hospital', 'lat': 17.449, 'lng': 78.391,
      'building': 'Lake View Residency', 'unit': '302', 'showUnit': false, 'floor': 3, 'floors': 5, 'beds': 0, 'views': 9, 'calls': 2,
      'more': {'ready': 'Now', 'bath': '2', 'parking': 'Bike and car', 'sqft': '1150', 'facing': 'East'},
    };

/// A shop on the main road.
Map<String, dynamic> shopBody({String title = 'Corner shop on the main road'}) => {
      ...homeBody(title: title, photos: ['s01', 's02']), 'cat': 'shop', 'size': 'Ground floor', 'rent': 35000, 'deposit': 210000, 'tenants': 'Anyone', 'unit': '', 'floor': 0, 'amenities': ['Shutter', 'Corner'],
      'more': {'ready': 'Now', 'sqft': '400', 'road': 'Main road', 'washroom': 'Own', 'suits': 'Clothes, medical, salon'},
    };
