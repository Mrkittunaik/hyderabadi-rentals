import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'explore.dart';
import 'listing.dart';
import 'plan.dart';
import 'post.dart';

/// A banner: words on one side, a picture on the other. An ad says so.
class PromoCard extends StatefulWidget {
  const PromoCard(this.p, {super.key, this.count = false});
  final Promo p;

  /// Counts a view when it appears.
  final bool count;
  @override
  State<PromoCard> createState() => _PromoCardState();
}

class _PromoCardState extends State<PromoCard> {
  @override
  void initState() {
    super.initState();
    if (widget.count) context.read.sawPromo(widget.p);
  }

  void _open() {
    final p = widget.p, s = context.read..sawPromo(p, tapped: true);
    switch (p.link) {
      case 'plan':
        go(context, const PlanPage());
      case 'post':
        startPost(context);
      case 'shops':
        openShops(context);
      case final l when l.startsWith('cat:'):
        categoryById(l.substring(4)).shop ? openShops(context, cat: l.substring(4)) : s.explore(cat: l.substring(4));
      case final l when l.startsWith('https://'):
        openLink(context, Uri.parse(l));
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.p;
    final (bg, fg) = switch (b.look) {
      'white' => (Colors.white, Colors.black),
      'red' => (const Color(0xFFDC1631), Colors.white),
      'green' => (const Color(0xFF0B7F3F), Colors.white),
      'gold' => (const Color(0xFFF5C451), Colors.black),
      _ => (const Color(0xFF111111), Colors.white),
    };
    return Box(
      radius: 18,
      color: bg,
      outline: bg == Colors.white,
      pad: const EdgeInsets.all(10),
      onTap: b.link.isEmpty ? null : _open,
      child: Row(children: [
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (b.ad)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(border: Border.all(color: fg.withValues(alpha: .6)), borderRadius: BorderRadius.circular(5)),
                child: Text('Ad', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
              ),
            // Titles from the dashboard come without line breaks, so they wrap by themselves.
            Flexible(child: b.title.contains('\n') ? FittedBox(fit: BoxFit.scaleDown, child: T(b.title, align: TextAlign.center, size: 19, w: FontWeight.w700, height: 1.12, color: fg)) : LayoutBuilder(builder: (_, box) => FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: box.maxWidth, child: T(b.title, align: TextAlign.center, size: 18, w: FontWeight.w700, height: 1.12, color: fg))))),
            if (b.button.isNotEmpty) ...[
              SizedBox(height: b.ad ? 7 : 12),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: T.b(b.button, color: fg, lines: 1)),
                gap4,
                Icon(Icons.arrow_forward_rounded, size: 16, color: fg),
              ]),
            ],
          ]),
        ),
        gap8,
        Expanded(child: Shot(b.photo, radius: 12)),
      ]),
    );
  }
}
