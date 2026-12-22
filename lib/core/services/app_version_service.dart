import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_version.dart';

/// Represents a single downloadable binary attached to a GitHub Release.
class GitHubReleaseAsset {
  final String name;
  final String downloadUrl;
  final int sizeBytes;
  final String contentType;

  const GitHubReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
    required this.contentType,
  });

  factory GitHubReleaseAsset.fromJson(Map<String, dynamic> json) {
    return GitHubReleaseAsset(
      name: (json['name'] ?? '').toString(),
      downloadUrl: (json['browser_download_url'] ?? '').toString(),
      sizeBytes: (json['size'] is num) ? (json['size'] as num).toInt() : 0,
      contentType: (json['content_type'] ?? '').toString(),
    );
  }

  String get formattedSize {
    if (sizeBytes <= 0) return '';
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    final kb = sizeBytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }
}

/// Metadata parsed from the GitHub Releases API response.
class GitHubReleaseInfo {
  final String tagName;
  final String version;
  final String name;
  final String body;
  final String htmlUrl;
  final DateTime? publishedAt;
  final bool isPrerelease;
  final List<GitHubReleaseAsset> assets;

  const GitHubReleaseInfo({
    required this.tagName,
    required this.version,
    required this.name,
    required this.body,
    required this.htmlUrl,
    required this.publishedAt,
    required this.isPrerelease,
    required this.assets,
  });

  factory GitHubReleaseInfo.fromJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] ?? '').toString().trim();
    final rawAssets = (json['assets'] is List) ? json['assets'] as List : const [];
    final assets = rawAssets
        .whereType<Map<String, dynamic>>()
        .map(GitHubReleaseAsset.fromJson)
        .where((a) => a.downloadUrl.isNotEmpty)
        .toList();

    DateTime? published;
    final publishedRaw = json['published_at']?.toString();
    if (publishedRaw != null && publishedRaw.isNotEmpty) {
      published = DateTime.tryParse(publishedRaw);
    }

    return GitHubReleaseInfo(
      tagName: tag,
      version: AppVersion.normalizeVersion(tag),
      name: (json['name'] ?? tag).toString().trim(),
      body: (json['body'] ?? '').toString().trim(),
      htmlUrl: (json['html_url'] ?? AppVersion.latestReleasePageUrl).toString().trim(),
      publishedAt: published,
      isPrerelease: json['prerelease'] == true,
      assets: assets,
    );
  }

  /// Picks the best downloadable asset for the current running platform.
  /// On Android, pass [androidAbi] (e.g. `arm64-v8a`, `armeabi-v7a`, `x86_64`)
  /// to prefer a smaller split-per-ABI APK before falling back to a universal APK.
  GitHubReleaseAsset? selectAssetForCurrentPlatform({String? androidAbi}) {
    if (kIsWeb || assets.isEmpty) return null;

    if (Platform.isAndroid) {
      final preferred = <String>[
        if (androidAbi != null && androidAbi.isNotEmpty) androidAbi.toLowerCase(),
        'universal',
        'release',
        'android',
      ];
      return _findFirstByExtensions(['.apk'], preferredKeywords: preferred);
    }
    if (Platform.isWindows) {
      return _findFirstByExtensions(['.exe', '.msix', '.msi', '.zip'], preferredKeywords: ['windows', 'x64', 'win', 'setup', 'installer']);
    }
    if (Platform.isMacOS) {
      return _findFirstByExtensions(['.dmg', '.pkg', '.zip'], preferredKeywords: ['macos', 'mac', 'darwin', 'osx']);
    }
    if (Platform.isLinux) {
      return _findFirstByExtensions(['.appimage', '.deb', '.rpm', '.tar.gz', '.zip'], preferredKeywords: ['linux']);
    }
    if (Platform.isIOS) {
      return _findFirstByExtensions(['.ipa'], preferredKeywords: ['ios']);
    }
    return null;
  }

  GitHubReleaseAsset? _findFirstByExtensions(
    List<String> extensions, {
    List<String> preferredKeywords = const [],
  }) {
    for (final ext in extensions) {
      final matching = assets.where((a) => a.name.toLowerCase().endsWith(ext)).toList();
      if (matching.isEmpty) continue;
      if (matching.length == 1) return matching.first;

      for (final keyword in preferredKeywords) {
        final preferred = matching.where((a) => a.name.toLowerCase().contains(keyword)).toList();
        if (preferred.isNotEmpty) return preferred.first;
      }
      return matching.first;
    }
    return null;
  }
}

/// Combined result from Firestore version gating and GitHub Releases check.
class VersionCheckResult {
  final bool isSupported;
  final bool isUpdateAvailable;
  final String installedVersion;
  final String minRequiredVersion;
  final String latestVersion;
  final String message;
  final String releaseNotes;
  final String releaseUrl;
  final GitHubReleaseInfo? githubRelease;
  final GitHubReleaseAsset? recommendedAsset;
  final String? checkError;

  const VersionCheckResult({
    required this.isSupported,
    this.isUpdateAvailable = false,
    required this.installedVersion,
    required this.minRequiredVersion,
    String? latestVersion,
    required this.message,
    this.releaseNotes = '',
    this.releaseUrl = AppVersion.latestReleasePageUrl,
    this.githubRelease,
    this.recommendedAsset,
    this.checkError,
  }) : latestVersion = latestVersion ?? minRequiredVersion;

  bool get isForcedUpdate => !isSupported;
  bool get canDirectDownload =>
      !kIsWeb && !Platform.isIOS && recommendedAsset != null && recommendedAsset!.downloadUrl.isNotEmpty;
}

/// Outcome of an in-app update download/install attempt.
class UpdateInstallOutcome {
  final bool success;
  final bool openedExternally;
  final String message;
  final String? filePath;

  const UpdateInstallOutcome({
    required this.success,
    this.openedExternally = false,
    required this.message,
    this.filePath,
  });
}

class AppVersionService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const String _collection = 'system_settings';
  static const String _docId = 'app_version';
  static const String _dismissedVersionKey = 'dismissed_optional_update_version';

  static String get currentPlatformLabel {
    if (kIsWeb) return 'Web';
    if (Platform.isAndroid) return 'Android';
    if (Platform.isIOS) return 'iOS';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isLinux) return 'Linux';
    return 'Unknown';
  }

  /// Fetches the latest published release from GitHub Releases API.
  static Future<GitHubReleaseInfo?> fetchLatestGitHubRelease({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    try {
      final response = await http
          .get(
            Uri.parse(AppVersion.latestReleaseApiUrl),
            headers: const {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'AssetPulse-Pro/${AppVersion.currentVersion}',
            },
          )
          .timeout(timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final release = GitHubReleaseInfo.fromJson(decoded);
          if (release.version.isNotEmpty) return release;
        }
      } else {
        debugPrint('GitHub Release API returned HTTP ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('GitHub Release check warning: $e');
    }
    return null;
  }

  /// Checks both Firestore minimum supported version (force-update gate)
  /// and the latest GitHub Release (OTA update availability).
  static Future<VersionCheckResult> checkVersion({bool includeGitHub = true}) async {
    const installed = AppVersion.currentVersion;

    String minRequired = installed;
    String cloudLatest = installed;
    String customMessage = '';
    String? releaseUrlFromCloud;
    GitHubReleaseInfo? githubRelease;
    String? checkError;

    // Run Firestore check and GitHub Releases check concurrently.
    final results = await Future.wait<dynamic>([
      _fetchFirestoreVersionDoc().catchError((e) {
        debugPrint('Firestore app_version check warning: $e');
        return null;
      }),
      includeGitHub
          ? fetchLatestGitHubRelease().catchError((e) {
              checkError = e.toString();
              return null;
            })
          : Future<GitHubReleaseInfo?>.value(null),
    ]);

    final docData = results[0] as Map<String, dynamic>?;
    githubRelease = results[1] as GitHubReleaseInfo?;

    if (docData != null) {
      minRequired = (docData['min_supported_version'] ?? installed).toString().trim();
      cloudLatest = (docData['latest_version'] ?? minRequired).toString().trim();
      customMessage = (docData['force_update_message'] ?? '').toString().trim();
      final urlCandidate = docData['release_url']?.toString().trim();
      if (urlCandidate != null && urlCandidate.isNotEmpty) {
        releaseUrlFromCloud = urlCandidate;
      }
    }

    // Determine the newest known version between GitHub and Firestore.
    String latestVersion = cloudLatest;
    if (githubRelease != null && AppVersion.compareVersions(githubRelease.version, latestVersion) > 0) {
      latestVersion = githubRelease.version;
    }

    final isSupported = AppVersion.isVersionSupported(installed, minRequired);
    final isUpdateAvailable = AppVersion.isNewerVersion(latestVersion, installed);
    final androidAbi = (!kIsWeb && Platform.isAndroid) ? await _detectAndroidAbi() : null;
    final recommendedAsset = githubRelease?.selectAssetForCurrentPlatform(androidAbi: androidAbi);

    final effectiveMessage = customMessage.isNotEmpty
        ? customMessage
        : (!isSupported
            ? 'This version (v$installed) is no longer supported. Please update to v$latestVersion to continue using AssetPulse Pro.'
            : (isUpdateAvailable
                ? 'A new version of AssetPulse Pro (v$latestVersion) is available on GitHub.'
                : 'You are running the latest version (v$installed).'));

    return VersionCheckResult(
      isSupported: isSupported,
      isUpdateAvailable: isUpdateAvailable,
      installedVersion: installed,
      minRequiredVersion: minRequired,
      latestVersion: latestVersion,
      message: effectiveMessage,
      releaseNotes: githubRelease?.body ?? '',
      releaseUrl: githubRelease?.htmlUrl ?? releaseUrlFromCloud ?? AppVersion.latestReleasePageUrl,
      githubRelease: githubRelease,
      recommendedAsset: recommendedAsset,
      checkError: checkError,
    );
  }

  static Future<String?> _detectAndroidAbi() async {
    try {
      final result = await Process.run('getprop', ['ro.product.cpu.abi']);
      final abi = result.stdout.toString().trim();
      if (abi.isNotEmpty) return abi;
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> _fetchFirestoreVersionDoc() async {
    final docRef = _firestore.collection(_collection).doc(_docId);
    DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await docRef.get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 6));
    } catch (_) {
      snapshot = await docRef.get(const GetOptions(source: Source.serverAndCache));
    }
    return snapshot.data();
  }

  /// Downloads the release asset for the current platform and triggers the OS installer.
  /// Falls back to opening the release URL in the browser when direct install isn't possible
  /// (e.g. Web, iOS, or missing platform binary).
  static Future<UpdateInstallOutcome> downloadAndInstallUpdate(
    VersionCheckResult checkResult, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
    void Function(String status)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final asset = checkResult.recommendedAsset;
    final fallbackUrl = checkResult.releaseUrl.isNotEmpty
        ? checkResult.releaseUrl
        : AppVersion.latestReleasePageUrl;

    // Web & iOS cannot install binaries downloaded inside the app.
    if (kIsWeb) {
      onStatus?.call('Opening GitHub release notes...');
      final launched = await openReleaseUrl(fallbackUrl);
      return UpdateInstallOutcome(
        success: launched,
        openedExternally: true,
        message: launched
            ? 'Opened latest release page. Hard-refresh (Ctrl/Cmd + Shift + R) to load the newest web build.'
            : 'Please refresh your browser (Ctrl/Cmd + Shift + R) to load v${checkResult.latestVersion}.',
      );
    }

    if (Platform.isIOS) {
      onStatus?.call('Opening GitHub Release in Safari...');
      final launched = await openReleaseUrl(fallbackUrl);
      return UpdateInstallOutcome(
        success: launched,
        openedExternally: true,
        message: launched
            ? 'iOS requires installing updates via TestFlight, MDM, or the GitHub Release link opened in Safari.'
            : 'Could not open release page. Visit: $fallbackUrl',
      );
    }

    if (asset == null || asset.downloadUrl.isEmpty) {
      onStatus?.call('No direct binary found for $currentPlatformLabel. Opening release page...');
      final launched = await openReleaseUrl(fallbackUrl);
      return UpdateInstallOutcome(
        success: launched,
        openedExternally: true,
        message: launched
            ? 'Opened the GitHub Release page for $currentPlatformLabel.'
            : 'No direct installer asset was found for $currentPlatformLabel.',
      );
    }

    http.Client? client;
    IOSink? sink;

    try {
      onStatus?.call('Connecting to GitHub Releases...');
      client = http.Client();
      final request = http.Request('GET', Uri.parse(asset.downloadUrl))
        ..headers['User-Agent'] = 'AssetPulse-Pro/${AppVersion.currentVersion}';

      final streamedResponse = await client.send(request).timeout(const Duration(seconds: 30));
      if (streamedResponse.statusCode != 200) {
        throw HttpException('Download failed with HTTP ${streamedResponse.statusCode}');
      }

      final totalBytes = streamedResponse.contentLength ?? asset.sizeBytes;
      final dir = await _resolveDownloadDirectory();
      final safeName = asset.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final targetFile = File('${dir.path}${Platform.pathSeparator}$safeName');

      if (await targetFile.exists()) {
        await targetFile.delete();
      }

      final fileSink = targetFile.openWrite();
      sink = fileSink;
      int receivedBytes = 0;
      onStatus?.call('Downloading ${asset.name}...');

      await for (final chunk in streamedResponse.stream) {
        if (isCancelled?.call() == true) {
          await fileSink.flush();
          await fileSink.close();
          sink = null;
          if (await targetFile.exists()) {
            await targetFile.delete();
          }
          return const UpdateInstallOutcome(
            success: false,
            message: 'Download cancelled.',
          );
        }
        fileSink.add(chunk);
        receivedBytes += chunk.length;
        onProgress?.call(receivedBytes, totalBytes);
      }

      await fileSink.flush();
      await fileSink.close();
      sink = null;

      onStatus?.call('Launching installer...');

      // On Linux/macOS, ensure downloaded binaries like .AppImage are executable.
      if (Platform.isLinux && targetFile.path.toLowerCase().endsWith('.appimage')) {
        try {
          await Process.run('chmod', ['+x', targetFile.path]);
        } catch (_) {}
      }

      final mimeType = Platform.isAndroid ? 'application/vnd.android.package-archive' : null;
      final openResult = await OpenFile.open(targetFile.path, type: mimeType);

      if (openResult.type == ResultType.done) {
        return UpdateInstallOutcome(
          success: true,
          filePath: targetFile.path,
          message: Platform.isAndroid
              ? 'Installer launched! Follow the on-screen prompt to finish updating.'
              : 'Downloaded to ${targetFile.path} and launched.',
        );
      }

      // If OS couldn't open the file directly, fall back to opening the asset URL in browser.
      final launched = await openReleaseUrl(asset.downloadUrl);
      return UpdateInstallOutcome(
        success: launched,
        openedExternally: launched,
        filePath: targetFile.path,
        message: Platform.isAndroid
            ? 'Downloaded ${asset.name} (${openResult.message}). Allow "Install unknown apps" for AssetPulse Pro, or use the browser link.'
            : 'Downloaded to ${targetFile.path}. ${openResult.message}',
      );
    } catch (e) {
      debugPrint('Update download/install error: $e');
      return UpdateInstallOutcome(
        success: false,
        message: 'Download failed: $e',
      );
    } finally {
      await sink?.close();
      client?.close();
    }
  }

  static Future<Directory> _resolveDownloadDirectory() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      try {
        final downloads = await getDownloadsDirectory();
        if (downloads != null) return downloads;
      } catch (_) {}
    }
    return getTemporaryDirectory();
  }

  /// Opens a release or download URL in the system's external browser.
  static Future<bool> openReleaseUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Could not launch URL $url: $e');
      return false;
    }
  }

  /// Remembers that the user dismissed an optional update for [version].
  static Future<void> dismissOptionalUpdate(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedVersionKey, AppVersion.normalizeVersion(version));
    } catch (_) {}
  }

  /// Returns true if the user already dismissed the optional update prompt for [version].
  static Future<bool> isOptionalUpdateDismissed(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_dismissedVersionKey) == AppVersion.normalizeVersion(version);
    } catch (_) {
      return false;
    }
  }

  /// Fetch raw system_settings/app_version document data.
  static Future<Map<String, dynamic>?> getVersionDoc() async {
    try {
      final snap = await _firestore.collection(_collection).doc(_docId).get();
      return snap.data();
    } catch (e) {
      debugPrint('Error getting version doc: $e');
      return null;
    }
  }

  /// Administrator helper to bump the minimum required version in Firestore.
  static Future<void> setMinSupportedVersion(
    String minVersion, {
    String? message,
    String? latestVersion,
    String? releaseUrl,
  }) async {
    await _firestore.collection(_collection).doc(_docId).set({
      'min_supported_version': minVersion.trim(),
      'latest_version': (latestVersion ?? minVersion).trim(),
      if (releaseUrl != null && releaseUrl.trim().isNotEmpty) 'release_url': releaseUrl.trim(),
      if (message != null && message.trim().isNotEmpty) 'force_update_message': message.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
