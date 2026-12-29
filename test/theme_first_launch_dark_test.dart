import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (stored, want) in [
    (null, AppThemeChoice.dark),
    ('system', AppThemeChoice.system),
    ('light', AppThemeChoice.light),
    ('dark', AppThemeChoice.dark),
  ]) {
    test('stored theme $stored opens as ${want.name}', () async {
      SharedPreferences.setMockInitialValues(
          {'theme_choice': ?stored});
      expect((await ThemeController.bootstrap()).choice, want);
    });
  }
}
