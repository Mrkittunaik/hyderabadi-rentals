import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../notice.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'auth.dart';
import 'listing.dart';
import 'post.dart';
import 'shell.dart';

class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store, u = s.user;
    if (u == null) return const SizedBox();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const TopBar(),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 14, 20, 28), children: [
              Box(
                pad: const EdgeInsets.all(14),
                radius: 16,
                onTap: () => go(context, const EditProfilePage()),
                child: Row(children: [
                  Avatar(u.name, size: 58),
                  gap12,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      T(u.name, size: 18, w: FontWeight.w700, height: 1.25),
                      if (u.mobile.isNotEmpty) Sub('+91 ${u.mobile}'),
                      if (u.email.isNotEmpty) Sub(u.email, lines: 1),
                    ]),
                  ),
                  gap8,
                  Icon(Icons.chevron_right_rounded, color: context.c.sub),
                ]),
              ),
              gap16,
              Row(children: [
                Expanded(child: _Stat('${s.mine.where((l) => !l.rented && !l.expired(s.now())).length}', 'Live posts', () => s.setTab(2))),
                gap12,
                Expanded(child: _Stat('${s.postsLeft}', 'Posts left', () => s.setTab(2))),
              ]),
              _Group('My homes', [
                _Option('My posts', '${s.mine.length} total', Icons.home_work_rounded, const Color(0xFF12924F), () => s.setTab(2)),
                _Option('Post a rental', '${s.postsLeft} of $maxPosts left', Icons.add_home_rounded, const Color(0xFFE8590C), () => startPost(context)),
                _Option('Saved homes', '${s.savedLive.length} saved', Icons.favorite_rounded, const Color(0xFFD6336C), () => s.setTab(3)),
              ]),
              _Group('App', [
                _Option('Notifications', '${s.unread} unread', Icons.notifications_rounded, const Color(0xFF1766F0), () => go(context, const NotificationsPage())),
                _Option('Dark mode', s.dark ? 'On' : 'Off', Icons.dark_mode_rounded, const Color(0xFF5F3DC4), s.toggleDark, trailing: Switch(value: s.dark, onChanged: (_) => s.toggleDark(), activeThumbColor: context.c.bg, activeTrackColor: context.c.ink)),
              ]),
              _Group('More', [
                _Option('Help', 'How posting works, staying safe', Icons.help_rounded, const Color(0xFF0C8599), () => go(context, const HelpPage())),
                _Option('Photo credits', 'Who took the photos', Icons.photo_camera_rounded, const Color(0xFF495057), () => go(context, const CreditsPage())),
              ]),
              gap16,
              Btn('Sign out', () {
                final root = Navigator.of(context, rootNavigator: true);
                root.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginPage()), (_) => false);
                s.logout();
              }, ghost: true, icon: Icons.logout_rounded, color: context.c.bad),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A titled card of options with thin lines between them.
class _Group extends StatelessWidget {
  const _Group(this.title, this.options);
  final String title;
  final List<_Option> options;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(2, 20, 0, 8), child: Semantics(header: true, child: T(title, size: 15, w: FontWeight.w700))),
        Box(
          outline: true,
          radius: 16,
          pad: EdgeInsets.zero,
          child: Column(children: [
            for (final (i, o) in options.indexed) ...[
              if (i > 0) Padding(padding: const EdgeInsets.only(left: 62), child: Container(height: 1, color: context.c.line)),
              o,
            ],
          ]),
        ),
      ]);
}

/// Coloured icon and text on the left, arrow at the far right.
class _Option extends StatelessWidget {
  const _Option(this.title, this.sub, this.icon, this.color, this.onTap, {this.trailing});
  final String title, sub;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(children: [
              Container(width: 38, height: 38, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(11)), child: Icon(icon, size: 20, color: Colors.white)),
              gap12,
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T.b(title, size: 14.5), Sub(sub, size: 12)])),
              gap8,
              trailing ?? Icon(Icons.chevron_right_rounded, color: context.c.sub),
            ]),
          ),
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.n, this.label, this.onTap);
  final String n, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Box(onTap: onTap, child: Center(child: Column(children: [T(n, size: 22, w: FontWeight.w700), Sub(label, size: 12.5, align: TextAlign.center)])));
}

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({super.key});
  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late final _name = TextEditingController(text: context.read.user!.name), _mobile = TextEditingController(text: context.read.user!.mobile);

  /// The number someone logs in with stays fixed.
  late final bool _fixed = context.read.user!.email.isEmpty;
  Map<String, String> _e = {};

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  void _save() {
    final s = context.read, m = _mobile.text, other = s.byMobile(m);
    final e = {
      if (_name.text.trim().length < 2) 'name': 'Enter your name.',
      if (!_fixed && m.isNotEmpty && !goodMobile(m)) 'mobile': badMobile,
      if (!_fixed && m.isNotEmpty && other != null && other != s.user) 'mobile': 'Another account uses this number.',
    };
    setState(() => _e = e);
    if (e.isNotEmpty) return;
    s.updateProfile(_name.text.trim(), m);
    toast(context, 'Profile saved');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Pg(title: 'My profile', bottom: Btn('Save', _save), children: [
        Center(child: Avatar(context.store.user?.name ?? '', size: 84)),
        gap24,
        Field('Full name', _name, hint: 'Your name', error: _e['name']),
        if (_fixed) Rows([('Mobile', '+91 ${_mobile.text}')]) else Field('Mobile number', _mobile, hint: '10-digit number', digits: 10, error: _e['mobile']),
      ]);
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store, c = context.c;
    return Pg(
      title: 'Notifications',
      trailing: s.unread == 0 ? const ModeBtn() : IconBtn(Icons.done_all_rounded, 'Mark all read', s.markAllRead),
      children: [
        if (s.notes.isEmpty) const Empty('bell', 'Nothing new', 'We’ll tell you when a post is about to end.'),
        for (final (i, n) in s.notes.indexed)
          Appear(
            key: ObjectKey(n),
            index: i,
            child: Box(
              outline: n.read,
              onTap: () => openNote(context, n),
              child: Row(children: [
                Pic(n.pic, size: 46, pad: 3, radius: 11),
                gap12,
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [T(n.text, w: n.read ? FontWeight.w400 : FontWeight.w600), Sub(ago(n.time, s.now()), size: 12)])),
                if (!n.read) Container(width: 8, height: 8, margin: const EdgeInsets.only(left: 8), decoration: BoxDecoration(color: c.bad, shape: BoxShape.circle)),
              ]),
            ),
          ),
      ],
    );
  }
}

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  static const _items = [
    ('How long does a post stay up?', 'Seven days. After that it comes down by itself. If the place is still free, open it in My posts and tap Post again.'),
    ('How many homes can I post?', 'Ten every seven days. Deleting a post does not give the place back.'),
    ('Can I change a post?', 'Yes. Open it in My posts and tap Edit. The seven days keep counting from the first day.'),
    ('It’s rented. What now?', 'Open it in My posts and tap Mark as rented. It is hidden straight away.'),
    ('How do I stay safe?', 'Visit the place first. Ask to see the owner’s papers and get a written agreement. Don’t send a deposit or an OTP to someone you have not met.'),
  ];
  @override
  Widget build(BuildContext context) => Pg(title: 'Help', children: [
        const Center(child: Pic('headset', size: 120, radius: 24, pad: 10)),
        gap24,
        for (final q in _items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Box(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [T.b(q.$1, size: 15), gap4, Sub(q.$2)])),
          ),
      ]);
}

/// Names the photographers whose licences ask for it.
class CreditsPage extends StatelessWidget {
  const CreditsPage({super.key});
  static const _by = [
    ('w06', 'The Charminar on a cloudy day', 'Santosh Kumar Velamala, CC BY-SA 4.0, cropped', 'https://commons.wikimedia.org/wiki/File:The_Charminar_on_a_cloudy_day.jpg'),
    ('w04', 'Hitec City', 'Syced, CC0', 'https://commons.wikimedia.org/wiki/File:Hitec_City_(65584).jpg'),
  ];
  @override
  Widget build(BuildContext context) => Pg(title: 'Photo credits', children: [
        for (final p in _by) LinkRow(title: p.$2, sub: p.$3, leading: SizedBox(width: 48, height: 48, child: Shot(p.$1, radius: 10)), onTap: () => openLink(context, Uri.parse(p.$4))),
        gap12,
        const Sub('Home photos in the example posts are from Unsplash, used under the Unsplash License. They do not show the places described. Maps are © OpenStreetMap contributors.', align: TextAlign.center),
      ]);
}
