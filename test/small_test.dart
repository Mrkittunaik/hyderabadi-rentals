import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(loadFonts);
  testWidgets('every page fits: small', (t) => visitAll(t, 'small', size: const Size(320, 568), text: 1.3, dark: false), timeout: const Timeout(Duration(minutes: 4)));
}
