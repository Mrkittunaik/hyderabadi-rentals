import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'listing.dart';

/// Who looked at one of my posts, and a way to call those who allow it.
class VisitorsPage extends StatefulWidget {
  const VisitorsPage(this.id, {super.key});
  final String id;
  @override
  State<VisitorsPage> createState() => _VisitorsPageState();
}

class _VisitorsPageState extends State<VisitorsPage> {
  Visitors? _v;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final s = context.read, l = s.byId(widget.id);
    if (l == null) return;
    setState(() => _error = null);
    try {
      final v = await s.visitors(l);
      if (mounted) setState(() => _v = v);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  static String _did(Visitor p) => p.kinds.contains('callme')
      ? 'Asked for a call'
      : p.kinds.contains('call')
          ? 'Called you'
          : p.kinds.contains('whatsapp')
              ? 'Wrote on WhatsApp'
              : p.times > 1
                  ? 'Looked ${p.times} times'
                  : 'Looked at it';

  @override
  Widget build(BuildContext context) {
    final s = context.store, l = s.byId(widget.id), c = context.c, v = _v;
    if (l == null) return const Pg(title: 'Visitors', children: [Empty('box', 'Post deleted', 'It is no longer in the app.')]);
    return Pg(title: 'Visitors', children: [
      Box(
        outline: true,
        pad: const EdgeInsets.all(12),
        child: Row(children: [
          SizedBox(width: 72, height: 62, child: Shot(l.photos.first, radius: 12)),
          gap12,
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.b(l.title, lines: 1), Sub('${money(l.lowest)} ${l.span}, ${l.area}', size: 12.5, lines: 1)])),
        ]),
      ),
      gap12,
      Row(children: [
        for (final (i, x) in [('${v?.views ?? l.views}', 'People looked'), ('${v?.calls ?? l.calls}', 'Got in touch')].indexed) ...[
          if (i > 0) gap12,
          Expanded(child: Box(child: Column(children: [T(x.$1, size: 24, w: FontWeight.w700), Sub(x.$2, size: 12.5, lines: 1)]))),
        ],
      ]),
      gap16,
      if (_error != null) ...[Sub(_error!, align: TextAlign.center), gap12, Btn('Try again', _load, ghost: true)]
      else if (v == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: SizedBox.square(dimension: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: c.ink))))
      else ...[
        if (v.people.isEmpty && v.hidden == 0) const Empty('bell', 'No visitors yet', 'People who open this post will show here.'),
        for (final p in v.people)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Box(
              outline: true,
              pad: const EdgeInsets.all(12),
              child: Row(children: [
                Avatar(p.name, photo: p.photo),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.b(p.name, size: 14.5, lines: 1), Sub('${_did(p)}, ${ago(p.at, s.now()).toLowerCase()}', size: 12.5)])),
                gap8,
                Btn('Call', () => openLink(context, Uri(scheme: 'tel', path: '+91${p.mobile}')), small: true, icon: Icons.call_rounded),
              ]),
            ),
          ),
        if (v.hidden > 0) ...[
          gap4,
          Sub('${v.hidden == 1 ? '1 more person looked and keeps' : '${v.hidden} more people looked and keep'} their number private. They can ask you for a call from the post.', align: TextAlign.center),
        ],
      ],
    ]);
  }
}
