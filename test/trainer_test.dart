// The buddy-only trainer app: what it tells the model, the chat it keeps, the
// guided workout, and its pages.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/coach/coach_name.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/state/prefs.dart';
import 'package:openstrap_edge/theme/theme_controller.dart';
import 'package:openstrap_edge/trainer/trainer_chat.dart';
import 'package:openstrap_edge/trainer/trainer_home.dart';
import 'package:openstrap_edge/trainer/trainer_mode.dart';
import 'package:openstrap_edge/trainer/trainer_prompt.dart';
import 'package:openstrap_edge/trainer/trainer_workout.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:openstrap_edge/voice/buddy_voice.dart';

Finder _press(String label) =>
    find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == label);

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider(
          create: (_) =>
              ThemeController.seed(AppThemeChoice.light, Brightness.light)),
      ChangeNotifierProvider(create: (_) => CoachConfig()),
    ],
    child: MaterialApp(
      theme: buildTheme(Brightness.light),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: home,
    ),
  ));
  await t.pump();
  await t.pump();
}

Future<void> _seconds(WidgetTester t, int n) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(seconds: 1));
  }
}

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    await Prefs.reload();
    trainerApp = true;
    BuddyVoice.debugSupported = false;
  });
  tearDown(() {
    trainerApp = false;
    BuddyVoice.debugSupported = null;
  });

  group('what the model is told', () {
    test('it has no body data, and the note is only context', () {
      final s = trainerSystemPrompt(name: 'Max', notes: 'Bad left knee');
      expect(s, contains('no body data'));
      expect(s, contains('Max'));
      expect(s, contains('Bad left knee'));
      expect(s.indexOf('# SAFETY'), lessThan(s.indexOf('Bad left knee')));
    });

    test('no empty headings without a name or a note', () {
      final s = trainerSystemPrompt();
      expect(s, isNot(contains('# WHO YOU ARE')));
      expect(s, isNot(contains('# ABOUT THIS PERSON')));
    });
  });

  group('the chat on the phone', () {
    test('keeps the newest lines and survives a damaged value', () {
      TrainerChatStore.save([
        for (var i = 0; i < 100; i++) (mine: i.isEven, text: '$i'),
      ]);
      final kept = TrainerChatStore.load();
      expect(kept, hasLength(TrainerChatStore.keep));
      expect(kept.last.text, '99');
      Prefs.setString(TrainerChatStore.prefsChat, 'not json');
      expect(TrainerChatStore.load(), isEmpty);
    });

    test('sends the newest lines, starting with the person', () {
      final m = TrainerChatStore.messages('rules', [
        for (var i = 0; i < 41; i++) (mine: i.isEven, text: '$i'),
      ]);
      expect(m.first, {'role': 'system', 'content': 'rules'});
      expect(m[1]['role'], 'user');
      expect(m.last, {'role': 'user', 'content': '40'});
      expect(m.length, lessThanOrEqualTo(TrainerChatStore.send + 1));
    });
  });

  test('a workout rests between moves and not after the last', () {
    for (final rounds in [1, 2, 3]) {
      final s = workoutSteps(rounds);
      expect(s.first.kind, StepKind.ready);
      expect(s.last.kind, StepKind.work);
      expect(s.where((x) => x.kind == StepKind.work),
          hasLength(rounds * kWorkoutMoves.length));
      for (var i = 1; i < s.length - 1; i++) {
        if (s[i].kind == StepKind.rest) expect(s[i].move, s[i + 1].move);
      }
    }
    expect(workoutMinutes(1), lessThan(workoutMinutes(3)));
  });

  test('its texts never speak of a band or health records', () {
    final l = lookupAppLocalizations(const Locale('en'));
    Prefs.setString(Prefs.coachBuddyName, 'Max');
    for (final f in [
      coachNotesHelpText,
      coachLocalNoteText,
      coachCloudNoteText
    ]) {
      expect(f(l).toLowerCase(), isNot(matches('band|health|recorded|metric')));
      expect(f(null), f(l));
    }
    trainerApp = false;
    expect(coachCloudNoteText(l), isNot(l.trainerCloudNote));
  });

  testWidgets('first start: a body and a name, then his page', (t) async {
    await _pump(t, const TrainerGate());
    expect(find.byType(TrainerStart), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Max');
    // On the drawing itself, which must not swallow the tap.
    await t.ensureVisible(_press('Female'));
    await t.tap(_press('Female'));
    await t.pump();
    await t.ensureVisible(find.text('Continue'));
    await t.pump();
    await t.tap(find.text('Continue'));
    await t.pump();
    await t.pump();
    expect(find.byType(TrainerHome), findsOneWidget);
    expect(find.text('Max'), findsOneWidget);
    expect(Prefs.getString(Prefs.muscleBody, ''), 'female');
    expect(t.takeException(), isNull);
  });

  testWidgets('a question is answered and kept', (t) async {
    List<Map<String, dynamic>>? sent;
    await _pump(
        t,
        TrainerChatScreen(reply: (_, m) async {
          sent = m;
          return 'Start with squats.';
        }));
    await t.enterText(find.byType(TextField), 'Where do I start?');
    await t.pump();
    await t.tap(_press('Send'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Start with squats.', findRichText: true),
        findsWidgets);
    expect(sent!.last, {'role': 'user', 'content': 'Where do I start?'});
    expect(TrainerChatStore.load().map((x) => x.text),
        ['Where do I start?', 'Start with squats.']);
  });

  testWidgets('a failed question can be tried again', (t) async {
    var calls = 0;
    await _pump(
        t,
        TrainerChatScreen(reply: (_, m) async {
          if (++calls == 1) throw const SocketException('offline');
          return 'Here again.';
        }));
    await t.enterText(find.byType(TextField), 'Hello');
    await t.pump();
    await t.tap(_press('Send'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('No answer came back. Try again.'), findsOneWidget);
    await t.ensureVisible(find.text('Try again'));
    await t.tap(find.text('Try again'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(calls, 2);
    // Asked again, not written twice.
    expect(TrainerChatStore.load().map((x) => x.text), ['Hello', 'Here again.']);
  });

  testWidgets('the workout runs, waits and ends', (t) async {
    await _pump(t, const TrainerWorkoutScreen());
    await t.ensureVisible(find.text('Start'));
    await t.tap(find.text('Start'));
    await t.pump();
    expect(find.text('5'), findsOneWidget);
    await _seconds(t, 5);
    expect(find.text('30'), findsOneWidget);
    await t.ensureVisible(find.text('Pause'));
    await t.tap(find.text('Pause'));
    await _seconds(t, 3);
    expect(find.text('30'), findsOneWidget);
    // Skipping while it waits stays waiting.
    await t.tap(find.text('Skip'));
    await _seconds(t, 2);
    expect(find.text('15'), findsOneWidget);
    await t.tap(find.text('Resume'));
    await _seconds(t, 1);
    expect(find.text('14'), findsOneWidget);
    for (var i = 2; i < workoutSteps(2).length; i++) {
      await t.tap(find.text('Skip'));
      await t.pump();
    }
    expect(find.text('Well done!'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
