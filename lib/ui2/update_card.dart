// "Update ready": Home's card when a newer version is published. One tap hands
// the file to SideStore, which installs it over this app, so its data stays.
// An iPhone app cannot install an update by itself, so without SideStore the
// card explains the one-time setup instead.

import 'package:flutter/material.dart';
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

class UpdateCard extends StatelessWidget {
  /// [update] and [open] are for tests; the app reads AppState and opens links.
  const UpdateCard({super.key, this.update, this.open = _open});
  final UpdateInfo? update;
  final Future<bool> Function(Uri) open;

  @override
  Widget build(BuildContext c) {
    var u = update;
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
        l?.updateReadyBody ??
            'It installs over this one, so your data stays.',
        fix: l?.updateReadyAction ?? 'Update',
        icon: LucideIcons.download,
        onFix: () async {
          final ok = await open(sideStoreInstallLink(url));
          if (!ok && c.mounted) await _showSetup(c, open);
        },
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
