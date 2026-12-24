import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../ui.dart';

/// The same words as server/public/policies.html, so they can be read without internet. Change both together.
class TermsPage extends StatelessWidget {
  const TermsPage({super.key, this.privacy = false});

  /// Shows how personal data is used instead of the rules.
  final bool privacy;

  static const _terms = [
    ('What the app does', ['Hyderabadi Rentals shows homes, rooms and places for business that people offer for rent. Owners write their own posts. We do not own the places, and we are not part of the agreement between an owner and a tenant.']),
    ('Posting', [
      'Post only places that you may rent out, with true photos, rent and deposit. Goods, services and sales are not allowed.',
      'We may hide posts or block accounts and phones that break these rules or mislead people.',
      'Visit a place and see its papers before you pay anyone. Payments between you and an owner happen outside the app.',
    ]),
    ('Plans', ['Posting is free within the free limits shown in the app. A plan is one payment for a fixed time. It keeps your posts up, gives you more posts and shows a blue tick. The tick means that you have a plan; it does not mean that we checked your identity or your place. A plan never renews by itself.']),
    ('Cancelling and refunds', [
      'If you close the payment before it is done, nothing is charged.',
      'If money left your account but the plan did not start, or you were charged twice, you get it back in full. Banks usually take 5 to 7 working days.',
      'Once a plan has started, its price is not returned when you stop using it early.',
    ]),
  ];
  static const _privacy = [
    ('What we keep', ['Your name, mobile number, scrambled password, posts and photos, and, if you add them, your email, photo and a few words about you. We also keep which posts you open, call or write about, a scrambled code for your phone, and your payments.']),
    ('Who sees it', ['Others see your name, photo and posts, with the phone number and address on each post. An owner sees your name and number only if you call, write, ask for a call or turn that on in Account. Our team can see everything listed above except your password.']),
    ('Location', ['The app uses it on your phone to show what is near. It is not sent to us, except the place you choose for a post.']),
    ('Payments', ['A payment company handles them, and its name shows on the payment page. We get the amount, the way you paid and whether it worked, never your card or bank details.']),
    ('Others', ['Maps come from OpenStreetMap, whose servers see your internet address when a map opens.']),
  ];

  @override
  Widget build(BuildContext context) => Pg(title: privacy ? 'Privacy Policy' : 'Terms and Conditions', bell: false, children: [
        for (final (head, lines) in privacy ? _privacy : _terms)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Box(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                T.b(head, size: 15),
                for (final l in lines) Padding(padding: const EdgeInsets.only(top: 6), child: Sub(l)),
              ]),
            ),
          ),
        gap8,
        Btn(privacy ? 'Read the Terms and Conditions' : 'Read the Privacy Policy', () => go(context, TermsPage(privacy: !privacy), replace: true), ghost: true),
      ]);
}

/// "By continuing you agree to our Terms and Conditions and Privacy Policy." Both names open their page.
class TermsLine extends StatefulWidget {
  const TermsLine(this.start, {super.key});
  final String start;
  @override
  State<TermsLine> createState() => _TermsLineState();
}

class _TermsLineState extends State<TermsLine> {
  late final _terms = TapGestureRecognizer()..onTap = () => go(context, const TermsPage());
  late final _privacy = TapGestureRecognizer()..onTap = () => go(context, const TermsPage(privacy: true));

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, link = TextStyle(fontWeight: FontWeight.w700, color: c.ink, decoration: TextDecoration.underline);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text.rich(
        TextSpan(children: [TextSpan(text: '${widget.start} you agree to our '), TextSpan(text: 'Terms and Conditions', style: link, recognizer: _terms), const TextSpan(text: ' and '), TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy), const TextSpan(text: '.')]),
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, height: 1.6, color: c.sub),
      ),
    );
  }
}
