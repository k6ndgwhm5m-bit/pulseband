// Report an issue: category, title, what happened, an optional screenshot and
// an optional database, packed into a ZIP for the share sheet. This build has
// no report server: nothing is uploaded.

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/export_retention.dart' show pruneSharedReports;
import '../../l10n/app_localizations.dart';
import '../../state/app_state.dart';
import '../../support/issue_report.dart';
import '../activity/share.dart' show shareOrigin;
import '../ui2.dart';
import 'profile.dart';

class ReportIssueScreen extends StatefulWidget {
  const ReportIssueScreen({
    super.key,
    this.initialCategory = ReportCategory.other,
  });

  final ReportCategory initialCategory;

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  late ReportCategory _category = widget.initialCategory;
  String? _shot;
  bool _db = false; // OFF by default: 2 weeks of the user's health record
  bool _full = false; // whole database, Share locally only; OFF by default
  bool _busy = false;
  String? _step; // what the tapped button says while it works
  bool _failed = false; // building or sharing the file failed

  @override
  void initState() {
    super.initState();
    for (final t in [_title, _body]) {
      t.addListener(() => setState(() {}));
    }
  }

  /// Typed or attached, and lost on leaving the page.
  bool get _dirty =>
      _title.text.trim().isNotEmpty ||
      _body.text.trim().isNotEmpty ||
      _shot != null;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  ReportDraft _draft() => ReportDraft(
        category: _category,
        title: _title.text.trim(),
        description: _body.text.trim(),
        screenshotPath: _shot,
        includeDatabase: _db,
        fullDatabase: _full,
      );

  String _stageText(AppLocalizations l, ReportStage s) => switch (s) {
        ReportStage.collecting => l.reportStageCollecting,
        ReportStage.logs => l.reportStageLogs,
        ReportStage.slice => l.reportStageSlice,
        ReportStage.database => l.reportStageDatabase,
        ReportStage.packing => l.reportStagePacking,
      };

  void _setStep(String s) {
    if (mounted) setState(() => _step = s);
  }

  Future<void> _save() async {
    final origin = shareOrigin(context);
    final l = _l(context);
    setState(() {
      _step = l.reportStageCollecting;
      _busy = true;
      _failed = false;
    });
    try {
      final r = await collectReport(context.read<AppState>(), _draft(),
          onStage: (st) => _setStep(_stageText(l, st)));
      await pruneSharedReports(r.zip.parent, current: r.zip);
      _setStep(l.reportStageSharing);
      await Share.shareXFiles([XFile(r.zip.path)],
          subject: 'Pulseband issue report', sharePositionOrigin: origin);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      // The zip is not deleted here: the share target can still be reading
      // it after the sheet returns. pruneSharedReports keeps the newest two,
      // and collectReport sweeps any older than ten minutes on the next run.
      if (mounted) {
        setState(() {
          _busy = false;
          _step = null;
        });
      }
    }
  }

  Future<void> _pickShot() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = picked?.files.single.path;
    if (path != null && mounted) setState(() => _shot = path);
  }

  static AppLocalizations _l(BuildContext c) =>
      AppLocalizations.of(c) ?? lookupAppLocalizations(const Locale('en'));

  Widget _field(BuildContext c, TextEditingController ctl, String label,
      String hint, {int lines = 1, int? max}) {
    final p = P.of(c);
    return Padding(
      padding: const EdgeInsets.only(bottom: S.x4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ExcludeSemantics(
            child: Text(label, style: F.over.copyWith(color: p.ink3))),
        Semantics(
          label: label,
          child: TextField(
          controller: ctl,
          minLines: lines,
          maxLines: lines == 1 ? 1 : null,
          maxLength: max,
          style: F.body.copyWith(color: p.ink),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: F.body.copyWith(color: p.ink3),
            isDense: true,
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(vertical: S.x3),
            enabledBorder:
                UnderlineInputBorder(borderSide: BorderSide(color: p.line)),
            focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: p.on(C.green))),
          ),
        )),
      ]),
    );
  }

  @override
  Widget build(BuildContext c) {
    final p = P.of(c);
    final l = _l(c);
    final draft = _draft();
    final names = {
      ReportCategory.sync: l.reportCategorySync,
      ReportCategory.sleep: l.reportCategorySleep,
      ReportCategory.recovery: l.reportCategoryRecovery,
      ReportCategory.workout: l.reportCategoryWorkout,
      ReportCategory.pairing: l.reportCategoryPairing,
      ReportCategory.other: l.reportCategoryOther,
    };
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirmDiscard(c, l.reportDiscardTitle) && c.mounted) {
          Navigator.of(c).pop();
        }
      },
      child: Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: S.x4),
            child: NavBar(l.reportNavTitle),
          ),
          Expanded(
            child: ListView(
              padding: underHomeBar(c, const EdgeInsets.fromLTRB(S.x4, 0, S.x4, S.x10)),
              children: [
                Text(l.reportCategoryGroup,
                    style: F.over.copyWith(color: p.ink3)),
                const SizedBox(height: S.x2),
                Wrap(spacing: S.x2, runSpacing: S.x2, children: [
                  for (final e in names.entries)
                    Pressable(
                      onTap: () => setState(() => _category = e.key),
                      semanticLabel: e.key == _category
                          ? '${e.value}${l.settingsSelectedSuffix}'
                          : e.value,
                      child: Pill(e.value,
                          e.key == _category ? C.green : C.n500,
                          icon: e.key == _category ? LucideIcons.check : null),
                    ),
                ]),
                const SizedBox(height: S.x5),
                _field(c, _title, l.reportTitleLabel, l.reportTitleHint,
                    max: 120),
                _field(c, _body, l.reportDescriptionLabel,
                    l.reportDescriptionHint,
                    lines: 4, max: 4000),
                settingsGroup(c, l.reportAttachGroup, [
                  SetRow(LucideIcons.image, C.blue,
                      _shot == null
                          ? l.reportScreenshotRow
                          : l.reportScreenshotRemove,
                      sub: _shot?.split(Platform.pathSeparator).last ?? '',
                      onTap: _busy
                          ? null
                          : _shot == null
                              ? _pickShot
                              : () => setState(() => _shot = null)),
                  SetRow(LucideIcons.database, C.red, l.reportDatabaseRow,
                      sub: _full
                          ? l.reportDatabaseCovered
                          : l.reportDatabaseWarning,
                      toggle: _db || _full,
                      chevron: false,
                      onTap: _busy || _full
                          ? null
                          : () => setState(() => _db = !_db)),
                  SetRow(LucideIcons.database, C.red, l.reportFullDatabaseRow,
                      sub: l.reportFullDatabaseWarning,
                      toggle: _full,
                      chevron: false,
                      onTap:
                          _busy ? null : () => setState(() => _full = !_full)),
                ]),
                const SizedBox(height: S.x5),
                settingsGroup(c, l.reportIncludedGroup, [
                  for (final path in reportPaths(
                      screenshotExt: draft.screenshotExt,
                      database: draft.includeDatabase,
                      fullDatabase: draft.fullDatabase))
                    SetRow(LucideIcons.fileText, C.n500,
                        describeReportFile(l, path),
                        sub: path, chevron: false),
                ]),
                const SizedBox(height: S.x2),
                Text(l.reportIncludedNote,
                    style: F.cap.copyWith(color: p.ink2, height: 1.5)),
                if (_failed) ...[
                  const SizedBox(height: S.x5),
                  StatusCard(l.reportSaveFailedTitle, l.reportSaveFailedBody,
                      icon: LucideIcons.triangleAlert,
                      fix: l.reportSaveRetry,
                      onFix: _busy ? null : _save),
                ],
                const SizedBox(height: S.x5),
                BigButton(
                    _step ?? l.reportSaveInstead,
                    icon: LucideIcons.share2,
                    busy: _step != null,
                    onTap: _busy ? null : _save),
              ],
            ),
          ),
        ]),
      ),
    ),
    );
  }
}
