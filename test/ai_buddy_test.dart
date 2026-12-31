// The AI buddy: a name and a tone for the coach. They reach the prompt as one
// section that cannot override the rules, and with neither set the prompt is
// byte-identical to the plain coach's.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/coach/coach_engine.dart';
import 'package:openstrap_edge/coach/coach_name.dart';
import 'package:openstrap_edge/coach/coach_prompt.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:openstrap_edge/ui2/screens/buddy.dart';
import 'package:openstrap_edge/ui2/screens/buddy_mascot.dart';
import 'package:openstrap_edge/ui2/screens/buddy_play.dart';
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

  test('the name replaces Coach in every text, and only once there is one',
      () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final texts = <String Function(AppLocalizations?)>[
        coachDisplayName, coachAskText, coachAskFieldText, coachSetUpText,
        coachNotSetUpText, coachNoDataText, coachNotesText, coachNotesHelpText,
        coachEcgText, coachContextText, coachWeatherText, coachCalendarText,
        coachLocalNoteText, coachCloudNoteText,
      ];
      await Prefs.setStringAcked(Prefs.coachBuddyName, '');
      expect(coachDisplayName(l), l.coachNavTitle);
      expect(coachAskText(l), l.homeAskCoach);
      await Prefs.setStringAcked(Prefs.coachBuddyName, 'Jarvis');
      for (final text in texts) {
        expect(text(l), contains('Jarvis'), reason: '$locale');
      }
      if (locale.languageCode == 'en') {
        for (final text in texts) {
          expect(text(l).toLowerCase(), isNot(contains('coach')));
        }
      }
    }
  });

  testWidgets('a rename reaches the coach button already on screen',
      (t) async {
    await _pump(t, const Scaffold(body: Center(child: CoachButton())));
    expect(find.bySemanticsLabel(RegExp('Jarvis')), findsNothing);
    await t.runAsync(
        () => Prefs.setStringAcked(Prefs.coachBuddyName, 'Jarvis'));
    coachNameChanged.value++;
    await t.pump();
    expect(find.bySemanticsLabel(RegExp('Jarvis')), findsWidgets);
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

  testWidgets('the small buddy opens a page with everything to do with him',
      (t) async {
    await _pump(
        t, const Scaffold(body: Center(child: BuddyCompanion())));
    await t.tap(find.byType(BuddyCompanion));
    await t.pumpAndSettle();
    expect(find.byType(BuddyHub), findsOneWidget);
    for (final way in [
      'Chat',
      'Poses',
      'Play',
      'Muscles',
      'Name and personality'
    ]) {
      expect(find.text(way), findsOneWidget, reason: way);
    }
    await t.tap(find.text('Play'));
    await t.pumpAndSettle();
    expect(find.byType(BuddyPlayScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('held, the small buddy wakes up and stays on the page',
      (t) async {
    await _pump(
        t, const Scaffold(body: Center(child: BuddyCompanion())));
    final s = t.state<BuddyMascotState>(find.byType(BuddyMascot));
    await t.pumpAndSettle();
    expect(s.life.asleep, isTrue);
    await t.longPress(find.byType(BuddyCompanion));
    await t.pump();
    expect(s.life.asleep, isFalse);
    expect(s.life.move, BuddyMove.jump);
    expect(find.byType(BuddyHub), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('chatting with a buddy that has no name opens set-up first',
      (t) async {
    await _pump(t, const BuddyHub());
    expect(find.text('Your AI buddy'), findsOneWidget);
    await t.tap(find.text('Chat'));
    await t.pumpAndSettle();
    expect(find.byType(BuddyScreen), findsOneWidget);
  });

  testWidgets('a named buddy with no model asks for one, and a rename shows',
      (t) async {
    await Prefs.setStringAcked(Prefs.coachBuddyName, 'Max');
    await _pump(t, const BuddyHub());
    expect(find.text('Max'), findsOneWidget);
    expect(find.text('Choose a model'), findsOneWidget);
    await t.tap(find.text('Chat'));
    await t.pumpAndSettle();
    expect(find.byType(CoachSetup), findsOneWidget);

    await Prefs.setStringAcked(Prefs.coachBuddyName, 'Rex');
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(find.text('Rex'), findsOneWidget);
    expect(find.text('Max'), findsNothing);
  });
}
