import 'package:material_ui/material_ui.dart';

import '../anim.dart';
import '../main.dart';
import '../store.dart';
import '../ui.dart';
import 'listing.dart';
import 'terms.dart';
import 'update.dart';
import 'welcome.dart';

final _mobileOk = RegExp(r'^[6-9]\d{9}$');
const badMobile = 'Enter a 10-digit mobile number that starts with 6, 7, 8 or 9.';
bool goodMobile(String m) => _mobileOk.hasMatch(m);

/// Log in, or make an account, with a mobile number and a password.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.fresh = false});

  /// Opens on Create account.
  final bool fresh;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _name = TextEditingController(), _mobile = TextEditingController(), _pass = TextEditingController();
  late bool _fresh = widget.fresh;
  bool _show = false;
  Map<String, String> _e = {};

  @override
  void dispose() {
    for (final c in [_name, _mobile, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  void _clear(String k) => _e.containsKey(k) ? setState(() => _e.remove(k)) : null;

  Future<void> _go() async {
    final name = _name.text.trim(), mobile = _mobile.text, pass = _pass.text;
    setState(() => _e = {
          if (_fresh && name.length < 2) 'name': 'Enter your name.',
          if (!goodMobile(mobile)) 'mobile': badMobile,
          if (_fresh && pass.length < 6) 'pass': 'Use 6 or more characters.' else if (pass.isEmpty) 'pass': 'Enter your password.',
        });
    if (_e.isNotEmpty) return;
    final s = context.read;
    final ok = await showWork(
      context,
      scene: Scene.door,
      doing: _fresh ? 'Making your key' : 'Unlocking the door',
      title: _fresh ? 'Welcome home, ${name.split(' ').first}' : 'Welcome back',
      failed: _fresh ? 'No account yet' : 'The door stayed shut',
      work: (_) => _fresh ? s.signUp(name, mobile, pass) : s.logIn(mobile, pass),
    );
    if (ok && mounted) enterApp(context);
  }

  void _forgot() {
    final s = context.read, help = s.config.supportPhone;
    sheet<void>(context, 'Forgot your password?', (ctx) => [
          Sub(help.isEmpty ? 'Our team can set a new one for you. A help number will be added here soon.' : 'Contact us from your own number and we’ll set a new one for you.', align: TextAlign.center),
          gap24,
          if (help.isNotEmpty) ...[
            Btn('WhatsApp us', () => openLink(ctx, Uri.https('wa.me', '/91$help', {'text': 'Hi, I forgot my Hyderabadi Rentals password. My number is ${_mobile.text}.'})), icon: Icons.chat_rounded),
            gap12,
            Btn('Call us', () => openLink(ctx, Uri(scheme: 'tel', path: '+91$help')), ghost: true, icon: Icons.call_rounded),
          ] else
            Btn('OK', () => Navigator.pop(ctx)),
        ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, ended = context.store.endedBecause;
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Pg(
      title: _fresh ? 'Create your account' : 'Log in',
      bell: false,
      back: () => go(context, const Welcome(), replace: true),
      bottom: Btn(_fresh ? 'Create account' : 'Log in', _go),
      children: [
        // Makes room for the keyboard.
        AnimatedSize(duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic, alignment: Alignment.topCenter, child: typing ? const SizedBox(width: double.infinity) : const Padding(padding: EdgeInsets.only(bottom: 18), child: Skyline())),
        if (ended != null) ...[
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: c.waitSoft, borderRadius: BorderRadius.circular(12)), child: T.b(ended, size: 13, color: c.waitText, align: TextAlign.center)),
          gap16,
        ],
        const UpdateLine(),
        _Switch(_fresh, (v) => setState(() {
              _fresh = v;
              _e = {};
            })),
        gap16,
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _fresh ? Field('Full name', _name, key: const ValueKey('name'), hint: 'Your name', error: _e['name'], onChanged: (_) => _clear('name')) : const SizedBox(width: double.infinity),
          ),
        ),
        Field('Mobile number', _mobile, hint: '10-digit number', digits: 10, error: _e['mobile'], onChanged: (_) => _clear('mobile')),
        Field('Password', _pass, hint: _fresh ? '6 or more characters' : 'Your password', secret: !_show, error: _e['pass'], onChanged: (_) => _clear('pass')),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: TextButton.icon(onPressed: () => setState(() => _show = !_show), style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 6)), icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19, color: c.ink), label: T.b(_show ? 'Hide' : 'Show', size: 13))),
          if (!_fresh) Flexible(flex: 2, child: TextButton(onPressed: _forgot, style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: 6)), child: const T.b('Forgot password?', size: 13))),
        ]),
        if (_fresh) const Sub('People see your name on homes you post. Keep your password safe; you need it to log in.', size: 12.5, align: TextAlign.center),
        TermsLine(_fresh ? 'By creating an account' : 'By logging in'),
      ],
    );
  }
}

/// Two halves with a black tab that slides between them.
class _Switch extends StatelessWidget {
  const _Switch(this.right, this.onChanged);
  final bool right;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.fill, borderRadius: BorderRadius.circular(23)),
      child: Stack(children: [
        AnimatedAlign(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: right ? Alignment.centerRight : Alignment.centerLeft,
          child: FractionallySizedBox(widthFactor: .5, heightFactor: 1, child: DecoratedBox(decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(19)))),
        ),
        Row(children: [
          for (final (v, t) in const [(false, 'Log in'), (true, 'New account')])
            Expanded(
              child: Semantics(
                button: true,
                selected: right == v,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(v),
                  child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: T.b(t, size: 13.5, color: right == v ? c.bg : c.ink, lines: 1))),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}
