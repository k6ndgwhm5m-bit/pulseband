// AppStatus — the payload of GET /app/status: an optional OTA update pointer.
// Parsed defensively; any missing field collapses to null so a partial/blank config never crashes.

class UpdateInfo {
  final int latestBuild;       // monotonic build number; compared to ours
  final int minBuild;          // clients below this MUST update

  /// From an update source only: what to call it, and the file to install.
  final String version;
  final String? downloadUrl;

  const UpdateInfo({
    required this.latestBuild,
    this.minBuild = 0,
    this.version = '',
    this.downloadUrl,
  });

  /// The newest version in an AltStore/SideStore source (updates/source.json,
  /// newest first), or null when it names no build or no https file.
  static UpdateInfo? fromSource(Object? json) {
    if (json is! Map) return null;
    final apps = json['apps'];
    final app = apps is List && apps.isNotEmpty ? apps.first : null;
    final versions = app is Map ? app['versions'] : null;
    final newest = versions is List && versions.isNotEmpty ? versions.first : null;
    if (newest is! Map) return null;
    final build = int.tryParse('${newest['buildVersion']}');
    final url = Uri.tryParse('${newest['downloadURL']}');
    if (build == null || url == null || !url.isScheme('https')) return null;
    return UpdateInfo(
      latestBuild: build,
      version: '${newest['version'] ?? ''}',
      downloadUrl: '$url',
    );
  }

  static UpdateInfo? fromJson(Map<String, dynamic>? j) {
    if (j == null) return null;
    final build = (j['latest_build'] as num?)?.toInt();
    if (build == null) return null; // no version published → no update info
    return UpdateInfo(
      latestBuild: build,
      minBuild: (j['min_build'] as num?)?.toInt() ?? 0,
    );
  }
}

class AppStatus {
  final UpdateInfo? update;
  const AppStatus({this.update});

  static AppStatus fromJson(Map<String, dynamic> j) => AppStatus(
        update: UpdateInfo.fromJson((j['update'] as Map?)?.cast<String, dynamic>()),
      );
}
