class AppVersion {
  static const String currentVersion = '2.6.0';
  static const String buildNumber = '2026.2.60-PRO';
  static const String standardCompliance = 'ISO 55000 / IEC 60034 / IEEE 43';

  // GitHub Releases configuration for over-the-air updates
  static const String githubOwner = 'aswathcp';
  static const String githubRepo = 'assetpulse-pro';
  static const String githubRepoUrl = 'https://github.com/$githubOwner/$githubRepo';
  static const String releasesPageUrl = '$githubRepoUrl/releases';
  static const String latestReleasePageUrl = '$githubRepoUrl/releases/latest';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';

  /// Compare two semantic version strings (e.g. '2.6.0' and '2.5.3').
  /// Returns:
  ///   `1`  if [a] > [b]
  ///   `0`  if [a] == [b]
  ///  `-1`  if [a] < [b]
  static int compareVersions(String a, String b) {
    try {
      final aParts = _parseVersion(a);
      final bParts = _parseVersion(b);

      for (int i = 0; i < 3; i++) {
        if (aParts[i] > bParts[i]) return 1;
        if (aParts[i] < bParts[i]) return -1;
      }
      return 0;
    } catch (_) {
      return a.trim().compareTo(b.trim());
    }
  }

  /// Returns true if [installedVersion] is greater than or equal to [minRequiredVersion].
  static bool isVersionSupported(String installedVersion, String minRequiredVersion) {
    return compareVersions(installedVersion, minRequiredVersion) >= 0;
  }

  /// Returns true if [candidateVersion] is strictly newer than [currentVersion].
  static bool isNewerVersion(String candidateVersion, [String? installed]) {
    return compareVersions(candidateVersion, installed ?? currentVersion) > 0;
  }

  /// Normalizes a tag like `v2.6.0+2` to `2.6.0`.
  static String normalizeVersion(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    if (cleaned.contains('+')) {
      cleaned = cleaned.split('+').first;
    }
    if (cleaned.contains('-')) {
      cleaned = cleaned.split('-').first;
    }
    return cleaned.trim();
  }

  static List<int> _parseVersion(String v) {
    final cleaned = normalizeVersion(v);
    final segments = cleaned.split('.');
    final major = segments.isNotEmpty ? int.tryParse(segments[0]) ?? 0 : 0;
    final minor = segments.length > 1 ? int.tryParse(segments[1]) ?? 0 : 0;
    final patch = segments.length > 2 ? int.tryParse(segments[2]) ?? 0 : 0;
    return [major, minor, patch];
  }
}
