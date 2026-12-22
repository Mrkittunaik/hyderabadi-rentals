import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  setUpAll(loadFonts);
  testWidgets('every page fits: phone', (t) => visitAll(t, 'phone', size: const Size(392, 850), text: 1, dark: false), timeout: const Timeout(Duration(minutes: 4)));
}
