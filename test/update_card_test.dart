import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/models/app_status.dart';
import 'package:openstrap_edge/sync/update_service.dart';
import 'package:openstrap_edge/ui2/update_card.dart';

const _ipa = 'https://example.com/releases/a b/Pab.ipa?x=1&y=2';

/// Stands in `opened` for the data copy, so the order of the two is checked.
final _copy = Uri.parse('test:copy');

Map<String, Object?> _source({Object? build = '96', String url = _ipa}) => {
      'apps': [
        {
          'versions': [
            {'version': '0.18.0', 'buildVersion': build, 'downloadURL': url},
            {'version': '0.17.5', 'buildVersion': '95', 'downloadURL': url},
          ],
        },
      ],
    };

Future<void> _pump(WidgetTester t, UpdateInfo? update, List<Uri> opened,
        {required bool opens, bool copies = true, bool? installed}) =>
    t.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: UpdateCard(
          update: update,
          canOpen: (_) async => installed ?? opens,
          saveCopy: () async {
            opened.add(_copy);
            return copies;
          },
          open: (u) async {
            opened.add(u);
            return opens;
          },
        ),
      ),
    ));

void main() {
  test('the newest version in the source is the one offered', () {
    final u = UpdateInfo.fromSource(_source())!;
    expect((u.latestBuild, u.version, u.downloadUrl),
        (96, '0.18.0', Uri.parse(_ipa).toString()));
  });

  test('a source with no usable build or file offers nothing', () {
    for (final bad in <Object?>[
      null,
      [],
      {},
      {'apps': []},
      {'apps': [{'versions': []}]},
      _source(build: 'x'),
      _source(url: 'http://example.com/Pab.ipa'),
      _source(url: 'sidestore://install'),
    ]) {
      expect(UpdateInfo.fromSource(bad), isNull, reason: '$bad');
    }
  });

  test('the published source parses', () {
    final json = jsonDecode(File('updates/source.json').readAsStringSync());
    expect(UpdateInfo.fromSource(json), isNotNull);
  });

  test('the install link carries the whole file address', () {
    final link = sideStoreInstallLink(_ipa);
    expect('$link', startsWith('sidestore://install?url=https%3A%2F%2F'));
    expect(link.queryParameters, {'url': _ipa});
  });

  testWidgets('no newer version, no card', (t) async {
    await _pump(t, null, [], opens: true);
    expect(find.text('Update'), findsNothing);
  });

  testWidgets('one tap saves a copy, then hands the file to SideStore', (t) async {
    final opened = <Uri>[];
    final u = UpdateInfo.fromSource(_source())!;
    await _pump(t, u, opened, opens: true);
    expect(find.text('Version 0.18.0 is ready'), findsOneWidget);
    await t.tap(find.text('Update'));
    await t.pumpAndSettle();
    expect(opened, [_copy, sideStoreInstallLink(u.downloadUrl!)]);
    expect(find.text('Set up updates once'), findsNothing);
  });

  testWidgets('no copy, no update; the next tap can still do it', (t) async {
    final opened = <Uri>[];
    await _pump(t, UpdateInfo.fromSource(_source()), opened,
        opens: true, copies: false);
    await t.tap(find.text('Update'));
    await t.pumpAndSettle();
    expect(opened, [_copy]);
    expect(find.textContaining('Not updated'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
  });

  testWidgets('without SideStore it explains the one-time setup', (t) async {
    final opened = <Uri>[];
    await _pump(t, UpdateInfo.fromSource(_source()), opened, opens: false);
    await t.tap(find.text('Update'));
    await t.pumpAndSettle();
    expect(find.text('Set up updates once'), findsOneWidget);
    await t.tap(find.text('Show me how'));
    await t.pumpAndSettle();
    expect(opened.last, Uri.parse(kUpdateGuideUrl));
  });
}
