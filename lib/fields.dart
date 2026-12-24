/// One more thing an owner can tell about a place. The server keeps the same list.
class Extra {
  const Extra(this.key, this.label, {this.options = const [], this.digits = 0, this.unit = '', this.hint = '', this.need = false});
  final String key, label, unit, hint;

  /// Choices. When empty it is a number of [digits], or words.
  final List<String> options;
  final int digits;

  /// Must be filled in before posting.
  final bool need;

  /// How the answer reads on the page of the place.
  String show(String v) => unit.isEmpty ? v : '$v $unit';
}

const _bath = Extra('bath', 'Bathrooms', options: ['1', '2', '3', '4+'], need: true);
const _bathKind = Extra('bathKind', 'Bathroom', options: ['Attached', 'Shared'], need: true);
const _balcony = Extra('balcony', 'Balconies', options: ['None', '1', '2', '3+']);
const _sqft = Extra('sqft', 'Size of the place (sq ft)', digits: 6, unit: 'sq ft', hint: '1100');
const _space = Extra('sqft', 'Size of the place (sq ft)', digits: 6, unit: 'sq ft', hint: '400', need: true);
const _plot = Extra('plot', 'Plot size (sq yards)', digits: 5, unit: 'sq yards', hint: '200');
const _parking = Extra('parking', 'Parking', options: ['None', 'Bike', 'Car', 'Bike and car'], need: true);
const _parkingToo = Extra('parking', 'Parking', options: ['None', 'Bike', 'Car', 'Bike and car']);
const _water = Extra('water', 'Water', options: ['City water', 'Borewell', 'Both']);
const _facing = Extra('facing', 'Facing', options: ['East', 'West', 'North', 'South']);
const _age = Extra('age', 'Age of the building', options: ['New', 'Under 5 years', '5 to 10 years', 'Over 10 years']);
const _ready = Extra('ready', 'Ready to move in', options: ['Now', 'In 15 days', 'In a month'], need: true);
const _stay = Extra('stay', 'Shortest stay', options: ['Any', '3 months', '6 months', '11 months']);
const _lease = Extra('lease', 'Shortest lease', options: ['11 months', '1 year', '3 years', '5 years']);
const _notice = Extra('notice', 'Notice before leaving', options: ['None', '15 days', '1 month', '2 months']);
const _diet = Extra('diet', 'Food at home', options: ['Anything', 'Only veg']);
const _bargain = Extra('bargain', 'Can the rent be discussed?', options: ['Yes', 'No']);
const _by = Extra('by', 'You are the', options: ['Owner', 'Agent', 'Caretaker']);
const _meals = Extra('meals', 'Food', options: ['Included', 'Extra cost', 'Not given'], need: true);
const _mealsToo = Extra('meals', 'Food', options: ['Included', 'Extra cost', 'Not given']);
const _bill = Extra('bill', 'Electricity bill', options: ['Included', 'Extra'], need: true);
const _gate = Extra('gate', 'Gate closes', options: ['Never', '9 pm', '10 pm', '11 pm']);
const _visitors = Extra('visitors', 'Visitors', options: ['Allowed', 'Daytime only', 'Not allowed']);
const _road = Extra('road', 'Where it stands', options: ['Main road', 'Inside lane', 'Inside a building'], need: true);
const _washroom = Extra('washroom', 'Washroom', options: ['Own', 'Shared', 'None']);
const _power = Extra('power', 'Power supply (kW)', digits: 4, unit: 'kW', hint: '5');
const _front = Extra('front', 'Width of the front (ft)', digits: 4, unit: 'ft', hint: '12');
const _height = Extra('height', 'Ceiling height (ft)', digits: 3, unit: 'ft', hint: '11');
const _seats = Extra('seats', 'Seats it holds', digits: 4, hint: '20');
const _suits = Extra('suits', 'Good for', hint: 'Clothes, medical, salon');

const _home = [_ready, _bath, _parking, _sqft, _balcony, _water, _facing, _age, _stay, _notice, _diet, _bargain, _by];
const _shared = [_meals, _bill, _bathKind, _gate, _visitors, _parkingToo, _stay, _notice, _by];
const _work = [_washroom, _parkingToo, _power, _lease, _notice, _age, _suits, _bargain, _by];

/// What can be told about each type of place, the needed ones first.
List<Extra> extrasFor(String cat) => switch (cat) {
      'hostel' || 'coliving' => _shared,
      'room' => const [_ready, _bathKind, Extra('kitchen', 'Kitchen', options: ['Own', 'Shared', 'None']), _sqft, _parkingToo, _water, _stay, _notice, _diet, _bargain, _by],
      'house' || 'villa' => const [_ready, _bath, _parking, _sqft, _plot, _balcony, _water, _facing, _age, _stay, _notice, _diet, _bargain, _by],
      'guest' => const [Extra('guests', 'Most guests', options: ['1', '2', '3', '4', '5 or more'], need: true), _bathKind, _mealsToo, _parkingToo, Extra('cancel', 'If they cancel', options: ['Full refund', 'Part refund', 'No refund']), _by],
      'shop' => const [_ready, _space, _road, _front, ..._work],
      'showroom' => const [_ready, _space, _road, _front, _height, ..._work],
      'office' => const [_ready, _space, _road, _seats, Extra('cabins', 'Cabins', digits: 3, hint: '2'), Extra('hours', 'Open', options: ['Any time', 'Office hours']), ..._work],
      'mall' => const [_ready, _space, _front, ..._work],
      'godown' => const [_ready, _space, _road, Extra('truck', 'What can reach it', options: ['Truck', 'Small van', 'Bike only'], need: true), Extra('dock', 'Loading platform', options: ['Yes', 'No']), _height, ..._work],
      'eatery' => const [_ready, _space, _road, Extra('cooking', 'Kitchen', options: ['Ready to use', 'Empty'], need: true), Extra('gas', 'Gas line', options: ['Yes', 'No']), Extra('exhaust', 'Chimney or exhaust', options: ['Yes', 'No']), _seats, ..._work],
      _ => _home,
    };
