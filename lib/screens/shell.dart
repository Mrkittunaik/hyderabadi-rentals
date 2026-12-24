import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../notice.dart';
import '../store.dart';
import '../ui.dart';
import 'account.dart';
import 'auth.dart';
import 'home.dart';
import 'explore.dart';
import 'map.dart';
import 'post.dart';
import 'saved.dart';
import 'update.dart';

/// Five tabs with the bottom bar always visible; inner pages open above the tabs.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> with WidgetsBindingObserver {
  final nav = GlobalKey<NavigatorState>();

  /// Asks for the location as soon as the app opens; without it, offers the areas.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // The keyboard may still be up from logging in.
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      final s = context.read;
      if (s.place != Place.unknown || s.area != null) return;
      await s.locate();
      if (mounted && s.area == null && s.place != Place.found && s.user != null) placeSheet(context);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read.refresh();
  }

  int? _offered;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.store, r = s.update;
    if (s.user == null) {
      // The server ended this login.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginPage()), (_) => false);
      });
    } else if (r != null && !s.mustUpdate && r.build != _offered) {
      _offered = r.build;
      // Waits until the location question is out of the way.
      Future<void>.delayed(const Duration(seconds: 3), () async {
        while (mounted && s.place == Place.finding) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (mounted && s.user != null) offerUpdate(context);
      });
    }
  }

  void _back() {
    final store = context.read;
    if (nav.currentState!.canPop()) {
      nav.currentState!.maybePop();
    } else if (store.tab != 0) {
      store.setTab(0);
    } else {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) => did ? null : _back(),
        child: Scaffold(
          body: Stack(children: [
            Navigator(key: nav, onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => const _Tabs())),
            NoticeBanner(nav),
          ]),
          bottomNavigationBar: _TabBar((i) {
            HapticFeedback.selectionClick();
            nav.currentState!.popUntil((r) => r.isFirst);
            context.read.setTab(i);
          }),
        ),
      );
}

/// The five tabs. Each is built when first opened, keeps its place, and rests while hidden.
class _Tabs extends StatefulWidget {
  const _Tabs();
  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> with SingleTickerProviderStateMixin {
  static const _pages = [HomeTab(), ExploreTab(), PostTab(), SavedTab(), AccountTab()];
  late final _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 220), value: 1);
  final _opened = <int>{};
  int? _shown;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tab = context.store.tab;
    if (tab == _shown) return;
    _opened.add(tab);
    if (_shown != null && !MediaQuery.disableAnimationsOf(context)) _fade.forward(from: .25);
    _shown = tab;
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        for (var i = 0; i < _pages.length; i++)
          if (_opened.contains(i))
            Offstage(
              key: ValueKey(i),
              offstage: i != _shown,
              child: TickerMode(
                enabled: i == _shown,
                child: i == _shown ? FadeTransition(opacity: _fade, child: RepaintBoundary(child: _pages[i])) : FadeTransition(opacity: kAlwaysCompleteAnimation, child: RepaintBoundary(child: _pages[i])),
              ),
            ),
      ]);
}

class _TabBar extends StatelessWidget {
  const _TabBar(this.onTap);
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.search_rounded, Icons.saved_search_rounded, 'Explore'),
    (Icons.add_home_outlined, Icons.add_home_rounded, 'Post'),
    (Icons.favorite_border_rounded, Icons.favorite_rounded, 'Saved'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Account'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.store;
    return Material(
      color: c.bg,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 58,
            child: Row(children: [
              for (final (i, t) in _items.indexed)
                Expanded(
                  child: Semantics(
                    selected: s.tab == i,
                    button: true,
                    child: InkResponse(
                      onTap: () => onTap(i),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Stack(clipBehavior: Clip.none, children: [
                          Icon(s.tab == i ? t.$2 : t.$1, size: 22, color: s.tab == i ? c.ink : c.sub),
                          if (i == 3 && s.savedLive.isNotEmpty) Positioned(right: -9, top: -5, child: CountDot(s.savedLive.length)),
                        ]),
                        const SizedBox(height: 3),
                        Text(t.$3, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 11, fontWeight: s.tab == i ? FontWeight.w700 : FontWeight.w500, color: s.tab == i ? c.ink : c.sub)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Top bar of every tab: name in the middle, two buttons on each side.
class TopBar extends StatelessWidget {
  const TopBar({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.store;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
      child: Row(children: [
        const ModeBtn(),
        IconBtn(Icons.search_rounded, 'Search', () => s.explore(search: true)),
        const Expanded(child: FittedBox(fit: BoxFit.scaleDown, child: T('Hyderabadi Rentals', size: 19, w: FontWeight.w700))),
        IconBtn(Icons.map_outlined, 'Map', () => go(context, const MapPage())),
        const Bell(),
      ]),
    );
  }
}
