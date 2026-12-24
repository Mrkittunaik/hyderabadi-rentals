import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../data.dart';
import '../notice.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'auth.dart';
import 'listing.dart';
import 'post.dart';
import 'shell.dart';
import 'update.dart';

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
                      Sub('+91 ${u.mobile}'),
                    ]),
                  ),
                  gap8,
                  Icon(Icons.chevron_right_rounded, color: context.c.sub),
                ]),
              ),
              gap16,
              Row(children: [
                Expanded(child: _Stat('${s.mine.where((l) => !l.rented && l.hidden == null && !l.expired(s.now())).length}', 'Live posts', () => s.setTab(2))),
                gap12,
                Expanded(child: _Stat('${s.postsLeft}', 'Posts left', () => s.setTab(2))),
              ]),
              _Group('My homes', [
                _Option('My posts', '${s.mine.length} total', Icons.home_work_rounded, const Color(0xFF12924F), () => s.setTab(2)),
                _Option('Post a rental', '${s.postsLeft} of ${s.config.maxPosts} left', Icons.add_home_rounded, const Color(0xFFE8590C), () => startPost(context)),
                _Option('Saved homes', '${s.savedLive.length} saved', Icons.favorite_rounded, const Color(0xFFD6336C), () => s.setTab(3)),
              ]),
              _Group('App', [
                _Option('Notifications', '${s.unread} unread', Icons.notifications_rounded, const Color(0xFFC9400A), () => go(context, const NotificationsPage())),
                _Option('Dark mode', s.dark ? 'On' : 'Off', Icons.dark_mode_rounded, const Color(0xFF5F3DC4), s.toggleDark, trailing: Switch(value: s.dark, onChanged: (_) => s.toggleDark(), activeThumbColor: context.c.bg, activeTrackColor: context.c.ink)),
              ]),
              _Group('More', [
                _Option('App update', s.update == null ? 'Version $appVersion, up to date' : 'Version ${s.update!.version} is ready', Icons.system_update_rounded, const Color(0xFFC9400A), () async {
                  await s.refresh();
                  if (!context.mounted) return;
                  s.update == null ? toast(context, s.online ? 'You have the newest version.' : 'No internet right now.') : offerUpdate(context);
                }),
                _Option('Help', 'How posting works, staying safe', Icons.help_rounded, const Color(0xFF0B7F3F), () => go(context, const HelpPage())),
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
  late final _name = TextEditingController(text: context.read.user!.name);
  final _old = TextEditingController(), _new = TextEditingController();
  Map<String, String> _e = {};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _old, _new]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim(), changing = _old.text.isNotEmpty || _new.text.isNotEmpty;
    setState(() => _e = {
          if (name.length < 2) 'name': 'Enter your name.',
          if (changing && _old.text.isEmpty) 'old': 'Enter your current password.',
          if (changing && _new.text.length < 6) 'new': 'Use 6 or more characters.',
        });
    if (_e.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read.updateProfile(name: name, current: changing ? _old.text : null, password: changing ? _new.text : null);
      if (!mounted) return;
      toast(context, changing ? 'Profile and password saved' : 'Profile saved');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Pg(title: 'My profile', bottom: Btn(_busy ? 'Saving…' : 'Save', _busy ? null : _save), children: [
        Center(child: Avatar(context.store.user?.name ?? '', size: 84)),
        gap24,
        Field('Full name', _name, hint: 'Your name', max: 50, error: _e['name']),
        Rows([('Mobile', '+91 ${context.store.user?.mobile ?? ''}')]),
        const Head('Change password'),
        Field('Current password', _old, hint: 'Leave empty to keep it', secret: true, error: _e['old']),
        Field('New password', _new, hint: '6 or more characters', secret: true, error: _e['new']),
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
  static List<(String, String)> _items(Config c) => [
    ('How long does a post stay up?', '${c.postDays} days. After that it comes down by itself. If the place is still free, open it in My posts and tap Post again.'),
    ('How many homes can I post?', '${c.maxPosts} every ${c.postDays} days. Deleting a post does not give the place back.'),
    ('Who sees my room or flat number?', 'Only you and our team, unless you turn on Show to everyone when you post.'),
    ('Can I change a post?', 'Yes. Open it in My posts and tap Edit. The end date stays the same.'),
    ('It’s rented. What now?', 'Open it in My posts and tap Mark as rented. It is hidden straight away.'),
    ('What does the team see?', 'Your name and number, your posts, and which homes you open, call or write about. We use it to help people and stop misuse.'),
    ('How do I stay safe?', 'Visit the place first. Ask to see the owner’s papers and get a written agreement. Don’t send a deposit to someone you have not met.'),
  ];
  @override
  Widget build(BuildContext context) => Pg(title: 'Help', children: [
        const Center(child: Pic('headset', size: 120, radius: 24, pad: 10)),
        gap24,
        for (final q in _items(context.store.config))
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
