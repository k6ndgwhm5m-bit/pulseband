// "Update ready": Home's card when a newer version is published. One tap hands
// the file to SideStore, which installs it over this app, so its data stays.
// An iPhone app cannot install an update by itself, so without SideStore the
// card explains the one-time setup instead.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/app_status.dart';
import '../state/app_state.dart';
import '../sync/update_service.dart';
import 'ui2.dart';

const kUpdateGuideUrl =
    'https://github.com/k6ndgwhm5m-bit/pulseband/blob/main/INSTALL.md#updates-with-one-tap';

Future<bool> _open(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> _canOpen(Uri uri) async {
  try {
    return await canLaunchUrl(uri);
  } catch (_) {
    return false;
  }
}

class UpdateCard extends StatefulWidget {
  /// All of these are for tests; the app reads AppState and opens links.
  const UpdateCard(
      {super.key,
      this.update,
      this.open = _open,
      this.canOpen = _canOpen,
      this.saveCopy});
  final UpdateInfo? update;
  final Future<bool> Function(Uri) open, canOpen;

  /// Saves a full copy of the data; true only when a file was written.
  final Future<bool> Function()? saveCopy;

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  bool _busy = false, _copyFailed = false;

  Future<bool> _saveCopy() async {
    try {
      final save = widget.saveCopy;
      if (save != null) return await save();
      return (await context.read<AppState>().runBackupNow()).succeeded;
    } catch (_) {
      return false;
    }
  }

  /// The copy comes first, and no copy means no update: the install replaces
  /// the app, and the data must be recoverable whatever happens to it.
  Future<void> _update(String url) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _copyFailed = false;
    });
    try {
      final link = sideStoreInstallLink(url);
      if (!await widget.canOpen(link)) {
        if (mounted) unawaited(_showSetup(context, widget.open));
        return;
      }
      if (!await _saveCopy()) {
        _copyFailed = true;
        return;
      }
      if (!await widget.open(link) && mounted) {
        unawaited(_showSetup(context, widget.open));
      }
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext c) {
    var u = widget.update;
    try {
      u ??= c.select<AppState, UpdateInfo?>((a) => a.installableUpdate);
    } catch (_) {
      // No AppState above us: nothing to offer.
    }
    final url = u?.downloadUrl;
    if (u == null || url == null) return const SizedBox.shrink();
    final l = AppLocalizations.of(c);
    return Padding(
      padding: const EdgeInsets.only(bottom: S.x3),
      child: StatusCard(
        l?.updateReadyTitle(u.version) ?? 'Version ${u.version} is ready',
        _busy
            ? (l?.updateSavingCopy ?? 'Saving a copy of your data first…')
            : _copyFailed
                ? (l?.updateCopyFailed ??
                    'Not updated: a copy of your data could not be saved. '
                        'Free up some space and try again.')
                : (l?.updateReadyBody ??
                    'Your data stays. A copy is saved in Files first.'),
        fix: _busy ? '' : (l?.updateReadyAction ?? 'Update'),
        icon: LucideIcons.download,
        onFix: _busy ? null : () => _update(url),
      ),
    );
  }
}

Future<void> _showSetup(
        BuildContext context, Future<bool> Function(Uri) open) =>
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: sheetMotion(context),
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: P.of(context).card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(R.xxl)),
      ),
      builder: (s) {
        final p = P.of(s);
        final l = AppLocalizations.of(s);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(S.x5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l?.updateSetupTitle ?? 'Set up updates once',
                    style: F.head.copyWith(color: p.ink)),
                const SizedBox(height: S.x3),
                Text(
                    l?.updateSetupBody ??
                        'iPhone needs a free helper app, SideStore, to install '
                            'updates. You set it up once with a computer. Keep '
                            'this app installed, so your data stays.',
                    style: F.body.copyWith(color: p.ink2, height: 1.4)),
                const SizedBox(height: S.x5),
                BigButton(
                  l?.updateSetupAction ?? 'Show me how',
                  onTap: () {
                    Navigator.of(s).pop();
                    open(Uri.parse(kUpdateGuideUrl));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
