import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(loadFonts);
  testWidgets('every page fits: dark', (t) => visitAll(t, 'dark', size: const Size(432, 930), text: 1, dark: true), timeout: const Timeout(Duration(minutes: 4)));
}
