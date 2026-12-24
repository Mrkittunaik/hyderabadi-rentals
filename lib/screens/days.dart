import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../store.dart';
import '../ui.dart';
import 'rooms.dart';

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// A month of days: coloured when free, pale and crossed when full.
class DayGrid extends StatefulWidget {
  const DayGrid({super.key, required this.full, required this.onTap, this.chosen, this.cat = 'guest', this.taps = false});
  final Set<String> full;
  final ValueChanged<DateTime> onTap;
  final DateTime? chosen;
  final String cat;

  /// Full days can be tapped too, as owners do to free them.
  final bool taps;
  @override
  State<DayGrid> createState() => _DayGridState();
}

class _DayGridState extends State<DayGrid> {
  late final DateTime _today = dateOnly(context.read.now());
  late DateTime _month = DateTime((widget.chosen ?? _today).year, (widget.chosen ?? _today).month);
  DateTime get _last => DateTime(_today.year, _today.month, _today.day + stayDays);

  @override
  Widget build(BuildContext context) {
    final c = context.c, tone = catColor(context, widget.cat), first = _month.weekday - 1, count = DateTime(_month.year, _month.month + 1, 0).day, rows = ((first + count) / 7).ceil();
    final back = _month.isAfter(DateTime(_today.year, _today.month)), on = DateTime(_month.year, _month.month + 1).isBefore(_last);
    Widget turn(IconData i, String tip, int by, bool can) => IconButton(tooltip: tip, onPressed: can ? () => setState(() => _month = DateTime(_month.year, _month.month + by)) : null, icon: Icon(i, color: can ? c.ink : c.line));
    return Column(children: [
      Row(children: [
        turn(Icons.chevron_left_rounded, 'Month before', -1, back),
        Expanded(child: T.b('${_months[_month.month - 1]} ${_month.year}', size: 15, align: TextAlign.center)),
        turn(Icons.chevron_right_rounded, 'Next month', 1, on),
      ]),
      ExcludeSemantics(child: Row(children: [for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Sub(d, size: 12, align: TextAlign.center))])),
      gap4,
      for (var r = 0; r < rows; r++)
        Row(children: [
          for (var i = r * 7; i < r * 7 + 7; i++) Expanded(child: i < first || i >= first + count ? const SizedBox(height: 44) : _day(context, DateTime(_month.year, _month.month, i - first + 1), tone)),
        ]),
    ]);
  }

  Widget _day(BuildContext context, DateTime d, Color tone) {
    final c = context.c, full = widget.full.contains(dayKey(d)), out = d.isBefore(_today) || d.isAfter(_last), on = widget.chosen != null && dateOnly(widget.chosen!) == d;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: !out,
      selected: on,
      label: '${fmtDay(d)}, ${out ? 'not open' : full ? 'full' : 'free'}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: out || (full && !widget.taps)
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap(d);
              },
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: on ? tone : out ? null : full ? c.fill : tone.withValues(alpha: .15), borderRadius: BorderRadius.circular(10)),
              child: Text('${d.day}', textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: on ? (dark ? Colors.black : Colors.white) : out ? c.line : full ? c.sub : c.ink, decoration: full && !on ? TextDecoration.lineThrough : null)),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the colours mean.
class _Key extends StatelessWidget {
  const _Key();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(alignment: WrapAlignment.center, spacing: 18, children: [
          for (final (color, t) in [(catColor(context, 'guest').withValues(alpha: .3), 'Free'), (context.c.line, 'Full')])
            Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 13, height: 13, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))), const SizedBox(width: 6), Sub(t, size: 12.5)]),
        ]),
      );
}

/// A guest house on its page: times, days, and asking for one.
class StayPicker extends StatefulWidget {
  const StayPicker(this.l, {super.key, required this.onAsk});
  final Listing l;
  final ValueChanged<String> onAsk;
  @override
  State<StayPicker> createState() => _StayPickerState();
}

class _StayPickerState extends State<StayPicker> {
  late DateTime? _day = _start();

  /// The day that was searched for, or the first free one.
  DateTime? _start() {
    final s = context.read, asked = s.filter.day;
    if (asked != null && widget.l.freeOn(asked)) return asked;
    final t = dateOnly(s.now());
    return [for (var i = 0; i <= stayDays; i++) DateTime(t.year, t.month, t.day + i)].where(widget.l.freeOn).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final d = _day, l = widget.l;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Head('Which day?'),
      Box(
        outline: true,
        radius: 16,
        pad: const EdgeInsets.fromLTRB(10, 4, 10, 14),
        child: Column(children: [DayGrid(full: l.full, chosen: d, onTap: (x) => setState(() => _day = x)), const _Key()]),
      ),
      gap12,
      T.b(d == null ? 'Full for now' : '${fmtDay(d)} is free', size: 15, align: TextAlign.center, color: d == null ? context.c.sub : context.c.ok),
      Sub('Check-in from ${fmtClock(l.checkIn)}, check-out by ${fmtClock(l.checkOut)}', align: TextAlign.center),
      if (d != null) ...[gap12, Btn('Ask for this day', () => widget.onAsk(fmtDay(d)), icon: Icons.chat_rounded)],
    ]);
  }
}

/// Times and days in the form, and on the owner's page.
class StayEditor extends StatelessWidget {
  const StayEditor({super.key, required this.checkIn, required this.checkOut, required this.full, required this.onChanged});
  final String checkIn, checkOut;
  final Set<String> full;
  final void Function(String checkIn, String checkOut, Set<String> full) onChanged;

  Future<void> _time(BuildContext context, bool first) async {
    final now = first ? checkIn : checkOut, p = now.split(':').map(int.parse).toList();
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: p[0], minute: p[1]), helpText: first ? 'Check-in from' : 'Check-out by');
    if (t == null) return;
    final v = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    first ? onChanged(v, checkOut, full) : onChanged(checkIn, v, full);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(spacing: 10, children: [
          for (final (first, label, v) in [(true, 'Check-in', checkIn), (false, 'Check-out', checkOut)])
            Expanded(
              child: Semantics(
                button: true,
                child: Box(
                  onTap: () => _time(context, first),
                  child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.schedule_rounded, size: 16, color: catColor(context, 'guest')), const SizedBox(width: 5), Flexible(child: Sub(label, size: 12.5, lines: 1))]),
                    FittedBox(fit: BoxFit.scaleDown, child: T(fmtClock(v), size: 17, w: FontWeight.w700, lines: 1)),
                  ]),
                ),
              ),
            ),
        ]),
        gap12,
        Box(
          outline: true,
          radius: 16,
          pad: const EdgeInsets.fromLTRB(10, 4, 10, 14),
          child: Column(children: [
            DayGrid(
              full: full,
              taps: true,
              onTap: (d) {
                final k = dayKey(d);
                onChanged(checkIn, checkOut, full.contains(k) ? ({...full}..remove(k)) : {...full, k});
              },
            ),
            const _Key(),
          ]),
        ),
        gap8,
        const Sub('Tap a day when it is full. Tap again when it is free.', size: 12.5, align: TextAlign.center),
      ]);
}

/// The owner's page keeps changes until Save is tapped.
class StayManager extends StatefulWidget {
  const StayManager(this.l, {super.key});
  final Listing l;
  @override
  State<StayManager> createState() => _StayManagerState();
}

class _StayManagerState extends State<StayManager> {
  late String _in = widget.l.checkIn, _out = widget.l.checkOut;
  late Set<String> _full = widget.l.full;
  bool _changed = false, _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await context.read.setDays(widget.l, _in, _out, _full);
      if (!mounted) return;
      _changed = false;
      toast(context, 'Saved. Everyone sees it now.');
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        StayEditor(
          checkIn: _in,
          checkOut: _out,
          full: _full,
          onChanged: (i, o, f) => setState(() {
            _in = i;
            _out = o;
            _full = f;
            _changed = true;
          }),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          child: _changed ? Padding(padding: const EdgeInsets.only(top: 12), child: Btn(_busy ? 'Saving…' : 'Save days and times', _busy ? null : _save, icon: Icons.check_rounded)) : const SizedBox(width: double.infinity),
        ),
      ]);
}
