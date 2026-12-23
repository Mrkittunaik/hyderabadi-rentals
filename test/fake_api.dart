import 'dart:typed_data';

import 'package:hyderabadi_rentals/api.dart';

/// Stands in for the server in page tests: the same answers, kept in memory.
class FakeApi extends Api {
  FakeApi(this.now) : super(base: 'http://test');
  final DateTime Function() now;
  final homes = <Map<String, dynamic>>[];
  final people = <String, (Map<String, dynamic>, String)>{};
  Map<String, dynamic> config = {'postDays': 7, 'maxPosts': 10, 'examples': true, 'notice': '', 'supportPhone': '', 'minBuild': 0, 'release': null};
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

  Map<String, dynamic> get _sync {
    final t = now().millisecondsSinceEpoch;
    return {
      'user': me, 'config': config, 'left': 10 - published, 'nextAt': null, 'now': t,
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
        me!['name'] = body!['name'] ?? me!['name'];
        return {'user': me};
      case 'POST homes' when parts.length == 1:
        published++;
        return {'id': add(body!)['id'], ..._sync};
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

Map<String, dynamic> homeBody({List<String> photos = const ['u01', 'u13'], String title = 'Sunny 2 BHK with a long title to test'}) => {
      'phone': '9876543210', 'cat': 'flat', 'title': title, 'about': 'Near the park.', 'rent': 125000, 'deposit': 1250000, 'maintenance': 2500, 'size': '2 BHK', 'furnishing': 'Semi', 'tenants': 'Family',
      'amenities': ['Wi-Fi', 'Lift'], 'photos': photos, 'area': 'Madhapur', 'address': 'Behind Image Hospital', 'lat': 17.449, 'lng': 78.391,
      'building': 'Lake View Residency', 'unit': '302', 'showUnit': false, 'floor': 3, 'floors': 5, 'beds': 0,
    };
