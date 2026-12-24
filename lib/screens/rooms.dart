import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../ui.dart';

/// Each category has its own colour, a lighter one in dark mode.
Color catColor(BuildContext context, String cat) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (cat) {
    'hostel' => dark ? const Color(0xFFFF9A6B) : const Color(0xFFC9400A),
    'coliving' => dark ? const Color(0xFF3DCB7C) : const Color(0xFF0B7F3F),
    'room' => dark ? const Color(0xFFB99CFF) : const Color(0xFF7A3FF2),
    'guest' => dark ? const Color(0xFFFFD25E) : const Color(0xFF8A6500),
    'flat' => dark ? const Color(0xFF5CD6CF) : const Color(0xFF0A7D78),
    'house' || 'godown' => dark ? const Color(0xFFDDB98A) : const Color(0xFF7A5230),
    'shop' => dark ? const Color(0xFFFF8080) : const Color(0xFFC8102E),
    'showroom' => dark ? const Color(0xFFB99CFF) : const Color(0xFF7A3FF2),
    'office' => dark ? const Color(0xFF5CD6CF) : const Color(0xFF0A7D78),
    'eatery' => dark ? const Color(0xFF3DCB7C) : const Color(0xFF0B7F3F),
    _ => dark ? const Color(0xFFFF8DB8) : const Color(0xFFC2185B),
  };
}

IconData catIcon(String cat) => switch (cat) {
      'hostel' => Icons.bed_rounded,
      'coliving' => Icons.groups_rounded,
      'room' => Icons.meeting_room_rounded,
      'flat' => Icons.apartment_rounded,
      'house' => Icons.house_rounded,
      'guest' => Icons.luggage_rounded,
      'shop' => Icons.storefront_rounded,
      'showroom' => Icons.checkroom_rounded,
      'office' => Icons.business_center_rounded,
      'mall' => Icons.local_mall_rounded,
      'godown' => Icons.warehouse_rounded,
      'eatery' => Icons.local_cafe_rounded,
      _ => Icons.villa_rounded,
    };

/// The category's name on its own colour.
class CatTag extends StatelessWidget {
  const CatTag(this.cat, {super.key});
  final Category cat;
  @override
  Widget build(BuildContext context) {
    final on = Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: catColor(context, cat.id), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(catIcon(cat.id), size: 13, color: on),
        const SizedBox(width: 4),
        Flexible(child: T.b(cat.one, size: 11.5, color: on, lines: 1)),
      ]),
    );
  }
}

/// Every seater of a hostel on a line of its own: 1 seater, its price, 3 left.
/// Tapping a line opens its room numbers. Full ones turn pale and say so.
class SeatLines extends StatefulWidget {
  const SeatLines(this.l, {super.key, required this.onRoom, this.owner = false});
  final Listing l;
  final ValueChanged<Room>? onRoom;

  /// Owners see only the seaters they have, and can open full ones.
  final bool owner;
  @override
  State<SeatLines> createState() => _SeatLinesState();
}

class _SeatLinesState extends State<SeatLines> {
  String? _z;

  @override
  Widget build(BuildContext context) {
    final l = widget.l, c = context.c, still = MediaQuery.disableAnimationsOf(context);
    final sizes = [for (final z in categoryById('hostel').sizes) if (!widget.owner || l.kinds.any((k) => k.size == z)) z];
    return Box(
      outline: true,
      radius: 16,
      pad: EdgeInsets.zero,
      child: Column(children: [
        for (final (i, z) in sizes.indexed) ...[
          if (i > 0) Container(height: 1, color: c.line),
          _line(context, z),
          AnimatedSize(
            duration: Duration(milliseconds: still ? 0 : 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _z != z
                ? const SizedBox(width: double.infinity)
                : Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: RoomGrid(l.rooms.where((r) => r.size == z).toList(), cat: l.cat, onTap: widget.onRoom)),
          ),
        ],
      ]),
    );
  }

  Widget _line(BuildContext context, String z) {
    final l = widget.l, c = context.c, k = l.kinds.where((k) => k.size == z).firstOrNull, left = k?.beds ?? 0, on = _z == z;
    final opens = l.rooms.any((r) => r.size == z) && (left > 0 || widget.owner);
    return Semantics(
      button: opens,
      expanded: opens ? on : null,
      child: InkWell(
        onTap: opens ? () => setState(() => _z = on ? null : z) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
          child: Row(children: [
            Expanded(
              flex: 5,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T(seatName(z), size: 15, w: FontWeight.w700, color: left > 0 ? c.ink : c.sub, lines: 1),
                if (k != null) Sub('${money(k.rent)} a bed', size: 12.5, lines: 1),
              ]),
            ),
            gap8,
            Expanded(flex: 4, child: T.b(left > 0 ? '$left left' : 'Not available', size: left > 0 ? 15 : 13, color: left > 0 ? c.ok : c.sub, align: TextAlign.right, lines: 1)),
            SizedBox(width: 28, child: opens ? AnimatedRotation(turns: on ? .25 : 0, duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 220), child: Icon(Icons.chevron_right_rounded, color: c.sub)) : null),
          ]),
        ),
      ),
    );
  }
}

/// Room numbers side by side with a dot for each bed: filled when it is free.
class RoomGrid extends StatelessWidget {
  const RoomGrid(this.rooms, {super.key, required this.cat, this.onTap, this.last});
  final List<Room> rooms;
  final String cat;
  final ValueChanged<Room>? onTap;

  /// An extra tile at the end, such as Add.
  final Widget? last;

  @override
  Widget build(BuildContext context) {
    final columns = tight(context) ? 3 : 4, tiles = [for (final r in rooms) _tile(context, r), ?last];
    return Column(spacing: 8, children: [
      for (var i = 0; i < tiles.length; i += columns)
        IntrinsicHeight(
          child: Row(spacing: 8, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var j = i; j < i + columns; j++) Expanded(child: j < tiles.length ? tiles[j] : const SizedBox()),
          ]),
        ),
    ]);
  }

  Widget _tile(BuildContext context, Room r) {
    final c = context.c, open = r.free > 0, tone = catColor(context, cat);
    return Semantics(
      button: onTap != null,
      label: 'Room ${r.no}, ${seatName(r.size)}, ${open ? '${r.free} of ${r.total} free' : 'full'}',
      excludeSemantics: true,
      child: Press(
        enabled: onTap != null,
        child: Material(
          color: open ? tone.withValues(alpha: .12) : c.fill,
          borderRadius: BorderRadius.circular(13),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap == null ? null : () => onTap!(r),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                FittedBox(fit: BoxFit.scaleDown, child: T(r.no, size: 16, w: FontWeight.w700, color: open ? c.ink : c.sub, lines: 1)),
                const SizedBox(height: 4),
                Wrap(alignment: WrapAlignment.center, spacing: 3, runSpacing: 3, children: [
                  for (var i = 0; i < min(r.total, 8); i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: i < r.free ? tone : null, shape: BoxShape.circle, border: Border.all(color: i < r.free ? tone : c.sub.withValues(alpha: .5), width: 1.2)),
                    ),
                ]),
                const SizedBox(height: 4),
                FittedBox(fit: BoxFit.scaleDown, child: T.b(open ? '${r.free} free' : 'Full', size: 11.5, color: open ? c.ok : c.sub, lines: 1)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A hostel's beds on its page. A tapped room can be asked for.
class BedPicker extends StatelessWidget {
  const BedPicker(this.l, {super.key, required this.onAsk});
  final Listing l;
  final ValueChanged<String> onAsk;

  void _room(BuildContext context, Room r) => sheet<void>(context, 'Room ${r.no}', (ctx) => [
        Center(child: Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
          for (var i = 0; i < r.total; i++) Icon(i < r.free ? Icons.bed_rounded : Icons.bed_outlined, size: 32, color: i < r.free ? catColor(ctx, l.cat) : ctx.c.sub.withValues(alpha: .4)),
        ])),
        gap12,
        T.h2(r.free == 0 ? 'Full right now' : r.free == 1 ? '1 of ${r.total} beds is free' : '${r.free} of ${r.total} beds are free', align: TextAlign.center),
        Sub('${seatName(r.size)}, ${money(l.kinds.firstWhere((k) => k.size == r.size).rent)} a bed, a month', align: TextAlign.center),
        gap24,
        if (r.free > 0)
          Btn('Ask for this room', () {
            Navigator.pop(ctx);
            onAsk('a bed in room ${r.no} (${seatName(r.size)})');
          }, icon: Icons.chat_rounded)
        else
          Btn('OK', () => Navigator.pop(ctx), ghost: true),
      ]);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Head('Beds left'),
        SeatLines(l, onRoom: (r) => _room(context, r)),
        if (l.rooms.isNotEmpty) ...[gap8, const Sub('Tap a line to see its room numbers.', size: 12.5, align: TextAlign.center)],
      ]);
}

/// Four facts that matter most for this category, in its colour.
class KeyFacts extends StatelessWidget {
  const KeyFacts(this.l, {super.key});
  final Listing l;

  @override
  Widget build(BuildContext context) {
    final furnish = (Icons.chair_rounded, 'Furnishing', furnishName(l.furnishing, shop: l.category.shop)), who = (Icons.people_alt_rounded, 'For', l.tenants), deposit = (Icons.savings_rounded, 'Deposit', l.deposit == 0 ? 'None' : money(l.deposit));
    final facts = switch (l.cat) {
      'flat' => [(Icons.apartment_rounded, 'Flat', l.size), (Icons.elevator_rounded, 'Floor', l.floorText), furnish, who],
      'room' => [(Icons.meeting_room_rounded, 'Room', l.size), (Icons.stairs_rounded, 'Floor', l.floorText), furnish, who],
      'house' => [(Icons.house_rounded, 'House', l.size), (Icons.stairs_rounded, 'Floors', l.floors == 0 ? 'Not given' : '${l.floors}'), furnish, deposit],
      'villa' => [(Icons.villa_rounded, 'Villa', l.size), (Icons.holiday_village_rounded, 'Community', l.building.isEmpty ? 'On its own' : l.building), furnish, deposit],
      'guest' => [(Icons.luggage_rounded, 'Stay', l.size), who, (Icons.login_rounded, 'Check-in', 'From ${fmtClock(l.checkIn)}'), (Icons.logout_rounded, 'Check-out', 'By ${fmtClock(l.checkOut)}')],
      _ when l.category.shop => [(catIcon(l.cat), l.category.one, l.size), (Icons.square_foot_rounded, 'Space', l.sqft == 0 ? 'Not given' : '${l.sqft} sq ft'), if (l.more['road'] case final r?) (Icons.signpost_rounded, 'Stands on', r) else (Icons.stairs_rounded, 'Floor', l.floorText), deposit],
      _ => const <(IconData, String, String)>[],
    };
    if (facts.isEmpty) return const SizedBox();
    final tone = catColor(context, l.cat);
    return Column(spacing: 10, children: [
      for (var i = 0; i < facts.length; i += 2)
        IntrinsicHeight(
          child: Row(spacing: 10, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final f in facts.skip(i).take(2))
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(color: tone.withValues(alpha: .12), borderRadius: BorderRadius.circular(16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(f.$1, size: 22, color: tone), const SizedBox(height: 6), Sub(f.$2, size: 12.5, lines: 1), T.b(f.$3, size: 14.5, lines: 2)]),
                ),
              ),
          ]),
        ),
    ]);
  }
}

/// Minus, a number that rolls, and plus.
class Counter extends StatelessWidget {
  const Counter(this.label, this.value, this.less, this.more, {super.key});
  final String label, value;
  final VoidCallback? less, more;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget key(IconData i, String tip, VoidCallback? f) => IconButton(
          tooltip: '$tip: $label',
          onPressed: f,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.zero,
          icon: Container(width: 34, height: 34, decoration: BoxDecoration(color: f == null ? c.fill : c.ink, shape: BoxShape.circle), child: Icon(i, size: 19, color: f == null ? c.sub : c.bg)),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(child: T.b(label, size: 13.5)),
        key(Icons.remove_rounded, 'Less', less),
        SizedBox(
          width: 74,
          child: ClipRect(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .6), end: Offset.zero).animate(a), child: child)),
              child: FittedBox(key: ValueKey(value), fit: BoxFit.scaleDown, child: T.b(value, size: 16, align: TextAlign.center, lines: 1)),
            ),
          ),
        ),
        key(Icons.add_rounded, 'More', more),
      ]),
    );
  }
}

/// The next number after [no]: 101 to 102, G9 to G10.
String nextNo(String no, [int by = 1]) {
  final m = RegExp(r'^(.*?)(\d+)$').firstMatch(no);
  if (m == null) return '$no${by + 1}';
  return '${m[1]}${'${int.parse(m[2]!) + by}'.padLeft(m[2]!.length, '0')}';
}

/// Adds one or several rooms, or changes one. Gives the new list of rooms.
class RoomForm extends StatefulWidget {
  const RoomForm(this.rooms, {super.key, this.old});
  final List<Room> rooms;
  final Room? old;
  @override
  State<RoomForm> createState() => _RoomFormState();
}

class _RoomFormState extends State<RoomForm> {
  late final _before = widget.rooms.lastOrNull;
  late final _no = TextEditingController(text: widget.old?.no ?? (_before == null ? '101' : nextNo(_before.no)));
  late String _size = widget.old?.size ?? _before?.size ?? '3 sharing';
  late int _total = widget.old?.total ?? sizeBeds(_size), _free = widget.old?.free ?? _total, _many = 1;
  String? _error;

  @override
  void dispose() {
    _no.dispose();
    super.dispose();
  }

  void _save() {
    final first = _no.text.trim(), others = widget.rooms.where((r) => r != widget.old).toList();
    if (first.isEmpty) return setState(() => _error = 'Enter the room number.');
    final added = [for (var i = 0; i < _many; i++) Room(i == 0 ? first : nextNo(first, i), _size, _total, _free)];
    final twice = added.where((a) => others.any((o) => o.no.toLowerCase() == a.no.toLowerCase())).firstOrNull;
    if (twice != null) return setState(() => _error = 'Room ${twice.no} is already there.');
    if (added.any((a) => a.no.length > 8)) return setState(() => _error = 'Use a shorter number.');
    Navigator.pop(context, sortRooms([...others, ...added]));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field('Room number', _no, hint: '101', max: 8, error: _error, onChanged: (_) => setState(() => _error = null)),
        const T.b('Seater', size: 13),
        gap8,
        ChoiceGrid(columns: 4, [
          for (final z in categoryById('hostel').sizes)
            ChoiceTag(sizeBeds(z) == 4 ? '4+' : '${sizeBeds(z)}', _size == z, () => setState(() {
                  _size = z;
                  _total = _free = sizeBeds(z);
                }), columnsTight: true),
        ]),
        gap16,
        if (sizeBeds(_size) == 4)
          Counter('Beds in the room', '$_total', _total > 4 ? () => setState(() {
            _total--;
            _free = min(_free, _total);
          }) : null, _total < 30 ? () => setState(() {
            _total++;
            _free++;
          }) : null),
        Counter('Beds free now', _free == 0 ? 'Full' : '$_free', _free > 0 ? () => setState(() => _free--) : null, _free < _total ? () => setState(() => _free++) : null),
        if (widget.old == null) Counter('Rooms like this', '$_many', _many > 1 ? () => setState(() => _many--) : null, _many < 50 && widget.rooms.length + _many < 300 ? () => setState(() => _many++) : null),
        if (_many > 1) ...[Sub('Adds ${_no.text.trim()} to ${nextNo(_no.text.trim(), _many - 1)}', align: TextAlign.center), gap8],
        gap8,
        Btn(widget.old != null ? 'Save' : _many == 1 ? 'Add room' : 'Add $_many rooms', _save),
        if (widget.old != null) ...[gap12, Btn('Remove room', () => Navigator.pop(context, widget.rooms.where((r) => r != widget.old).toList()), ghost: true, color: context.c.bad)],
      ]);
}

/// Only the free beds of one room, for quick changes on a live post.
class FreeBeds extends StatefulWidget {
  const FreeBeds(this.r, this.cat, {super.key});
  final Room r;
  final String cat;
  @override
  State<FreeBeds> createState() => _FreeBedsState();
}

class _FreeBedsState extends State<FreeBeds> {
  late int _free = widget.r.free;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Sub('${seatName(widget.r.size)}. Tap the beds that are free.', align: TextAlign.center),
        gap16,
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < widget.r.total; i++)
            Semantics(
              button: true,
              selected: i < _free,
              label: 'Bed ${i + 1}',
              child: Press(
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _free = i < _free && i == _free - 1 ? i : i + 1);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(color: i < _free ? catColor(context, widget.cat) : context.c.fill, borderRadius: BorderRadius.circular(15)),
                    child: Icon(Icons.bed_rounded, size: 28, color: i < _free ? (Theme.of(context).brightness == Brightness.dark ? Colors.black : Colors.white) : context.c.sub),
                  ),
                ),
              ),
            ),
        ]),
        gap16,
        T.h2(_free == 0 ? 'Full' : '$_free of ${widget.r.total} free', align: TextAlign.center),
        gap16,
        Btn('Save', () => Navigator.pop(context, _free)),
      ]);
}
