import 'package:flutter/material.dart';
import 'package:openstrap_edge/l10n/app_localizations.dart';
import 'package:openstrap_edge/ui2/app_shell.dart';
import 'package:openstrap_edge/ui2/theme.dart';

void main() => runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AppShell(
        waiting: const {ShellDomain.activity: '1 to review'},
        builder: (c, d) => ListView(
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, 64 + MediaQuery.paddingOf(c).bottom),
          children: [
            for (var i = 0; i < 20; i++)
              Container(
                height: 90,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                    color: Colors.primaries[i % Colors.primaries.length],
                    borderRadius: BorderRadius.circular(20)),
                alignment: Alignment.center,
                child: Text('Sample $i'),
              ),
          ],
        ),
      ),
    ));
