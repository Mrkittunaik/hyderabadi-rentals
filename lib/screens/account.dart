import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../data.dart';
import '../notice.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'auth.dart';
import 'listing.dart';
import 'plan.dart';
import 'post.dart';
import 'shell.dart';
import 'terms.dart';
import 'update.dart';

class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  Widget _switch(BuildContext context, bool on, VoidCallback f) => Switch(value: on, onChanged: (_) => f(), activeThumbColor: context.c.bg, activeTrackColor: context.c.ink);
  Future<void> _open(BuildContext context) async {
    try {
      await context.read.updateProfile(open: !context.read.user!.open);
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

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
                  Avatar(u.name, size: 58, photo: u.photo),
                  gap12,
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Flexible(child: T(u.name, size: 18, w: FontWeight.w700, height: 1.25)), if (s.hasPlan) const Tick(size: 19)]),
                      Sub('+91 ${u.mobile}'),
                      if (u.photo.isEmpty) const Sub('Tap to add your photo', size: 12.5) else if (u.role.isNotEmpty) Sub(u.role, size: 12.5),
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
                Expanded(child: _Stat('${s.postsLeft}', 'Places left', () => s.setTab(2))),
              ]),
              _Group('My homes', [
                _Option('My posts', '${s.mine.length} total', Icons.home_work_rounded, const Color(0xFF12924F), () => s.setTab(2)),
                _Option('Post a rental', '${s.postsLeft} of ${s.config.maxPosts} left', Icons.add_home_rounded, const Color(0xFFE8590C), () => startPost(context)),
                _Option('Saved homes', '${s.savedLive.length} saved', Icons.favorite_rounded, const Color(0xFFD6336C), () => s.setTab(3)),
              ]),
              if (s.config.plans.isNotEmpty) _Group('Plan', [_Option('My plan', s.hasPlan ? 'On until ${fmtDate(u.planEnds!)}' : u.asked.isNotEmpty ? 'Waiting for the payment check' : 'Free now, 1 month for ${money(s.config.plans.first.price)}', Icons.workspace_premium_rounded, const Color(0xFFB8860B), () => go(context, const PlanPage()))]),
              _Group('App', [
                _Option('Notifications', '${s.unread} unread', Icons.notifications_rounded, const Color(0xFFC9400A), () => go(context, const NotificationsPage())),
                _Option('Match alerts', 'New posts that fit what you search often', Icons.notifications_active_rounded, const Color(0xFF0B7F3F), s.toggleAlerts, trailing: _switch(context, s.matchAlerts, s.toggleAlerts)),
                _Option('Owners can call me', 'Shows your name and number to owners whose homes you open', Icons.phone_callback_rounded, const Color(0xFF7A5230), () => _open(context), trailing: _switch(context, u.open, () => _open(context))),
                if (s.santaDays) _Option('Santa', s.santa ? 'Flying on your screen' : 'Off', Icons.card_giftcard_rounded, const Color(0xFFDC1631), () => s.setSanta(!s.santa), trailing: _switch(context, s.santa, () => s.setSanta(!s.santa))),
                _Option('Dark mode', s.dark ? 'On' : 'Off', Icons.dark_mode_rounded, const Color(0xFF5F3DC4), s.toggleDark, trailing: _switch(context, s.dark, s.toggleDark)),
              ]),
              _Group('More', [
                _Option('App update', s.update == null ? 'Version $appVersion, up to date' : 'Version ${s.update!.version} is ready', Icons.system_update_rounded, const Color(0xFFC9400A), () async {
                  await s.refresh();
                  if (!context.mounted) return;
                  s.update == null ? toast(context, s.online ? 'You have the newest version.' : 'No internet right now.') : offerUpdate(context);
                }),
                _Option('Help', 'How posting works, staying safe', Icons.help_rounded, const Color(0xFF0B7F3F), () => go(context, const HelpPage())),
                _Option('Terms and privacy', 'The rules, refunds and your data', Icons.gavel_rounded, const Color(0xFF7A5230), () => go(context, const TermsPage())),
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
  late final _email = TextEditingController(text: context.read.user!.email), _about = TextEditingController(text: context.read.user!.about);
  final _old = TextEditingController(), _new = TextEditingController();
  late String _role = context.read.user!.role;

  /// A new photo, empty bytes to take the old one away, or null for no change.
  Uint8List? _photo;

  Future<void> _photoMenu() async {
    final has = _photo?.isNotEmpty ?? context.read.user!.photo.isNotEmpty;
    final what = await sheet<String>(context, 'Your photo', (ctx) => [
          Btn('Gallery', () => Navigator.pop(ctx, 'gallery'), icon: Icons.photo_library_outlined),
          gap12,
          Btn('Camera', () => Navigator.pop(ctx, 'camera'), ghost: true, icon: Icons.photo_camera_outlined),
          if (has) ...[gap12, Btn('Remove photo', () => Navigator.pop(ctx, 'remove'), ghost: true, icon: Icons.delete_outline_rounded, color: ctx.c.bad)],
        ]);
    if (what == null || !mounted) return;
    if (what == 'remove') return setState(() => _photo = Uint8List(0));
    try {
      final x = await ImagePicker().pickImage(source: what == 'camera' ? ImageSource.camera : ImageSource.gallery, maxWidth: 700, maxHeight: 700, imageQuality: 85, preferredCameraDevice: CameraDevice.front);
      final b = await x?.readAsBytes();
      if (b != null && mounted) setState(() => _photo = b);
    } catch (_) {
      if (mounted) toast(context, 'Could not open your photos. Check the app’s permission.');
    }
  }

  Map<String, String> _e = {};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _about, _old, _new]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim(), changing = _old.text.isNotEmpty || _new.text.isNotEmpty;
    setState(() => _e = {
          if (name.length < 2) 'name': 'Enter your name.',
          if (_email.text.trim().isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim())) 'email': 'That email is not right.',
          if (changing && _old.text.isEmpty) 'old': 'Enter your current password.',
          if (changing && _new.text.length < 6) 'new': 'Use 6 or more characters.',
        });
    if (_e.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read.updateProfile(name: name, email: _email.text.trim(), role: _role, about: _about.text.trim(), photo: _photo, current: changing ? _old.text : null, password: changing ? _new.text : null);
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
        Center(
          child: Semantics(
            button: true,
            label: 'Change photo',
            child: GestureDetector(
              onTap: _photoMenu,
              child: Stack(children: [
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: _photo?.isNotEmpty ?? false ? ClipOval(child: Image.memory(_photo!, width: 96, height: 96, fit: BoxFit.cover, cacheWidth: 300)) : Avatar(context.store.user?.name ?? '', size: 96, photo: _photo == null ? context.store.user?.photo ?? '' : ''),
                ),
                Positioned(right: 0, bottom: 0, child: Container(padding: const EdgeInsets.all(7), decoration: BoxDecoration(color: context.c.ink, shape: BoxShape.circle, border: Border.all(color: context.c.bg, width: 2)), child: Icon(Icons.photo_camera_rounded, size: 16, color: context.c.bg))),
              ]),
            ),
          ),
        ),
        gap24,
        Field('Full name', _name, hint: 'Your name', max: 50, need: true, error: _e['name']),
        Field('Email', _email, hint: 'name@example.com', max: 100, need: false, email: true, error: _e['email']),
        const Need('I am', false),
        gap8,
        Wrap(spacing: 8, runSpacing: 8, children: [for (final r in roles) ChoiceTag(r, _role == r, () => setState(() => _role = _role == r ? '' : r))]),
        gap16,
        Field('About you', _about, hint: 'Family of four, two flats in Madhapur', max: 200, lines: 2, need: false),
        Rows([('Mobile', '+91 ${context.store.user?.mobile ?? ''}')]),
        gap8,
        const Sub('Others see your name, photo and what you are. Only our team sees your email.', size: 12.5, align: TextAlign.center),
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
    ('How do I find a place?', 'On Home, pick a place and how far to look, then use the filters in Explore. The map shows every price. Shops and offices are at the end of Home.'),
    ('How long does a post stay up?', '${c.postDays} days, for free. After that it comes down by itself, and you can post it again. With a plan it stays up until the plan ends.'),
    ('What does the plan give?', 'Your posts stay up without posting again, and a blue tick shows next to your name. The tick means you have a plan; it is not a check of your papers. Both end with the plan.'),
    ('How many places can I post?', '${c.maxPosts} at a time, of any type. A flat, a house, a room or a shop is one place, and so is each room of a PG. Places from another account on the same phone count too. Delete one to post another, or wait until one ends.'),
    ('Why can’t I post the same room again?', 'Each room or flat can be up only once. Change the floor or number if it is another one, or edit the post you have.'),
    ('Who sees my room or flat number?', 'Only you and our team, unless you turn on Show to everyone when you post.'),
    ('Can I change a post?', 'Yes. Open it in My posts and tap Edit. The end date stays the same.'),
    ('It’s rented. What now?', 'Open it in My posts and tap Mark as rented. It is hidden straight away.'),
    ('Who sees that I opened a home?', 'The owner sees how many people looked. Your name and number show only if you call, write, ask for a call, or turn on Owners can call me in Account.'),
    ('What does the team see?', 'Your profile and number, your posts, which homes you open, call or write about, and a scrambled code for your phone. We use it to help people and stop misuse. What you search for stays on your phone.'),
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
    ('s01', 'Bedspread shop, Tripolia Bazar, Jaipur', 'Daniel Villafruela, CC BY-SA 3.0, cropped', 'https://commons.wikimedia.org/wiki/File:Jaipur-Tripolia_Bazar-Bedspread_shop-20131017.jpg'),
    ('s02', 'Textile shop in Jaipur', 'Ninara, CC BY 2.0, cropped', 'https://commons.wikimedia.org/wiki/File:Textile_shop_in_Jaipur.jpg'),
    ('w04', 'Hitec City', 'Syced, CC0', 'https://commons.wikimedia.org/wiki/File:Hitec_City_(65584).jpg'),
  ];
  @override
  Widget build(BuildContext context) => Pg(title: 'Photo credits', children: [
        for (final p in _by) LinkRow(title: p.$2, sub: p.$3, leading: SizedBox(width: 48, height: 48, child: Shot(p.$1, radius: 10)), onTap: () => openLink(context, Uri.parse(p.$4))),
        gap12,
        const Sub('Home photos in the example posts are from Unsplash, used under the Unsplash License. They do not show the places described. The other shop and office photos are in the public domain (CC0), from rawpixel and StockSnap. Maps are © OpenStreetMap contributors. Santa’s reindeer are based on the Stag model by Quaternius, CC0.', align: TextAlign.center),
      ]);
}
