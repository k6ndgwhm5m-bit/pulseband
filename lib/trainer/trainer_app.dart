// The buddy-only trainer app: no band, no account, no database. It shares the
// buddy's screens with Pip and is built from trainer/ as an app of its own.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../coach/coach_config.dart';
import '../l10n/app_localizations.dart';
import '../state/locale_controller.dart';
import '../state/prefs.dart';
import '../theme/theme_controller.dart';
import '../theme/theme_switcher.dart';
import '../ui2/ui2.dart';
import 'trainer_home.dart';
import 'trainer_mode.dart';

/// A phone service that never answers must not keep the app from opening.
const _limit = Duration(seconds: 6);

Future<T> _orElse<T>(Future<T> Function() load, T Function() fallback) async {
  try {
    return await load().timeout(_limit);
  } catch (e) {
    debugPrint('[trainer] start-up step failed, using the default: $e');
    return fallback();
  }
}

Future<void> runTrainer() async {
  WidgetsFlutterBinding.ensureInitialized();
  trainerApp = true;
  await _orElse<void>(Prefs.ensureLoaded, () {});
  final (theme, locale) = await (
    _orElse(
        ThemeController.bootstrap,
        () => ThemeController.seed(AppThemeChoice.system,
            WidgetsBinding.instance.platformDispatcher.platformBrightness)),
    _orElse(LocaleController.bootstrap, () => LocaleController.seed(null)),
  ).wait;
  final config = CoachConfig();
  // Not waited for: it reads the phone's key store, which can be slow.
  unawaited(config
      .load()
      .timeout(const Duration(seconds: 15))
      .catchError((Object e) => debugPrint('[trainer] key not read: $e')));
  runApp(MultiProvider(providers: [
    ChangeNotifierProvider<ThemeController>.value(value: theme),
    ChangeNotifierProvider<LocaleController>.value(value: locale),
    ChangeNotifierProvider<CoachConfig>.value(value: config),
  ], child: const TrainerApp()));
}

class TrainerApp extends StatelessWidget {
  const TrainerApp({super.key});

  @override
  Widget build(BuildContext c) {
    final locale = c.watch<LocaleController>()..useForPresentation();
    return MaterialApp(
      title: 'Pip Trainer',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: c.watch<ThemeController>().materialThemeMode,
      locale: locale.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      // English, not the alphabetically first language, when none matches.
      localeListResolutionCallback: (wanted, supported) {
        for (final w in wanted ?? const <Locale>[]) {
          for (final s in supported) {
            if (s.languageCode == w.languageCode) return s;
          }
        }
        return const Locale('en');
      },
      builder: (c, child) =>
          ThemeSwitchOverlay(key: themeSwitchKey, child: child!),
      home: const TrainerGate(),
    );
  }
}
