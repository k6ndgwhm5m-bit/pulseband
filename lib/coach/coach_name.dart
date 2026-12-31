// What the coach is called on screen.
//
// Once the person names their buddy, that name replaces "Coach" wherever the
// app names it. Without a name every text here is the ordinary coach wording.

import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show ValueNotifier;

import '../l10n/app_localizations.dart';
import '../state/prefs.dart';
import '../trainer/trainer_mode.dart';
import 'coach_prompt.dart' show buddyNameClean;

/// Goes up when the name is saved, so a page still open behind redraws.
final ValueNotifier<int> coachNameChanged = ValueNotifier<int>(0);

/// The buddy's name, or empty while it has none.
String savedBuddyName() =>
    buddyNameClean(Prefs.getString(Prefs.coachBuddyName, ''));

/// What the coach is called: the buddy's name once the person gave it one.
String coachDisplayName(AppLocalizations? l) =>
    _pick(l, (l) => l.coachNavTitle, (l, name) => name);

String coachAskText(AppLocalizations? l) =>
    _pick(l, (l) => l.homeAskCoach, (l, n) => l.coachNamedAsk(n));

String coachAskFieldText(AppLocalizations? l) =>
    _pick(l, (l) => l.coachAskLabel, (l, n) => l.coachNamedAsk(n));

String coachSetUpText(AppLocalizations? l) =>
    _pick(l, (l) => l.homeCoachSetUpChip, (l, n) => l.coachNamedSetUp(n));

String coachNotSetUpText(AppLocalizations? l) =>
    _pick(l, (l) => l.coachNotSetUpTitle, (l, n) => l.coachNamedNotSetUp(n));

String coachNoDataText(AppLocalizations? l) =>
    _pick(l, (l) => l.coachNoDataBody, (l, n) => l.coachNamedNoData(n));

String coachNotesText(AppLocalizations? l) =>
    _pick(l, (l) => l.coachNotesLabel, (l, n) => l.coachNamedNotes(n));

String coachNotesHelpText(AppLocalizations? l) => trainerApp
    ? _text(l).trainerNotesHelp
    : _pick(l, (l) => l.coachNotesHelp, (l, n) => l.coachNamedNotesHelp(n));

String coachEcgText(AppLocalizations? l) =>
    _pick(l, (l) => l.ecgAnalyzeSub, (l, n) => l.coachNamedEcg(n));

String coachContextText(AppLocalizations? l) => _pick(
    l, (l) => l.connectedAppsCoachContext, (l, n) => l.coachNamedContext(n));

String coachWeatherText(AppLocalizations? l) =>
    _pick(l, (l) => l.connectedAppsWeatherSub, (l, n) => l.coachNamedWeather(n));

String coachCalendarText(AppLocalizations? l) => _pick(
    l, (l) => l.connectedAppsCalendarSub, (l, n) => l.coachNamedCalendar(n));

String coachLocalNoteText(AppLocalizations? l) => trainerApp
    ? _text(l).trainerLocalNote
    : _pick(l, (l) => l.coachLocalDataNote, (l, n) => l.coachNamedLocalNote(n));

String coachCloudNoteText(AppLocalizations? l) => trainerApp
    ? _text(l).trainerCloudNote
    : _pick(l, (l) => l.coachCloudSentNote, (l, n) => l.coachNamedCloudNote(n));

AppLocalizations _text(AppLocalizations? l) =>
    l ?? lookupAppLocalizations(const Locale('en'));

String _pick(AppLocalizations? l, String Function(AppLocalizations) plain,
    String Function(AppLocalizations, String) named) {
  final t = _text(l);
  final name = savedBuddyName();
  return name.isEmpty ? plain(t) : named(t, name);
}
