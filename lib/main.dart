import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'phone.dart';
import 'photos.dart';
import 'screens/shell.dart';
import 'screens/update.dart';
import 'screens/welcome.dart';
import 'store.dart';
import 'ui.dart';
import 'updater.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // This start may be the first of a new version, so its file is no longer needed.
  Updater.one.clean();
  tidyPhotos();
  runApp(RentalsApp(store: AppStore(prefs: await SharedPreferences.getInstance(), phone: const Phone())));
}

class RentalsApp extends StatelessWidget {
  const RentalsApp({super.key, required this.store, this.home});
  final AppStore store;
  final Widget? home;

  @override
  Widget build(BuildContext context) => StoreScope(
        store: store,
        child: Builder(builder: (context) {
          final dark = context.store.dark;
          return MaterialApp(
            title: 'Hyderabadi Rentals',
            debugShowCheckedModeBanner: false,
            theme: appTheme(false),
            darkTheme: appTheme(true),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            // On tablets and computers the app keeps a phone-width column.
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: context.c.bg),
              child: ColoredBox(
                color: context.c.fill,
                child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: context.store.mustUpdate ? const MustUpdatePage() : child)),
              ),
            ),
            home: home ?? const Splash(),
          );
        }),
      );
}

/// Shows the tabs once logged in.
void enterApp(BuildContext context) => Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      PageRouteBuilder(pageBuilder: (_, _, _) => const Shell(), transitionDuration: const Duration(milliseconds: 400), transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child)),
      (_) => false,
    );
