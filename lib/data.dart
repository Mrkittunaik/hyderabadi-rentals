import 'dart:math';

const maxPhotos = 6;

class Area {
  const Area(this.name, this.lat, this.lng, this.photo);
  final String name;
  final double lat, lng;
  final String photo;
}

const areas = [
  Area('Madhapur', 17.4483, 78.3915, 'u10'),
  Area('Gachibowli', 17.4401, 78.3489, 'u37'),
  Area('Kondapur', 17.4622, 78.3568, 'u39'),
  Area('HITEC City', 17.4435, 78.3772, 'w04'),
  Area('Kukatpally', 17.4948, 78.3996, 'u36'),
  Area('Ameerpet', 17.4375, 78.4483, 'u34'),
  Area('Banjara Hills', 17.4156, 78.4347, 'u23'),
  Area('Jubilee Hills', 17.4325, 78.4073, 'u11'),
  Area('Begumpet', 17.4447, 78.4664, 'u32'),
  Area('Secunderabad', 17.4399, 78.4983, 'u22'),
  Area('Miyapur', 17.4969, 78.3548, 'u39'),
  Area('Manikonda', 17.4024, 78.3753, 'u37'),
  Area('Mehdipatnam', 17.3958, 78.4312, 'u36'),
  Area('Charminar', 17.3616, 78.4747, 'w06'),
  Area('Dilsukhnagar', 17.3688, 78.5247, 'u34'),
  Area('LB Nagar', 17.3457, 78.5522, 'u10'),
  Area('Uppal', 17.4058, 78.5591, 'u36'),
];

/// Middle of the city, and how far out the app serves.
const cityLat = 17.4065, cityLng = 78.4772, cityKm = 45.0;

Area areaByName(String n) => areas.firstWhere((a) => a.name == n, orElse: () => areas.first);
Area nearestArea(double lat, double lng) => areas.reduce((a, b) => km(lat, lng, a.lat, a.lng) <= km(lat, lng, b.lat, b.lng) ? a : b);

/// Straight-line distance in kilometres.
double km(double lat1, double lng1, double lat2, double lng2) {
  double r(double d) => d * pi / 180;
  final a = pow(sin(r(lat2 - lat1) / 2), 2) + cos(r(lat1)) * cos(r(lat2)) * pow(sin(r(lng2 - lng1) / 2), 2);
  return 12742 * asin(sqrt(a));
}

String fmtKm(double d) => d < 1 ? '${max(50, (d * 20).round() * 50)} m' : '${d.toStringAsFixed(d < 10 ? 1 : 0)} km';

class Category {
  const Category(this.id, this.label, this.one, this.photo, this.sizes);
  final String id, label, one, photo;

  /// Choices for the size of the place: sharing for hostels, BHK for homes.
  final List<String> sizes;
  bool get hasBeds => id == 'hostel' || id == 'coliving';

  /// Let by the day.
  bool get daily => id == 'guest';
  String get sizeLabel => hasBeds ? 'Sharing' : 'Size';

  /// What the number on the door is called.
  String get unitLabel => switch (id) { 'flat' => 'Flat number', 'house' => 'House number', 'villa' => 'Villa number', _ => 'Room number' };
  String get buildingLabel => switch (id) { 'hostel' => 'Hostel or PG name', 'flat' => 'Apartment name', 'villa' => 'Community name', 'guest' => 'Guest house name', _ => 'Building name' };
}

const _bhk = ['1 BHK', '2 BHK', '3 BHK', '4+ BHK'];
const _share = ['Single', '2 sharing', '3 sharing', '4+ sharing'];
const categories = [
  Category('hostel', 'Hostels & PG', 'Hostel / PG', 'u07', _share),
  Category('room', 'Rooms', 'Room', 'u09', ['Single room', '1 RK', 'Shared room', 'Penthouse room']),
  Category('flat', 'Flats', 'Flat', 'u34', _bhk),
  Category('house', 'Houses', 'House', 'u22', _bhk),
  Category('villa', 'Villas', 'Villa', 'u11', _bhk),
  Category('coliving', 'Co-living', 'Co-living', 'u29', _share),
  Category('guest', 'Guest houses', 'Guest house', 'u21', ['Single room', 'Double room', 'Family room', 'Whole place']),
];
Category categoryById(String id) => categories.firstWhere((c) => c.id == id, orElse: () => categories.first);

const tenantTypes = ['Anyone', 'Family', 'Bachelors', 'Boys', 'Girls'];
const furnishings = ['Furnished', 'Semi', 'Unfurnished'];
const amenityList = ['Wi-Fi', 'AC', 'Food', 'Parking', 'Lift', 'Power backup', 'Water 24x7', 'Security', 'Washing machine', 'Geyser', 'Balcony', 'Near metro', 'Attached bath', 'Kitchen', 'Fridge', 'TV', 'CCTV', 'Gym', 'Pets allowed', 'No curfew'];

/// Hostels count seaters: Single is a 1 seater, 3 sharing a 3 seater.
String seatName(String size) => switch (size) { 'Single' => '1 seater', '2 sharing' => '2 seater', '3 sharing' => '3 seater', '4+ sharing' => '4+ seater', _ => size };
int sizeBeds(String size) => switch (size) { 'Single' => 1, '2 sharing' => 2, '3 sharing' => 3, _ => 4 };

/// One numbered room of a hostel.
class Room {
  const Room(this.no, this.size, this.total, this.free);
  final String no, size;
  final int total, free;
  Map<String, dynamic> toJson() => {'no': no, 'size': size, 'total': total, 'free': free};
}

/// By number, so 20 comes before 101.
List<Room> sortRooms(List<Room> l) {
  int n(Room r) => int.tryParse(RegExp(r'\d+').firstMatch(r.no)?[0] ?? '') ?? 0;
  String word(Room r) => r.no.replaceAll(RegExp(r'\d'), '');
  return l..sort((a, b) => word(a) != word(b) ? word(a).compareTo(word(b)) : n(a).compareTo(n(b)));
}

/// Another kind of room in the same place, with its own rent.
class RoomOption {
  const RoomOption(this.size, this.rent, [this.beds = 0]);
  final String size;
  final int rent, beds;
}

class Listing {
  Listing({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.phone,
    required this.cat,
    required this.title,
    required this.about,
    required this.rent,
    required this.deposit,
    this.maintenance = 0,
    required this.size,
    required this.furnishing,
    required this.tenants,
    required this.amenities,
    required this.photos,
    required this.area,
    required this.address,
    required this.lat,
    required this.lng,
    required this.postedAt,
    required this.endsAt,
    this.building = '',
    this.unit = '',
    this.showUnit = false,
    this.floor = 0,
    this.floors = 0,
    this.beds = 0,
    this.options = const [],
    this.rooms = const [],
    this.checkIn = '12:00',
    this.checkOut = '11:00',
    this.full = const {},
    this.rented = false,
    this.hidden,
    this.sample = false,
  });

  final String id, ownerId, ownerName, phone, cat, title, about, size, furnishing, tenants, area, address, building;

  /// Room, flat or house number. Empty for others unless the owner shows it.
  final String unit;
  final bool showUnit;

  /// 0 is the ground floor. [floors] is 0 when not given.
  final int rent, deposit, maintenance, floor, floors, beds;
  final List<String> amenities;

  /// Bundled photo names, server photo names, or `data:` with a new photo in base64.
  final List<String> photos;
  final double lat, lng;
  final DateTime postedAt, endsAt;
  final bool rented, sample;

  /// Rooms of other sizes here. [size], [rent] and [beds] are the first kind.
  final List<RoomOption> options;

  /// Numbered rooms of a hostel or co-living home.
  final List<Room> rooms;

  /// A guest house: times as 14:30, and the days it is full, as 2026-12-31.
  final String checkIn, checkOut;
  final Set<String> full;
  bool freeOn(DateTime d) => !full.contains(dayKey(d));

  /// Every kind of room, cheapest first.
  List<RoomOption> get kinds => [RoomOption(size, rent, beds), ...options]..sort((a, b) => a.rent.compareTo(b.rent));

  /// Cheapest rent, of beds that are free when some are.
  int get lowest => (rooms.isEmpty ? null : kinds.where((k) => k.beds > 0).firstOrNull ?? kinds.first)?.rent ?? kinds.first.rent;
  int get freeBeds => kinds.fold(0, (n, k) => n + k.beds);

  /// Hostels and co-living charge for each bed.
  String get per => category.hasBeds ? 'a bed, a month' : span;
  String get span => category.daily ? 'a day' : 'a month';

  /// For putting day and month prices in one order.
  int get monthly => category.daily ? lowest * 30 : lowest;

  /// Why the app's team took it down, if they did.
  final String? hidden;

  Category get category => categoryById(cat);
  bool expired(DateTime now) => !now.isBefore(endsAt);

  /// Whole days left, counting a part day as one.
  int daysLeft(DateTime now) => expired(now) ? 0 : max(1, (endsAt.difference(now).inMinutes / 1440).ceil());
  int get totalDays => max(1, (endsAt.difference(postedAt).inHours / 24).round());
  String get floorText => floor == 0 ? (floors > 0 ? 'Ground, of $floors' : 'Ground') : (floors > 0 ? '$floor of $floors' : '$floor');

  Listing withBeds(int beds, List<RoomOption> options) => Listing(
        id: id, ownerId: ownerId, ownerName: ownerName, phone: phone, cat: cat, title: title, about: about, rent: rent, deposit: deposit, maintenance: maintenance, size: size, furnishing: furnishing, tenants: tenants,
        amenities: amenities, photos: photos, area: area, address: address, lat: lat, lng: lng, postedAt: postedAt, endsAt: endsAt, building: building, unit: unit, showUnit: showUnit, floor: floor, floors: floors,
        beds: beds, options: options, rooms: rooms, checkIn: checkIn, checkOut: checkOut, full: full, rented: rented, hidden: hidden, sample: sample,
      );

  /// What the server needs to publish or change it.
  Map<String, dynamic> toJson(List<String> uploaded) => {
        'phone': phone, 'cat': cat, 'title': title, 'about': about, 'rent': rent, 'deposit': deposit, 'maintenance': maintenance, 'size': size, 'furnishing': furnishing, 'tenants': tenants,
        'amenities': amenities, 'photos': uploaded, 'area': area, 'address': address, 'lat': lat, 'lng': lng,
        'building': building, 'unit': unit, 'showUnit': showUnit, 'floor': floor, 'floors': floors, 'beds': beds,
        'options': [for (final o in options) {'size': o.size, 'rent': o.rent, 'beds': o.beds}],
        if (rooms.isNotEmpty) 'rooms': rooms,
        if (category.daily) ...{'checkIn': checkIn, 'checkOut': checkOut, 'full': full.toList()},
      };

  factory Listing.fromJson(Map<String, dynamic> j) => Listing(
        id: j['id'], ownerId: j['ownerId'], ownerName: j['ownerName'], phone: j['phone'], cat: j['cat'], title: j['title'], about: j['about'],
        rent: j['rent'], deposit: j['deposit'], maintenance: j['maintenance'], size: j['size'], furnishing: j['furnishing'], tenants: j['tenants'],
        amenities: List<String>.from(j['amenities']), photos: List<String>.from(j['photos']), area: j['area'], address: j['address'],
        lat: (j['lat'] as num).toDouble(), lng: (j['lng'] as num).toDouble(),
        postedAt: DateTime.fromMillisecondsSinceEpoch(j['postedAt']), endsAt: DateTime.fromMillisecondsSinceEpoch(j['endsAt']),
        building: j['building'], unit: j['unit'], showUnit: j['showUnit'], floor: j['floor'], floors: j['floors'], beds: j['beds'], options: [for (final o in j['options'] ?? const []) RoomOption(o['size'], o['rent'], o['beds'])], rooms: [for (final r in j['rooms'] ?? const []) Room(r['no'], r['size'], r['total'], r['free'])], checkIn: j['checkIn'] ?? '12:00', checkOut: j['checkOut'] ?? '11:00', full: {...?(j['full'] as List?)?.cast<String>()}, rented: j['rented'], hidden: j['hidden'],
      );
}

class Note {
  Note(this.text, this.time, {this.listingId, this.pic = 'bell', this.read = false});
  final String text, pic;
  final DateTime time;
  final String? listingId;
  bool read;
}

/// Other seaters of an example hostel. One of them is full.
List<RoomOption> _kinds(String cat, String size, int rent, int seed) => cat != 'hostel' && cat != 'coliving'
    ? const []
    : [for (final (n, z) in _share.indexed) if (z != size && n < 3) RoomOption(z, (rent * (1 + (_share.indexOf(size) - n) * .3) / 500).round() * 500, (n + seed) % 3)];

/// Rooms for an example hostel, with the beds shared out over them.
List<Room> _sampleRooms(int seed, List<RoomOption> kinds) => [
      for (final (f, k) in kinds.indexed)
        for (var i = 0; i < 4; i++) Room('${f + 1}0${i + 1}', k.size, sizeBeds(k.size), k.beds == 0 ? 0 : (seed + i * 3 + f) % (sizeBeds(k.size) + 1)),
    ];

/// Counts the free beds of each kind from the rooms, as the server does.
Listing _counted(Listing l) {
  if (l.rooms.isEmpty) return l;
  int free(String z) => l.rooms.fold(0, (n, r) => n + (r.size == z ? r.free : 0));
  return l.withBeds(free(l.size), [for (final o in l.options) RoomOption(o.size, o.rent, free(o.size))]);
}

/// Example homes, dated from [now] so some are always up. They have no real owner.
List<Listing> sampleListings(DateTime now) {
  const rows = [
    // category, title, area, rent, deposit, size, furnishing, tenants, photos, amenities, days ago
    ('flat', 'Bright 2 BHK near metro', 'Madhapur', 32000, 64000, '2 BHK', 'Semi', 'Family', 'u01 u13 u09 u14', 'Lift,Parking,Power backup,Near metro,Kitchen,CCTV', 0),
    ('hostel', 'Boys hostel with food', 'Madhapur', 7500, 5000, '3 sharing', 'Furnished', 'Boys', 'u07 u20 u14', 'Wi-Fi,Food,Water 24x7,Washing machine', 1),
    ('coliving', 'Co-living for IT folks', 'HITEC City', 14500, 15000, 'Single', 'Furnished', 'Bachelors', 'u29 u28 u31 u30', 'Wi-Fi,AC,Power backup,Security,Gym,TV,No curfew', 0),
    ('room', 'Quiet single room', 'Kondapur', 9000, 18000, 'Single room', 'Furnished', 'Anyone', 'u09 u17 u14', 'Wi-Fi,Geyser,Water 24x7,Attached bath,No curfew', 2),
    ('villa', 'Pool villa, gated community', 'Jubilee Hills', 185000, 550000, '4+ BHK', 'Furnished', 'Family', 'u11 u18 u19 u31', 'AC,Parking,Security,Power backup,Gym,Pets allowed,CCTV', 1),
    ('flat', '3 BHK with city view', 'Gachibowli', 48000, 96000, '3 BHK', 'Semi', 'Family', 'u03 u16 u21 u30', 'Lift,Parking,Security,Balcony,Gym,Kitchen', 0),
    ('hostel', 'Girls PG, home food', 'Ameerpet', 8000, 4000, '2 sharing', 'Furnished', 'Girls', 'u20 u07 u30', 'Wi-Fi,Food,Security,Near metro,CCTV,Fridge', 0),
    ('house', 'Independent house, garden', 'Secunderabad', 38000, 114000, '3 BHK', 'Unfurnished', 'Family', 'u22 u26 u27 u31', 'Parking,Water 24x7,Balcony,Pets allowed,Kitchen', 3),
    ('flat', '1 BHK for a small family', 'Kukatpally', 15500, 31000, '1 BHK', 'Unfurnished', 'Family', 'u36 u15 u13', 'Lift,Water 24x7,Near metro', 1),
    ('room', 'Penthouse room with light', 'Banjara Hills', 16000, 32000, 'Penthouse room', 'Semi', 'Bachelors', 'u35 u02 u14', 'Wi-Fi,Balcony,Geyser', 4),
    ('coliving', 'Furnished shared home', 'Gachibowli', 11000, 11000, '2 sharing', 'Furnished', 'Anyone', 'u40 u21 u16', 'Wi-Fi,AC,Washing machine,Food,Fridge,TV', 2),
    ('villa', 'Modern villa with lawn', 'Banjara Hills', 145000, 435000, '4+ BHK', 'Furnished', 'Family', 'u23 u25 u08 u30', 'AC,Parking,Security,Balcony', 2),
    ('flat', 'New 2 BHK, ready to move', 'Kondapur', 28000, 56000, '2 BHK', 'Semi', 'Anyone', 'u39 u40 u31 u28', 'Lift,Parking,Power backup', 1),
    ('house', 'White duplex on quiet lane', 'Begumpet', 55000, 165000, '4+ BHK', 'Semi', 'Family', 'u32 u18 u08 u13', 'Parking,Security,Geyser', 0),
    ('hostel', 'Budget hostel by the metro', 'Dilsukhnagar', 5500, 3000, '4+ sharing', 'Furnished', 'Boys', 'u07 u20', 'Food,Water 24x7,Near metro', 5),
    ('flat', 'Family 2 BHK, top floor', 'Miyapur', 19500, 39000, '2 BHK', 'Unfurnished', 'Family', 'u37 u15 u16', 'Lift,Parking,Near metro', 2),
    ('room', '1 RK near offices', 'Manikonda', 10500, 21000, '1 RK', 'Semi', 'Bachelors', 'u17 u09 u30', 'Geyser,Water 24x7,Parking,Attached bath,Kitchen', 0),
    ('house', 'Old city family house', 'Charminar', 21000, 63000, '3 BHK', 'Unfurnished', 'Family', 'u26 u25 u27', 'Water 24x7,Balcony', 3),
    ('flat', 'Airy 3 BHK in a tower', 'Uppal', 26000, 52000, '3 BHK', 'Semi', 'Family', 'u10 u29 u21', 'Lift,Parking,Security,Near metro', 1),
    ('coliving', 'Women-only co-living', 'Madhapur', 13000, 13000, '2 sharing', 'Furnished', 'Girls', 'u28 u02 u31', 'Wi-Fi,AC,Security,Food', 3),
    ('villa', 'Glass villa under the tree', 'Gachibowli', 160000, 480000, '4+ BHK', 'Furnished', 'Family', 'u12 u18 u19', 'AC,Parking,Security', 4),
    ('flat', 'Simple 1 BHK for bachelors', 'Mehdipatnam', 13500, 27000, '1 BHK', 'Unfurnished', 'Bachelors', 'u34 u01 u14', 'Water 24x7,Parking', 0),
    ('house', 'Two-floor house for rent', 'LB Nagar', 24000, 72000, '3 BHK', 'Semi', 'Anyone', 'u05 u26 u27', 'Parking,Near metro', 2),
    ('guest', 'Guest house near HITEC City', 'Madhapur', 1400, 0, 'Double room', 'Furnished', 'Anyone', 'u21 u08 u14 u26', 'Wi-Fi,AC,Attached bath,TV,Food', 0),
    ('guest', 'Family stay by the lake', 'Banjara Hills', 2600, 1000, 'Family room', 'Furnished', 'Family', 'u27 u19 u30 u12', 'Wi-Fi,AC,Attached bath,Parking,Kitchen', 1),
    ('villa', 'Poolside villa for a year', 'Kondapur', 130000, 390000, '4+ BHK', 'Semi', 'Family', 'u24 u25 u21', 'Parking,Security,Balcony', 5),
  ];
  return [
    for (final (i, r) in rows.indexed)
      _counted(Listing(
        id: 's$i', ownerId: 'sample', ownerName: 'Sample owner', phone: '', cat: r.$1, title: r.$2, area: r.$3, rent: r.$4, deposit: r.$5, size: r.$6, furnishing: r.$7, tenants: r.$8,
        photos: r.$9.split(' '), amenities: r.$10.split(','), maintenance: r.$1 == 'flat' ? 2000 : 0, address: 'Near main road, ${r.$3}',
        about: 'A clean, well-kept place in ${r.$3} with shops, buses and food close by. Ready to move in. This is an example post.',
        // Spread around the middle of the area.
        lat: areaByName(r.$3).lat + ((i * 37) % 11 - 5) * .0014, lng: areaByName(r.$3).lng + ((i * 53) % 11 - 5) * .0014,
        postedAt: now.subtract(Duration(days: r.$11, hours: 2 + i % 9)), endsAt: now.add(Duration(days: 7 - r.$11, hours: -2 - i % 9)), sample: true,
        building: const ['Lake View Residency', 'Sri Sai Nilayam', 'Green Heights', 'Pearl Towers'][i % 4], floor: r.$1 == 'house' || r.$1 == 'villa' ? 0 : 1 + i % 5, floors: r.$1 == 'house' || r.$1 == 'villa' ? 2 : 6, beds: r.$1 == 'hostel' || r.$1 == 'coliving' ? 1 + i % 4 : 0,
        full: r.$1 == 'guest' ? {for (final n in [0 + i % 2, 3, 4, 8, 9, 15, 16, 17]) dayKey(DateTime(now.year, now.month, now.day + n))} : const {},
        options: _kinds(r.$1, r.$6, r.$4, i),
        rooms: r.$1 == 'hostel' || r.$1 == 'coliving' ? _sampleRooms(i, [RoomOption(r.$6, r.$4, 1), ..._kinds(r.$1, r.$6, r.$4, i)]) : const [],
      )),
  ];
}

String initialsOf(String name) => name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();

/// Rupees with Indian commas: 1,85,000.
String money(int n) {
  final s = '$n';
  if (s.length <= 3) return '₹$s';
  final head = s.substring(0, s.length - 3).replaceAllMapped(RegExp(r'\B(?=(\d{2})+$)'), (_) => ',');
  return '₹$head,${s.substring(s.length - 3)}';
}

/// Short rupees for map pins: ₹32k, ₹1.9L.
String moneyShort(int n) => n >= 100000 ? '₹${(n / 100000).toStringAsFixed(1).replaceFirst('.0', '')}L' : n >= 1000 ? '₹${(n / 1000).toStringAsFixed(1).replaceFirst('.0', '')}k' : '₹$n';

/// How far ahead a guest house can be checked.
const stayDays = 120;
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String dayKey(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// 14:30 as 2:30 pm.
String fmtClock(String t) {
  final p = t.split(':'), h = int.parse(p[0]);
  return '${h % 12 == 0 ? 12 : h % 12}${p[1] == '00' ? '' : ':${p[1]}'} ${h < 12 ? 'am' : 'pm'}';
}

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _day = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String fmtDate(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';
String fmtDay(DateTime d) => '${_day[d.weekday - 1]}, ${d.day} ${_mon[d.month - 1]}';
String ago(DateTime d, DateTime now) {
  final m = now.difference(d);
  if (m.inMinutes < 1) return 'Just now';
  if (m.inHours < 1) return '${m.inMinutes} min ago';
  if (m.inHours < 24) return m.inHours == 1 ? '1 hour ago' : '${m.inHours} hours ago';
  return m.inDays == 1 ? '1 day ago' : '${m.inDays} days ago';
}
