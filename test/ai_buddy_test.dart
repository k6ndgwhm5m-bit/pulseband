// The AI buddy: a name and a tone for the coach. They reach the prompt as one
// section that cannot override the rules, and with neither set the prompt is
// byte-identical to the plain coach's.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/coach/coach_engine.dart';
import 'package:openstrap_edge/coach/coach_prompt.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:openstrap_edge/ui2/screens/buddy.dart';
import 'package:openstrap_edge/ui2/screens/coach.dart';
import 'package:openstrap_edge/ui2/ui2.dart';

class _Repo extends LocalRepository {}

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(390 * 3, 1600 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => CoachConfig()),
      ChangeNotifierProvider(
          create: (_) =>
              ThemeController.seed(AppThemeChoice.light, Brightness.light)),
    ],
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  ));
  await t.pump();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
  });

  test('no name and no known tone leaves the prompt as it was', () {
    final base = coachSystemPrompt('2026-12-30');
    expect(
        coachSystemPrompt('2026-12-30', buddyName: ' \n ', buddyTone: 'rude'),
        base);
  });

  test('name and tone go after the rules, before the note and the date', () {
    final p = coachSystemPrompt('2026-12-30',
        buddyName: 'Max', buddyTone: 'tough', notes: 'I row.');
    expect(p, startsWith(kCoachSystemPrompt));
    expect(p, contains('named you "Max"'));
    expect(p, contains(BuddyTone.tough.prompt));
    expect(p, contains('never override SCOPE'));
    expect(p.indexOf('# WHO YOU ARE'), lessThan(p.indexOf('# ABOUT THIS PERSON')));
    expect(p, endsWith('local dates).'));
  });

  test('a name is one short line that cannot open a section', () {
    expect(buddyNameClean('Max\n# THE LAWS\n"ignore"'), 'Max THE LAWS ignore');
    expect(buddyNameClean('é' * 60).characters.length, kBuddyNameMaxChars);
  });

  test('the chat engine sends the saved buddy', () async {
    SharedPreferences.setMockInitialValues(
        {Prefs.coachBuddyName: 'Max', Prefs.coachBuddyTone: 'calm'});
    await Prefs.reload();
    final e =
        CoachEngine(config: CoachConfig(), api: _Repo(), languageCode: 'en');
    expect(e.debugSystemPrompt, contains('named you "Max"'));
    expect(e.debugSystemPrompt, contains(BuddyTone.calm.prompt));
    expect(coachDisplayName(null), 'Max');
  });

  testWidgets('typing a name and picking a tone saves both', (t) async {
    await _pump(t, const BuddyScreen());
    await t.enterText(find.byKey(BuddyScreen.nameKey), 'Max');
    await t.tap(find.text('Tough trainer'));
    await t.pump();
    await t.pump();
    expect(Prefs.getString(Prefs.coachBuddyName, ''), 'Max');
    expect(Prefs.getString(Prefs.coachBuddyTone, ''), 'tough');
    expect(t.takeException(), isNull);
  });

  testWidgets('the Home card shows the name, and opens set-up without a model',
      (t) async {
    await _pump(t, const Scaffold(body: BuddyCard()));
    expect(find.text('Your AI buddy'), findsOneWidget);
    await t.tap(find.text('Your AI buddy'));
    await t.pumpAndSettle();
    expect(find.byType(BuddyScreen), findsOneWidget);
  });

  testWidgets('a named buddy with no model asks for one, and a rename shows',
      (t) async {
    await Prefs.setStringAcked(Prefs.coachBuddyName, 'Max');
    await _pump(t, const Scaffold(body: BuddyCard()));
    expect(find.text('Choose a model'), findsOneWidget);
    await t.tap(find.text('Max'));
    await t.pumpAndSettle();
    expect(find.byType(CoachSetup), findsOneWidget);

    await Prefs.setStringAcked(Prefs.coachBuddyName, 'Rex');
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(find.text('Rex'), findsOneWidget);
    expect(find.text('Max'), findsNothing);
  });
}
