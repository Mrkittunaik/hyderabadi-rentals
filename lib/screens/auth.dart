import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../store.dart';
import '../ui.dart';
import '../verify.dart';
import 'welcome.dart';

final _mobileOk = RegExp(r'^[6-9]\d{9}$'), _emailOk = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$');
const badMobile = 'Enter a 10-digit mobile number that starts with 6, 7, 8 or 9.';
bool goodMobile(String m) => _mobileOk.hasMatch(m);

/// One door for everyone: a known number logs in, a new one makes an account.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _mobile = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _mobile.dispose();
    super.dispose();
  }

  void _send() {
    if (!goodMobile(_mobile.text)) return setState(() => _error = badMobile);
    go(context, OtpPage(_mobile.text));
  }

  @override
  Widget build(BuildContext context) => Pg(
        title: 'Log in or sign up',
        bell: false,
        back: () => go(context, const Welcome(), replace: true),
        bottom: Btn('Send OTP', _send),
        children: [
          const Sub('Enter your mobile number. New here? We’ll make your account next.', size: 15, align: TextAlign.center),
          gap24,
          Field('Mobile number', _mobile, hint: '10-digit number', digits: 10, error: _error, onChanged: (_) => _error == null ? null : setState(() => _error = null)),
          const _Google(),
        ],
      );
}

class _Google extends StatelessWidget {
  const _Google();

  Future<void> _open(BuildContext context) async {
    final mail = await sheet<String>(context, 'Continue with Gmail', (_) => [const _GmailForm()]);
    if (mail == null || !context.mounted) return;
    final s = context.read, known = s.byEmail(mail);
    if (known == null) {
      go(context, NamePage(email: mail));
      return;
    }
    await showResult(context, checking: 'Finding your account', title: 'Welcome, ${known.name.split(' ').first}', text: 'You’re logged in.');
    if (!context.mounted) return;
    s.login(known);
    enterApp(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final rule = Expanded(child: Container(height: 1, color: c.line));
    return Column(children: [
      gap8,
      Row(spacing: 12, children: [rule, const Sub('Or', size: 12.5), rule]),
      gap12,
      Semantics(
        button: true,
        child: Box(
          outline: true,
          radius: 12,
          pad: const EdgeInsets.symmetric(horizontal: 8),
          onTap: () => _open(context),
          child: SizedBox(
            height: 44,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Image.asset('assets/img/google.webp', width: 20, height: 20, excludeFromSemantics: true),
              gap8,
              const Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: T.b('Continue with Gmail', lines: 1))),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _GmailForm extends StatefulWidget {
  const _GmailForm();
  @override
  State<_GmailForm> createState() => _GmailFormState();
}

class _GmailFormState extends State<_GmailForm> {
  final _mail = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _mail.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        const Sub('Test version: this makes an account on this phone. Google’s own sign-in comes with the server.', align: TextAlign.center),
        gap16,
        Field('Gmail address', _mail, hint: 'name@gmail.com', error: _error),
        Btn('Continue', () {
          final m = _mail.text.trim().toLowerCase();
          _emailOk.hasMatch(m) ? Navigator.pop(context, m) : setState(() => _error = 'Enter a full email address.');
        }),
      ]);
}

class OtpPage extends StatefulWidget {
  const OtpPage(this.mobile, {super.key});
  final String mobile;
  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  final _otp = TextEditingController();
  late String _code = _make();
  bool _checking = false, _wrong = false;
  static String _make() => '${1000 + Random().nextInt(9000)}';

  @override
  void initState() {
    super.initState();
    _otp.addListener(_typed);
  }

  @override
  void dispose() {
    _otp.dispose();
    super.dispose();
  }

  /// Checks as soon as the fourth digit is in.
  Future<void> _typed() async {
    if (_otp.text.isNotEmpty && _wrong) setState(() => _wrong = false);
    if (_otp.text.length != 4 || _checking) return;
    _checking = true;
    final s = context.read, typed = _otp.text, right = typed == _code, known = s.byMobile(widget.mobile);
    await showResult(
      context,
      checking: 'Checking your OTP',
      title: !right ? 'Wrong OTP' : known == null ? 'Number verified' : 'Welcome, ${known.name.split(' ').first}',
      text: !right ? 'That OTP is not right. Try again.' : known == null ? 'Now tell us your name.' : 'You’re logged in.',
      outcome: right ? Outcome.ok : Outcome.bad,
      digits: typed,
    );
    if (!mounted) return;
    _checking = false;
    if (!right) {
      _otp.clear();
      setState(() => _wrong = true);
    } else if (known != null) {
      s.login(known);
      enterApp(context);
    } else {
      go(context, NamePage(mobile: widget.mobile), replace: true);
    }
  }

  @override
  Widget build(BuildContext context) => Pg(
        title: 'Enter OTP',
        bell: false,
        children: [
          Sub('Enter the 4-digit OTP for +91 ${widget.mobile}.', size: 15, align: TextAlign.center),
          gap24,
          OtpBoxes(_otp, wrong: _wrong),
          if (_wrong) Padding(padding: const EdgeInsets.only(top: 8), child: T.b('That OTP is not right.', size: 12.5, color: context.c.bad)),
          gap16,
          Box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              T.b('Test OTP: $_code', size: 16, align: TextAlign.center),
              gap4,
              const Sub('No SMS is sent in this version.', size: 12.5, align: TextAlign.center),
            ]),
          ),
          Center(
            child: TextButton(
              onPressed: () => setState(() {
                _code = _make();
                _wrong = false;
                _otp.clear();
              }),
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: const T.b('Make a new OTP', size: 13),
            ),
          ),
        ],
      );
}

class NamePage extends StatefulWidget {
  const NamePage({super.key, this.mobile = '', this.email = ''});
  final String mobile, email;
  @override
  State<NamePage> createState() => _NamePageState();
}

class _NamePageState extends State<NamePage> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final n = _name.text.trim();
    if (n.length < 2) return setState(() => _error = 'Enter your name.');
    final s = context.read;
    await showResult(context, checking: 'Creating your account', title: 'Account created', text: 'Welcome to Hyderabadi Rentals.');
    if (!mounted) return;
    s.register(n, mobile: widget.mobile, email: widget.email);
    enterApp(context);
  }

  @override
  Widget build(BuildContext context) => Pg(
        title: 'Create your account',
        bell: false,
        bottom: Btn('Create account', _create),
        children: [
          Sub(widget.mobile.isEmpty ? widget.email : '+91 ${widget.mobile}', size: 15, align: TextAlign.center),
          gap24,
          Field('Full name', _name, hint: 'Your name', error: _error, onChanged: (_) => _error == null ? null : setState(() => _error = null)),
          const Sub('People see this name on homes you post.', size: 12.5, align: TextAlign.center),
        ],
      );
}

/// Four boxes drawn over one hidden text field, so paste and backspace just work.
class OtpBoxes extends StatelessWidget {
  const OtpBoxes(this.ctl, {super.key, this.wrong = false});

  /// Red boxes after a wrong try.
  final bool wrong;
  final TextEditingController ctl;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      height: 54,
      child: Stack(children: [
        ListenableBuilder(
          listenable: ctl,
          builder: (_, _) => Row(spacing: 10, children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: wrong ? c.badSoft : c.fill, borderRadius: BorderRadius.circular(12), border: wrong || ctl.text.length == i ? Border.all(color: wrong ? c.bad : c.ink, width: 2) : null),
                  child: T(i < ctl.text.length ? ctl.text[i] : '', size: 22, w: FontWeight.w700),
                ),
              ),
          ]),
        ),
        Positioned.fill(
          child: Semantics(
            label: 'OTP',
            child: TextField(
              controller: ctl,
              autofocus: true,
              expands: true,
              maxLines: null,
              showCursor: false,
              enableInteractiveSelection: false,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
              style: const TextStyle(color: Colors.transparent, fontSize: 1),
              decoration: const InputDecoration(border: InputBorder.none),
            ),
          ),
        ),
      ]),
    );
  }
}
