import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'notice.dart';
import 'photos.dart';
import 'screens/account.dart';
import 'store.dart';

/// Gold for rating stars in both modes.
const gold = Color(0xFFF5A300);

/// Black and white palette with three signal colours. Picture tiles stay light in dark mode so the black objects show.
class Palette {
  const Palette(this.bg, this.ink, this.sub, this.fill, this.line, this.tile, this.ok, this.okSoft, this.bad, this.badSoft, this.wait, this.waitSoft, this.waitText, this.onTone);
  final Color bg, ink, sub, fill, line, tile;

  /// Green for right, red for wrong, amber for waiting. Soft shades sit behind text in the same colour.
  final Color ok, okSoft, bad, badSoft, wait, waitSoft, waitText, onTone;
  static const light = Palette(Color(0xFFFFFFFF), Color(0xFF000000), Color(0xFF545454), Color(0xFFF3F3F3), Color(0xFFE2E2E2), Color(0xFFF3F3F3), Color(0xFF0B7F3F), Color(0xFFE5F5EB), Color(0xFFD0122F), Color(0xFFFDEBEE), Color(0xFFFFB000), Color(0xFFFFF3D6), Color(0xFF8A5600), Color(0xFFFFFFFF));
  static const dark = Palette(Color(0xFF0B0B0B), Color(0xFFFFFFFF), Color(0xFFADADAD), Color(0xFF1D1D1D), Color(0xFF333333), Color(0xFFD4D4D4), Color(0xFF3DCB7C), Color(0xFF0F2E1D), Color(0xFFFF4B4B), Color(0xFF381213), Color(0xFFFFC043), Color(0xFF362807), Color(0xFFFFC043), Color(0xFF000000));
}

extension Look on BuildContext {
  Palette get c => Theme.of(this).brightness == Brightness.dark ? Palette.dark : Palette.light;
}

ThemeData appTheme(bool dark) {
  final p = dark ? Palette.dark : Palette.light;
  return ThemeData(
    brightness: dark ? Brightness.dark : Brightness.light,
    fontFamily: 'Hanken',
    scaffoldBackgroundColor: p.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.black, dynamicSchemeVariant: DynamicSchemeVariant.monochrome, brightness: dark ? Brightness.dark : Brightness.light).copyWith(primary: p.ink, onPrimary: p.bg, surface: p.bg, onSurface: p.ink),
    splashFactory: InkSparkle.splashFactory,
    textSelectionTheme: TextSelectionThemeData(cursorColor: p.ink, selectionHandleColor: p.ink, selectionColor: p.ink.withValues(alpha: .18)),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: p.ink,
      contentTextStyle: TextStyle(fontFamily: 'Hanken', fontSize: 13, fontWeight: FontWeight.w600, color: p.bg),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

/// True on small phones or with large text, where pictures give way to words.
bool tight(BuildContext c) => MediaQuery.sizeOf(c).width / MediaQuery.textScalerOf(c).scale(1) < 310;

class T extends StatelessWidget {
  const T(this.text, {super.key, this.size = 14, this.w = FontWeight.w400, this.color, this.align, this.lines, this.height});
  const T.h1(this.text, {super.key, this.color, this.align}) : size = 22, w = FontWeight.w700, lines = null, height = 1.15;
  const T.h2(this.text, {super.key, this.color, this.align}) : size = 17, w = FontWeight.w700, lines = null, height = 1.2;
  const T.b(this.text, {super.key, this.size = 14, this.color, this.align, this.lines}) : w = FontWeight.w600, height = null;
  final String text;
  final double size;
  final FontWeight w;
  final Color? color;
  final TextAlign? align;
  final int? lines;
  final double? height;

  @override
  Widget build(BuildContext context) => Text(text,
      textAlign: align,
      maxLines: lines,
      overflow: lines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(fontSize: size, fontWeight: w, height: height ?? 1.35, letterSpacing: size >= 20 ? -size * .018 : 0, color: color ?? context.c.ink));
}

class Sub extends StatelessWidget {
  const Sub(this.text, {super.key, this.size = 13, this.align, this.lines});
  final String text;
  final double size;
  final TextAlign? align;
  final int? lines;
  @override
  Widget build(BuildContext context) => T(text, size: size, color: context.c.sub, align: align, lines: lines);
}

const gap4 = SizedBox(width: 4, height: 4);
const gap8 = SizedBox(width: 8, height: 8);
const gap12 = SizedBox(width: 12, height: 12);
const gap16 = SizedBox(width: 16, height: 16);
const gap24 = SizedBox(width: 24, height: 24);

/// A tappable or plain rounded surface.
class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.onTap, this.color, this.outline = false, this.selected = false, this.pad = const EdgeInsets.all(14), this.radius = 14});
  final Widget child;
  final VoidCallback? onTap;
  final Color? color;
  final bool outline, selected;
  final EdgeInsets pad;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: selected
          ? BorderSide(color: c.ink, width: 2)
          : outline
              ? BorderSide(color: c.line)
              : BorderSide.none,
    );
    return Material(
      color: color ?? (outline || selected ? c.bg : c.fill),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: pad, child: child)),
    );
  }
}

class Btn extends StatelessWidget {
  const Btn(this.label, this.onTap, {super.key, this.icon, this.ghost = false, this.small = false, this.color});

  /// Green or red for approve and reject. A ghost button takes it as its text colour.
  final Color? color;
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool ghost, small;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final off = onTap == null;
    final bg = ghost || off ? (ghost ? c.fill : c.line) : color ?? c.ink;
    final fg = off ? c.sub : (ghost ? color ?? c.ink : (color == null ? c.bg : c.onTone));
    // Every button keeps one height and one line of text; a long label shrinks to fit.
    return SizedBox(
      height: small ? 36 : 44,
      width: small ? null : double.infinity,
      child: Press(
        enabled: !off,
        child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(small ? 10 : 12),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          enabled: !off,
          child: InkWell(
            onTap: off
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    onTap!();
                  },
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 14 : 12),
              child: Center(
                widthFactor: small ? 1 : null,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[Icon(icon, size: small ? 15 : 17, color: fg), const SizedBox(width: 6)],
                    T.b(label, size: small ? 13 : 14, color: fg, lines: 1),
                  ]),
                ),
              ),
            ),
          ),
        ),
      )),
    );
  }
}

/// Shrinks its child slightly while it is held down.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool v) {
    if (widget.enabled && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(scale: _down ? .965 : 1, duration: const Duration(milliseconds: 110), curve: Curves.easeOut, child: widget.child),
      );
}

/// Switches between white and dark mode.
class ModeBtn extends StatelessWidget {
  const ModeBtn({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return IconBtn(s.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, s.dark ? 'Light mode' : 'Dark mode', s.toggleDark, color: color);
  }
}

class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, this.label, this.onTap, {super.key, this.count = 0, this.color});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return IconButton(
      tooltip: count > 0 ? '$label, $count' : label,
      onPressed: onTap,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      padding: EdgeInsets.zero,
      icon: Stack(clipBehavior: Clip.none, children: [
        Icon(icon, size: 22, color: color ?? c.ink),
        if (count > 0) Positioned(right: -7, top: -6, child: CountDot(count)),
      ]),
    );
  }
}

class CountDot extends StatelessWidget {
  const CountDot(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pop(trigger: n, child: Container(
      constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.bad, borderRadius: BorderRadius.circular(9), border: Border.all(color: c.bg, width: 1.5)),
      child: Text(n > 99 ? '99+' : '$n', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 9.5, height: 1.1, fontWeight: FontWeight.w700, color: c.onTone)),
    ));
  }
}

class Pic extends StatelessWidget {
  const Pic(this.name, {super.key, this.size, this.pad = 6, this.radius = 14, this.bare = false, this.label});
  final String name;
  final double? size;
  final double pad, radius;
  final bool bare;
  final String? label;

  @override
  Widget build(BuildContext context) {
    // Decoded at the size it is shown, so lists stay smooth and light on memory.
    Widget at(double side) => Image.asset(
          'assets/img/$name.webp',
          fit: BoxFit.contain,
          cacheWidth: decodeWidth(context, side),
          gaplessPlayback: true,
          semanticLabel: label,
          excludeFromSemantics: label == null,
          filterQuality: FilterQuality.medium,
        );
    final img = size != null ? at(size!) : LayoutBuilder(builder: (_, box) => at(min(box.maxWidth, box.maxHeight)));
    if (bare) return SizedBox(width: size, height: size, child: img);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(color: context.c.tile, borderRadius: BorderRadius.circular(radius)),
      child: img,
    );
  }
}

enum Tone { solid, soft, ok, bad, wait }

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.tone = Tone.soft, this.icon});
  final String label;
  final Tone tone;
  final IconData? icon;

  /// Days a post has left before it is taken down.
  factory Tag.days(int left) => left <= 0
      ? const Tag('Expired', tone: Tone.bad, icon: Icons.close_rounded)
      : Tag(left == 1 ? '1 day left' : '$left days left', tone: left <= 2 ? Tone.wait : Tone.ok, icon: Icons.schedule_rounded);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (bg, fg) = switch (tone) {
      Tone.solid => (c.ink, c.bg),
      Tone.soft => (c.line, c.ink),
      Tone.ok => (c.okSoft, c.ok),
      Tone.bad => (c.badSoft, c.bad),
      Tone.wait => (c.waitSoft, c.waitText),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 3)],
        Flexible(child: T.b(label, size: 11.5, color: fg)),
      ]),
    );
  }
}

class ChoiceTag extends StatelessWidget {
  const ChoiceTag(this.label, this.on, this.onTap, {super.key, this.icon, this.columnsTight = false, this.color});

  /// Fill when chosen; black by default.
  final Color? color;

  /// Less side padding, for narrow grid cells.
  final bool columnsTight;
  final String label;
  final bool on;
  final VoidCallback onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? color ?? c.ink : c.fill,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: columnsTight ? 5 : 14, vertical: 6),
              // Fills its grid cell, or hugs the label when it sits in a Wrap.
              child: Center(
                widthFactor: 1,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[Icon(icon, size: 16, color: on ? (color == null ? c.bg : c.onTone) : c.ink), const SizedBox(width: 6)],
                    // One shared size on small phones, so every cell matches.
                    T.b(label, size: columnsTight && tight(context) ? 11 / MediaQuery.textScalerOf(context).scale(1) : 13, color: on ? (color == null ? c.bg : c.onTone) : c.ink),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Choices in equal columns across the full width.
class ChoiceGrid extends StatelessWidget {
  const ChoiceGrid(this.children, {super.key, required this.columns});
  final List<Widget> children;
  final int columns;
  @override
  Widget build(BuildContext context) => Column(spacing: 8, children: [
        for (var r = 0; r < children.length; r += columns)
          Row(spacing: 8, children: [for (final w in children.skip(r).take(columns)) Expanded(child: w)]),
      ]);
}

class Rows extends StatelessWidget {
  const Rows(this.rows, {super.key, this.outline = true});
  final List<(String, String)> rows;
  final bool outline;
  @override
  Widget build(BuildContext context) => Box(
        outline: outline,
        pad: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(children: [
          for (final (i, r) in rows.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: context.c.line))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Sub(r.$1),
                gap16,
                Expanded(child: T.b(r.$2, size: 13, align: TextAlign.right)),
              ]),
            ),
        ]),
      );
}

/// Section title: centred, or on the left when an action balances it on the right.
class Head extends StatelessWidget {
  const Head(this.title, {super.key, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: T.h2(title, align: action == null ? TextAlign.center : null))),
          if (action != null)
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Container(constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center, padding: const EdgeInsets.only(left: 12), child: T.b(action!, size: 13)),
            ),
        ]),
      );
}

/// The name of a field: a red star when it must be filled in, "Optional" when not.
class Need extends StatelessWidget {
  const Need(this.label, this.need, {super.key});
  final String label;
  final bool? need;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        need == false ? Expanded(child: T.b(label, size: 13)) : Flexible(child: T.b(label, size: 13)),
        if (need == true) T.b(' *', size: 14, color: context.c.bad),
        if (need == false) ...[gap8, const Sub('Optional', size: 12)],
      ]);
}

/// Blue tick of someone with a plan.
class Tick extends StatelessWidget {
  const Tick({super.key, this.size = 17});
  final double size;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.verified_rounded, size: size, color: const Color(0xFF1D8BF1), semanticLabel: 'Plan member'));
}

class Field extends StatelessWidget {
  const Field(this.label, this.ctl, {super.key, this.hint, this.digits = 0, this.max = 0, this.secret = false, this.lines = 1, this.error, this.onChanged, this.need, this.email = false});

  /// True shows a star, false says it may be left out.
  final bool? need;
  final bool email;
  final String label;
  final TextEditingController ctl;
  final String? hint, error;

  /// When above zero, only this many digits can be typed.
  final int digits;

  /// Longest text, when above zero.
  final int max;
  final bool secret;
  final int lines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    OutlineInputBorder b(Color col, double w) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: w == 0 ? BorderSide.none : BorderSide(color: col, width: w));
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ExcludeSemantics(child: Need(label, need)),
        gap8,
        Semantics(
          label: need == false ? '$label, optional' : label,
          child: TextField(
            controller: ctl,
            onChanged: onChanged,
            obscureText: secret,
            maxLines: lines,
            minLines: lines,
            keyboardType: email ? TextInputType.emailAddress : digits > 0 ? TextInputType.number : (lines > 1 ? TextInputType.multiline : null),
            textCapitalization: email || secret || digits > 0 ? TextCapitalization.none : TextCapitalization.sentences,
            inputFormatters: digits > 0 ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(digits)] : max > 0 ? [LengthLimitingTextInputFormatter(max)] : null,
            style: TextStyle(fontSize: 15, color: c.ink),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(fontSize: 15, color: c.sub),
              errorText: error,
              errorMaxLines: 3,
              errorStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.bad),
              filled: true,
              fillColor: c.fill,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              border: b(c.ink, 0),
              enabledBorder: b(c.ink, 0),
              focusedBorder: b(c.ink, 2),
              errorBorder: b(c.bad, 1.5),
              focusedErrorBorder: b(c.bad, 2),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Standard inner page: back arrow and bell in the corners, centred title, then content.
/// [trailing] takes the bell's place.
class Pg extends StatelessWidget {
  const Pg({super.key, required this.title, required this.children, this.bottom, this.bell = true, this.trailing, this.back, this.hero});

  /// Fills the top of the screen, with the page as a rounded sheet over its lower edge.
  final Widget? hero;
  final String title;
  final List<Widget> children;
  final Widget? bottom, trailing;
  final bool bell;
  final VoidCallback? back;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget corner(Widget w) => hero == null ? w : Material(color: c.bg, elevation: 3, shape: const CircleBorder(), child: w);
    final bar = Padding(
      padding: EdgeInsets.fromLTRB(hero == null ? 8 : 16, 6, hero == null ? 8 : 16, 0),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        corner(IconBtn(Icons.arrow_back_rounded, 'Back', back ?? () => Navigator.maybePop(context))),
        corner(trailing ?? (bell ? const Bell() : const ModeBtn())),
      ]),
    );
    final list = ListView(padding: EdgeInsets.fromLTRB(20, hero == null ? 6 : 20, 20, 28), children: [
      Semantics(header: true, child: T.h1(title, align: TextAlign.center)),
      gap16,
      ...children,
    ]);
    return Scaffold(
      body: SafeArea(
        top: hero == null,
        bottom: bottom == null,
        child: Column(children: [
          if (hero == null) bar,
          Expanded(
            child: hero == null
                ? list
                : LayoutBuilder(builder: (context, box) {
                    final tall = min(330.0, box.maxHeight * .44);
                    return Stack(children: [
                      Positioned(left: 0, right: 0, top: 0, height: tall, child: hero!),
                      Positioned.fill(
                        top: tall - 20,
                        child: Material(
                          color: c.bg,
                          elevation: 10,
                          shadowColor: Colors.black,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                          clipBehavior: Clip.antiAlias,
                          child: list,
                        ),
                      ),
                      SafeArea(child: bar),
                    ]);
                  }),
          ),
          if (bottom != null) BottomBar(child: bottom!),
        ]),
      ),
    );
  }
}

class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: context.c.bg, border: Border(top: BorderSide(color: context.c.line))),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: SafeArea(top: false, child: child),
      );
}

class Bell extends StatelessWidget {
  const Bell({super.key});
  @override
  Widget build(BuildContext context) => Swing(trigger: context.store.notes.length, child: IconBtn(Icons.notifications_none_rounded, 'Notifications', () => go(context, const NotificationsPage()), count: context.store.unread));
}

/// Picture, message and optional action for empty lists.
class Empty extends StatelessWidget {
  const Empty(this.image, this.title, this.text, {super.key, this.action, this.onTap});
  final String image, title, text;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(children: [
          Pic(image, size: 151, radius: 24, pad: 12),
          gap24,
          T.h2(title, align: TextAlign.center),
          gap4,
          Sub(text, align: TextAlign.center),
          if (action != null) ...[gap24, Btn(action!, onTap)],
        ]),
      );
}

class LinkRow extends StatelessWidget {
  const LinkRow({super.key, required this.title, this.sub, this.icon, this.leading, this.trailing, required this.onTap});
  final String title;
  final String? sub;
  final IconData? icon;
  final Widget? leading, trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            if (icon != null) Icon(icon, size: 22, color: context.c.ink),
            ?leading,
            gap16,
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.b(title, size: 15), if (sub != null) Sub(sub!, size: 12.5)])),
            gap8,
            trailing ?? Icon(Icons.chevron_right_rounded, color: context.c.sub),
          ]),
        ),
      );
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, {super.key, this.size = 46, this.photo = ''});

  /// Name of a photo on the server; the first letters show without one.
  final String name, photo;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: context.c.ink, shape: BoxShape.circle),
          child: photo.isNotEmpty ? SizedBox.square(dimension: size, child: Shot(photo, radius: size / 2)) : Text(initialsOf(name), textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size * .34, fontWeight: FontWeight.w700, color: context.c.bg)),
        ),
      );
}

class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.size = 14});
  final double value;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '${value.toStringAsFixed(1)} out of 5 stars',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++)
            Icon(value >= i - .25 ? Icons.star_rounded : (value >= i - .75 ? Icons.star_half_rounded : Icons.star_outline_rounded), size: size, color: gold),
        ]),
      );
}

class StepBars extends StatelessWidget {
  const StepBars(this.done, this.total, {super.key, this.color});
  final Color? color;
  final int done, total;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Step $done of $total',
        child: Row(spacing: 6, children: [
          for (var i = 0; i < total; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                height: 4,
                decoration: BoxDecoration(color: i < done ? color ?? context.c.ink : context.c.line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
        ]),
      );
}

/// Countdown ring of the days a post has left.
class Ring extends StatelessWidget {
  const Ring(this.left, this.total, {super.key, this.size = 62});
  final int left, total;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = left;
    return Semantics(
      label: d == 0 ? 'Expired' : '$d days left',
      excludeSemantics: true,
      child: TweenAnimationBuilder(
        tween: Tween(begin: 0.0, end: d / total),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, child) => CustomPaint(size: Size.square(size), painter: _RingPainter(v, d == 0 ? c.bad : d <= 2 ? c.wait : c.ok, d == 0 ? c.bad : c.line), child: child),
        child: SizedBox(
          width: size,
          height: size,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(d == 0 ? 'Ended' : '$d', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: d == 0 ? 11.5 : 16, height: 1.1, fontWeight: FontWeight.w700, color: c.ink)),
            if (d > 0) Text(d == 1 ? 'day' : 'days', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 12, height: 1.1, color: c.sub)),
          ]),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.on, this.off);
  final double v;
  final Color on, off;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.5
      ..strokeCap = StrokeCap.round;
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 4);
    canvas.drawArc(r, 0, 2 * pi, false, p..color = off);
    if (v > 0) canvas.drawArc(r, -pi / 2, 2 * pi * v, false, p..color = on);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.on != on;
}

bool get onApple => defaultTargetPlatform == TargetPlatform.iOS;

/// Decoding width for a picture shown [side] wide. Steps of 120 let nearby sizes share one decoded copy.
int decodeWidth(BuildContext context, double side) => ((side * MediaQuery.devicePixelRatioOf(context) / 120).ceil() * 120).clamp(120, 720);

/// Opens [page]. iPhones get the system slide with swipe from the edge to go back.
Future<R?> go<R>(BuildContext context, Widget page, {bool replace = false}) {
  if (onApple) {
    final route = MaterialPageRoute<R>(builder: (_) => page);
    return replace ? Navigator.pushReplacement(context, route) : Navigator.push(context, route);
  }
  final route = PageRouteBuilder<R>(
    pageBuilder: (_, _, _) => page,
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    transitionsBuilder: (_, a, _, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(opacity: t, child: SlideTransition(position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(t), child: child));
    },
  );
  return replace ? Navigator.pushReplacement(context, route) : Navigator.push(context, route);
}

/// Returns to the tab pages and shows tab [i].
void goTab(BuildContext context, int i) {
  Navigator.popUntil(context, (r) => r.isFirst);
  context.read.setTab(i);
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  // Sits above the main button of the page.
  ..showSnackBar(SnackBar(margin: const EdgeInsets.fromLTRB(20, 0, 20, 76), content: Text(text, textAlign: TextAlign.center), duration: const Duration(milliseconds: 1800)));

Future<R?> sheet<R>(BuildContext context, String title, List<Widget> Function(BuildContext) build) => showModalBottomSheet<R>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.c.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 22, 20, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [T.h2(title, align: TextAlign.center), gap12, ...build(ctx)]),
        ),
      ),
    );

