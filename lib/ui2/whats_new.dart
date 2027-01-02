// A one-time "what's new" sheet, shown once after the app updates to a version
// that has notes. It is NOT shown on a fresh install — a brand-new user has no
// "what changed" — and never twice for the same version. Maintainers curate
// [kWhatsNew] per release; a version with no entry shows nothing (the seen
// marker still advances silently, so the sheet never nags).
//
// Requested by users who did not notice the app had updated and are not in the
// project Discord.

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../l10n/app_localizations.dart';
import '../state/prefs.dart';
import 'ui2.dart';

/// User-facing highlights per app version, keyed by `PackageInfo.version` (no
/// build suffix, e.g. '0.13.0'). Keep each list to three or four lines people
/// actually read, phrased as plain outcomes. Release notes stay in one
/// language on purpose — they change every release and are not worth a
/// translation round-trip.
///
/// MAINTAINERS: add the current release here when it ships. No entry = no sheet.
const Map<String, List<String>> kWhatsNew = {
  '0.19.1': [
    'The "Sync your device" card no longer appears over your day on Home. The line under the greeting still says how far your data goes.',
    'To sync again, pull Home down.',
  ],
  '0.19.0': [
    'The app is now called Pab.',
    'Syncing is now a small ring around your profile picture that fills up as it goes.',
  ],
  '0.18.0': [
    'Home now tells you when a new version is ready. Tap Update to install it. Your data stays, and a copy is saved first.',
    'It needs a one-time setup of SideStore with a computer. The card shows you how.',
  ],
  '0.17.5': [
    'Pairing has a new look: a picture of your band, rings while it searches, and a card when it is paired.',
    'Name your buddy and that name replaces Coach across the app.',
    'Step calibration is now on the Steps page. Walk 100 steps once and the count adjusts to your own walk.',
    'Your calibration now also applies to walks that start or stop in the middle of a minute.',
  ],
  '0.17.4': [
    'New name, new logo and a new look for your buddy: the app is now called Pip.',
    'All-day steps from the band are more accurate, also on a slow or patchy connection, and start again sooner after a weak one.',
    'The pose camera is steadier, counts quick reps, says the number aloud and tells you when to step back or turn.',
    'New game with the buddy: jump, squat and reach in front of the camera to move him.',
    'New Muscles page: tap a muscle on a male or female body to see what it does and exercises that train it.',
  ],
  '0.17.3': [
    'Live steps count evenly now, without stopping and jumping every minute.',
    'Short walks that used to be missed between two minutes are counted.',
    'Widgets stay on with today\'s numbers, even when there is no recent night of sleep.',
  ],
  '0.17.2': [
    'Live steps no longer lose what you walked when the band pauses, or get stuck.',
    'Steps from your iPhone keep updating while the live view is open.',
    'Widgets have a second way to get your numbers. Settings, Appearance, Widgets shows if it works.',
  ],
  '0.17.1': [
    'Steps now always have their place on Home, even before your first count of the day.',
    'Widgets show the same step count as Home when you leave the app.',
    'Settings, Appearance has a new Widgets line that tells you if something is stopping them.',
  ],
  '0.17.0': [
    'New body tests with your camera: balance, strength and flexibility. Find them under Health, Tools.',
    'Your buddy shows each test, talks you through it and remembers your results.',
    'The camera now draws lines over your body, so you can see what it sees.',
  ],
  '0.16.0': [
    'Your buddy now sits small at the side of every page. Tap to chat, talk, see poses or play.',
    'Hold your buddy and he reacts, even when he is asleep.',
    'Live steps and live heart rate are back near the top of Home.',
  ],
  '0.15.0': [
    'A calmer Home: your rings, your buddy and your steps. Tap Show more for the rest.',
    'Play ball with your buddy, or stroke it for hearts.',
    'Talk to your buddy out loud, and it answers in its own voice.',
    'Your buddy shows six exercise positions, and can check yours with the camera.',
  ],
  '0.14.0': [
    'One-time alarms, plus reminders for medication and habits.',
    'Optional app lock with Face ID, fingerprint or your passcode.',
    'Compare two days, or any two metrics, on Trends.',
    'Spoken workout cues, and Polar Loop support (experimental).',
  ],
  '0.13.0': [
    'Temperatures can read in °F — Settings → Units.',
    'Sleep-regularity no longer miscounts the hour around a daylight-saving change.',
    'Reliability fixes across sync and the day view.',
  ],
};

/// Which version's notes to show, or null for none. Pure, so the gate is
/// testable without a platform channel. [seen] is the last version the user
/// acknowledged (empty on a fresh install, and on an install that upgraded
/// into the release that added this), [current] the running version,
/// [haveNotes] whether [kWhatsNew] has an entry for [current], [existingInstall]
/// whether onboarding was already done before this launch. An empty [seen] on
/// an existing install is the upgrade into this feature, so it still shows.
String? whatsNewToShow({
  required String seen,
  required String current,
  required bool haveNotes,
  required bool existingInstall,
}) {
  if (seen == current) return null; // already acknowledged this version
  if (seen.isEmpty && !existingInstall) return null; // fresh install: no backlog
  if (!haveNotes) return null; // nothing written for this version
  return current;
}

/// Compare the running version to the last acknowledged one and, when this is
/// an update we have notes for, show the sheet. Records the running version as
/// seen either way, so the sheet is one-time and a notes-less bump is silent.
Future<void> maybeShowWhatsNew(BuildContext context,
    {required bool existingInstall}) async {
  final String current;
  try {
    current = (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    return; // can't tell the version → don't guess, don't record
  }
  // Shell gone while the version resolved: leave the marker alone so the sheet
  // can still show next launch.
  if (!context.mounted) return;
  final seen = Prefs.getString(Prefs.whatsNewSeenVersion, '');
  final show = whatsNewToShow(
    seen: seen,
    current: current,
    haveNotes: kWhatsNew.containsKey(current),
    existingInstall: existingInstall,
  );
  // Record BEFORE showing: if the sheet is dismissed by an unmount (a deep-link
  // navigation arriving in the same frame, say) it must not re-arm next launch.
  Prefs.setString(Prefs.whatsNewSeenVersion, current);
  if (show == null) return;
  final notes = kWhatsNew[show] ?? const <String>[];
  if (notes.isEmpty) return;
  await showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: sheetMotion(context),
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: P.of(context).card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(R.xxl)),
    ),
    builder: (s) => _WhatsNewSheet(version: show, notes: notes),
  );
}

class _WhatsNewSheet extends StatelessWidget {
  const _WhatsNewSheet({required this.version, required this.notes});
  final String version;
  final List<String> notes;

  @override
  Widget build(BuildContext s) {
    final p = P.of(s);
    final l = AppLocalizations.of(s);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(S.x5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l?.whatsNewTitle ?? "What's new",
                style: F.head.copyWith(color: p.ink)),
            const SizedBox(height: S.x1),
            Text('v$version', style: F.cap.copyWith(color: p.ink3)),
            const SizedBox(height: S.x4),
            // Scroll the notes, keep Done reachable: a long list, a short
            // display, or a large text scale must never push the button off the
            // bottom of the sheet.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final n in notes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: S.x3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 7, right: S.x3),
                              child: Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: p.on(C.domMind),
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(n,
                                  style: F.body
                                      .copyWith(color: p.ink2, height: 1.4)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: S.x4),
            BigButton(
              l?.actionDone ?? 'Done',
              color: C.domMind,
              onTap: () => Navigator.of(s).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
