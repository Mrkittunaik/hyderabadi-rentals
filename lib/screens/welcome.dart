import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../photos.dart';
import '../store.dart';
import '../ui.dart';
import 'auth.dart';

class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) context.read.user == null ? go(context, const Welcome(), replace: true) : enterApp(context);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final p in welcomePages) {
      precacheImage(ResizeImage.resizeIfNeeded(decodeWidth(context, MediaQuery.sizeOf(context).width), null, AssetImage('assets/photo/${p.$1}.webp')), context);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Stack(children: [
              Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Pic('logo', size: 96, bare: true),
                  T('Hyderabadi', size: 36, w: FontWeight.w700, color: Colors.white),
                  T('Rentals', size: 36, w: FontWeight.w700, color: Colors.white, height: 1),
                ]),
              ),
              Align(alignment: Alignment(0, .94), child: T('Homes across Hyderabad', size: 13, color: Color(0xFFA6A6A6))),
            ]),
          ),
        ),
      );
}

const welcomePages = [
  ('w06', 'Find a home\nin Hyderabad', 'Hostels, rooms, flats, houses and villas, all in one place.'),
  ('u29', 'See what’s near you', 'Share your location or pick an area, then choose how far to look.'),
  ('u11', 'Post your place', 'Add photos, rent and deposit. Everyone sees it at once.'),
  ('u28', 'Always fresh', 'Every post comes down by itself after a few days, so old homes don’t pile up.'),
];

class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final _pages = PageController();
  int _i = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _done() => go(context, const LoginPage(), replace: true);

  @override
  Widget build(BuildContext context) {
    final last = _i == welcomePages.length - 1;
    return Scaffold(
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            PageView.builder(
              controller: _pages,
              itemCount: welcomePages.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (context, i) => _Slide(_pages, i),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: SizedBox(height: 48, child: Row(children: [
                  const SizedBox(width: 72, child: Center(child: ModeBtn(color: Colors.white))),
                  const Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: T('Hyderabadi Rentals', size: 19, w: FontWeight.w700, color: Colors.white))),
                  SizedBox(width: 72, child: TextButton(onPressed: _done, style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: EdgeInsets.zero), child: const T.b('Skip', color: Colors.white))),
                ])),
              ),
            ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
            child: Column(children: [
              StepBars(_i + 1, welcomePages.length),
              const SizedBox(height: 20),
              Btn(last ? 'Get started' : 'Next', last ? _done : () => _pages.nextPage(duration: const Duration(milliseconds: 550), curve: Curves.easeOutCubic)),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Slide extends StatelessWidget {
  const _Slide(this.pages, this.i);
  final PageController pages;
  final int i;

  @override
  Widget build(BuildContext context) {
    final p = welcomePages[i];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ClipRect(
          // The photo drifts and grows slightly as the page moves.
          child: AnimatedBuilder(
            animation: pages,
            builder: (context, child) {
              final page = pages.hasClients && pages.position.haveDimensions ? pages.page! : i.toDouble();
              final d = MediaQuery.disableAnimationsOf(context) ? 0.0 : (page - i).clamp(-1.0, 1.0);
              return Transform.translate(offset: Offset(d * 70, 0), child: Transform.scale(scale: 1.02 + d.abs() * .14, child: child));
            },
            child: Stack(fit: StackFit.expand, children: [
              Shot(p.$1, radius: 0),
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment(0, -.45), colors: [Color(0xB3000000), Color(0x00000000)]))),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 112),
          child: Column(children: [
            Semantics(header: true, child: T(p.$2, align: TextAlign.center, size: 26, w: FontWeight.w700, height: 1.12)),
            const SizedBox(height: 10),
            T(p.$3, size: 15, color: context.c.sub, align: TextAlign.center),
          ]),
        ),
      ),
    ]);
  }
}
